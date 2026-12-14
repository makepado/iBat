// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Foundation

/// Verified hardware state as known to the coordinator. This is kept strictly
/// separate from user intent (`UserSettings`) and policy (`ChargePolicy`).
public enum HardwareLimitState: Equatable, Sendable {
    case unknown
    case readOnly(UnsupportedReason)
    case applying(limit: Int)
    case confirmed(AppliedLimit)
    case failed(limit: Int, error: HardwareError)

    public var confirmedLimit: Int? {
        if case let .confirmed(applied) = self { return applied.limit }
        return nil
    }
}

/// Notable one-off events for notifications.
public enum CoordinatorEvent: Equatable, Sendable {
    case boostCompleted
    case boostFailed(HardwareError)
    case hardwareFailed(HardwareError)
}

public enum RuleChangeResult: Equatable, Sendable {
    case saved
    case rejected([ScheduleValidationIssue])
}

/// Everything the UI needs, as one value.
public struct CoordinatorState: Equatable, Sendable {
    public var battery: BatteryStatus?
    public var capabilities: HardwareCapabilities
    public var settings: UserSettings
    public var boost: BoostPhase
    public var policy: ChargePolicy
    /// Policy limit mapped to a hardware-supported value. Nil in read-only mode.
    public var targetLimit: Int?
    public var hardware: HardwareLimitState
    public var nextOccurrence: RuleOccurrence?
    public var isStarted: Bool
}

/// Orchestrates settings, Boost, schedule and hardware.
///
/// The coordinator is the deterministic charging state machine:
/// - every external input (battery reading, timer, wake, clock change,
///   user action) funnels into `reevaluate`;
/// - `ChargePolicyResolver` decides the requested limit;
/// - hardware writes only happen when the target differs from the confirmed
///   limit, or when reconciliation is explicitly required (start, wake,
///   user action, previous failure).
@MainActor
public final class ChargingCoordinator {
    public private(set) var state: CoordinatorState {
        didSet { if state != oldValue { onStateChange?(state) } }
    }
    public var onStateChange: ((CoordinatorState) -> Void)?
    public var onEvent: ((CoordinatorEvent) -> Void)?

    private let hardware: BatteryHardwareController
    private let store: SettingsStore
    private let clock: DateProviding
    private let scheduler: TimerScheduling
    private let calendarProvider: () -> Calendar

    private var boost = BoostStateMachine()
    private var observation: HardwareObservation?
    private var transitionTimer: TimerToken?
    private var reconcileTask: Task<Void, Never>?
    private var reconcilePending = false

    public init(hardware: BatteryHardwareController,
                store: SettingsStore,
                clock: DateProviding,
                scheduler: TimerScheduling,
                calendar: @escaping () -> Calendar = { Calendar.autoupdatingCurrent }) {
        self.hardware = hardware
        self.store = store
        self.clock = clock
        self.scheduler = scheduler
        self.calendarProvider = calendar
        let settings = store.load()
        state = CoordinatorState(
            battery: nil,
            capabilities: .readOnly(.helperUnavailable),
            settings: settings,
            boost: .inactive,
            policy: ChargePolicy(requestedLimit: settings.defaultLimit, source: .defaultLimit, activeOccurrence: nil, nextTransition: nil),
            targetLimit: nil,
            hardware: .unknown,
            nextOccurrence: nil,
            isStarted: false)
    }

    // MARK: - Lifecycle

    public func start() async {
        guard !state.isStarted else { return }
        boost.restore(activeSince: state.settings.boostActiveSince)
        state.capabilities = await hardware.readHardwareCapabilities()
        state.battery = try? await hardware.readBatteryStatus()
        observation = hardware.observeBatteryChanges { [weak self] event in
            self?.handle(event)
        }
        state.isStarted = true
        reevaluate(forceReconcile: true)
    }

    /// Re-reads capabilities (e.g. after the helper was approved).
    public func refreshCapabilities() async {
        state.capabilities = await hardware.readHardwareCapabilities()
        state.battery = (try? await hardware.readBatteryStatus()) ?? state.battery
        reevaluate(forceReconcile: true)
    }

    /// Stops observing and returns hardware to macOS defaults.
    public func shutdown() async {
        transitionTimer = nil
        observation = nil
        await reconcileTask?.value
        await hardware.restoreSystemDefaults()
    }

    /// Waits until no hardware reconciliation is in flight (for tests).
    public func waitForIdle() async {
        while let task = reconcileTask { await task.value }
    }

    // MARK: - System events

    public func prepareForSleep() async {
        transitionTimer = nil
        await reconcileTask?.value
        await hardware.prepareForSleep()
    }

    public func systemDidWake() async {
        await hardware.systemDidWake()
        state.battery = (try? await hardware.readBatteryStatus()) ?? state.battery
        reevaluate(forceReconcile: true)
    }

    /// System clock, time zone or calendar day changed.
    public func significantTimeChange() {
        reevaluate(forceReconcile: false)
    }

    /// Explicit user-requested retry after a hardware error.
    public func retryHardware() {
        reevaluate(forceReconcile: true)
    }

    // MARK: - User intent

    public func setDefaultLimit(_ limit: Int) {
        let clamped = min(max(limit, UserSettings.limitRange.lowerBound), UserSettings.limitRange.upperBound)
        guard clamped != state.settings.defaultLimit else { return }
        updateSettings { $0.defaultLimit = clamped }
        reevaluate(forceReconcile: false)
    }

    @discardableResult
    public func startBoost() -> BoostStartResult {
        switch boost.requestStart(battery: state.battery, canControl: state.capabilities.mode.canControl, now: clock.now) {
        case let .rejected(rejection):
            return .rejected(rejection)
        case .started:
            reevaluate(forceReconcile: true)
            return .started
        }
    }

    public func cancelBoost() {
        guard boost.cancel() else { return }
        persistBoost()
        reevaluate(forceReconcile: false)
    }

    @discardableResult
    public func saveRule(_ rule: ScheduleRule) -> RuleChangeResult {
        let issues = ScheduleValidator.validate(rule, against: state.settings.rules)
        guard issues.isEmpty else { return .rejected(issues) }
        updateSettings { settings in
            if let index = settings.rules.firstIndex(where: { $0.id == rule.id }) {
                settings.rules[index] = rule
            } else {
                settings.rules.append(rule)
            }
        }
        reevaluate(forceReconcile: false)
        return .saved
    }

    @discardableResult
    public func setRuleEnabled(id: UUID, enabled: Bool) -> RuleChangeResult {
        guard var rule = state.settings.rules.first(where: { $0.id == id }) else { return .saved }
        rule.isEnabled = enabled
        return saveRule(rule)
    }

    public func deleteRule(id: UUID) {
        guard state.settings.rules.contains(where: { $0.id == id }) else { return }
        updateSettings { $0.rules.removeAll { $0.id == id } }
        reevaluate(forceReconcile: false)
    }

    /// Updates settings that do not influence charging policy (language,
    /// launch at login, hardware opt-in flag).
    public func updatePreferences(_ mutate: (inout UserSettings) -> Void) {
        var settings = state.settings
        mutate(&settings)
        // Policy-relevant fields are owned by dedicated methods.
        settings.defaultLimit = state.settings.defaultLimit
        settings.rules = state.settings.rules
        settings.boostActiveSince = state.settings.boostActiveSince
        guard settings != state.settings else { return }
        state.settings = settings
        store.save(settings)
    }

    // MARK: - Core state machine

    private func handle(_ event: HardwareEvent) {
        switch event {
        case let .batteryChanged(status):
            state.battery = status
            // A previous failure is re-checked with a read (not a write).
            if case .failed = state.hardware, let target = state.targetLimit, state.capabilities.mode.canControl {
                Task { await self.verifyAfterFailure(target: target) }
            }
            reevaluate(forceReconcile: false)
        case let .enforcementFailed(error):
            if let target = state.targetLimit {
                state.hardware = .failed(limit: target, error: error)
            }
            onEvent?(.hardwareFailed(error))
        }
    }

    private func reevaluate(forceReconcile: Bool) {
        guard state.isStarted else { return }
        let now = clock.now
        let calendar = calendarProvider()

        if let battery = state.battery, boost.evaluate(battery: battery) == .completed {
            persistBoost()
            onEvent?(.boostCompleted)
        }

        if !state.capabilities.mode.canControl, boost.cancel() {
            persistBoost()
        }

        let policy = ChargePolicyResolver.resolve(.init(
            defaultLimit: state.settings.defaultLimit,
            rules: state.settings.rules,
            boostEngaged: boost.phase.isEngaged,
            now: now,
            calendar: calendar))
        state.policy = policy
        state.boost = boost.phase
        state.nextOccurrence = WeeklyScheduleEvaluator(calendar: calendar).nextOccurrence(of: state.settings.rules, after: now)
        scheduleTransitionTimer(at: policy.nextTransition)

        guard case .readWrite = state.capabilities.mode else {
            if case let .readOnly(reason) = state.capabilities.mode { state.hardware = .readOnly(reason) }
            state.targetLimit = nil
            return
        }

        let target = state.capabilities.nearestSupportedLimit(to: policy.requestedLimit)
        state.targetLimit = target
        guard let target else { return }

        if case .starting = boost.phase, state.hardware.confirmedLimit == 100, !forceReconcile {
            confirmBoostIfPossible(confirmedLimit: 100)
        }

        let needsWrite: Bool
        switch state.hardware {
        case let .confirmed(applied): needsWrite = applied.limit != target
        case let .applying(limit): needsWrite = limit != target
        case let .failed(limit, _): needsWrite = limit != target
        case .unknown, .readOnly: needsWrite = true
        }
        if forceReconcile || needsWrite {
            reconcile()
        }
    }

    private func reconcile() {
        if reconcileTask != nil {
            reconcilePending = true
            return
        }
        reconcileTask = Task { [weak self] in
            await self?.runReconcileLoop()
        }
    }

    private func runReconcileLoop() async {
        repeat {
            reconcilePending = false
            guard state.capabilities.mode.canControl, let target = state.targetLimit else { break }
            state.hardware = .applying(limit: target)
            do {
                let applied = try await hardware.setChargeLimit(target)
                guard applied.limit == target, try await hardware.verifyAppliedChargeLimit(target) else {
                    throw HardwareError.verificationFailed
                }
                state.hardware = .confirmed(applied)
                confirmBoostIfPossible(confirmedLimit: target)
            } catch {
                let hwError = error as? HardwareError ?? .verificationFailed
                state.hardware = .failed(limit: target, error: hwError)
                if boost.startFailed() {
                    state.boost = boost.phase
                    persistBoost()
                    onEvent?(.boostFailed(hwError))
                    reconcilePending = false
                    // Re-resolve without Boost; do not hammer the hardware
                    // with an immediate retry of the failed write.
                    refreshPolicyWithoutWrite()
                } else {
                    onEvent?(.hardwareFailed(hwError))
                }
            }
        } while reconcilePending
        reconcileTask = nil
    }

    private func confirmBoostIfPossible(confirmedLimit: Int) {
        guard confirmedLimit == 100, boost.confirmStarted() else { return }
        state.boost = boost.phase
        persistBoost()
    }

    private func verifyAfterFailure(target: Int) async {
        guard reconcileTask == nil else { return }
        if (try? await hardware.verifyAppliedChargeLimit(target)) == true, case .failed = state.hardware {
            state.hardware = .confirmed(AppliedLimit(limit: target, confirmedAt: clock.now))
        }
    }

    private func refreshPolicyWithoutWrite() {
        let calendar = calendarProvider()
        let policy = ChargePolicyResolver.resolve(.init(
            defaultLimit: state.settings.defaultLimit,
            rules: state.settings.rules,
            boostEngaged: boost.phase.isEngaged,
            now: clock.now,
            calendar: calendar))
        state.policy = policy
        state.targetLimit = state.capabilities.nearestSupportedLimit(to: policy.requestedLimit)
    }

    private func scheduleTransitionTimer(at date: Date?) {
        transitionTimer = nil
        guard let date else { return }
        transitionTimer = scheduler.schedule(at: date) { [weak self] in
            self?.reevaluate(forceReconcile: false)
        }
    }

    private func persistBoost() {
        state.boost = boost.phase
        let since = boost.persistedActiveSince
        guard state.settings.boostActiveSince != since else { return }
        state.settings.boostActiveSince = since
        store.save(state.settings)
    }

    private func updateSettings(_ mutate: (inout UserSettings) -> Void) {
        var settings = state.settings
        mutate(&settings)
        guard settings != state.settings else { return }
        state.settings = settings
        store.save(settings)
    }
}
