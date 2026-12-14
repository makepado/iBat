// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import AppKit
import Foundation
import Observation
import ServiceManagement
import iBatteryCore

/// Root application ViewModel coordinating UI state, services, and localization.
@MainActor
@Observable
public final class AppViewModel {
    public private(set) var state: CoordinatorState
    public private(set) var helperStatus: SMAppService.Status
    public var lastActionError: String?

    public let localization: LocalizationManager
    public let diagnostics: DeviceDiagnostics

    private let store: SettingsStore
    private let clock: DateProviding
    private let scheduler: TimerScheduling
    private let launchAtLoginService: LaunchAtLoginService
    private let helperService: HelperInstallationService
    private let powerObserver: SystemPowerObserver
    private let notifications: NotificationManager
    private let hardwareFactory: (_ isControlEnabled: @escaping () -> Bool) -> BatteryHardwareController

    private var coordinator: ChargingCoordinator
    private var activeObserverToken: NSObjectProtocol?
    public private(set) var batteryMonitor: BatteryMonitor
    public private(set) var boostManager: BoostManager
    public private(set) var scheduleManager: WeeklyScheduleManager

    public var onMenuBarNeedsRefresh: (() -> Void)?

    public init(
        store: SettingsStore = SettingsStore(storage: UserDefaultsStorage()),
        clock: DateProviding = SystemClock(),
        scheduler: TimerScheduling? = nil,
        hardwareFactory: ((_ isControlEnabled: @escaping () -> Bool) -> BatteryHardwareController)? = nil
    ) {
        let resolvedScheduler = scheduler ?? WallClockTimerScheduler()
        self.store = store
        self.clock = clock
        self.scheduler = resolvedScheduler

        var initialSettings = store.load()
        if !initialSettings.hardwareControlEnabled {
            initialSettings.hardwareControlEnabled = true
            store.save(initialSettings)
        }
        self.localization = LocalizationManager(language: initialSettings.language)
        self.diagnostics = DeviceDiagnostics.current()
        self.launchAtLoginService = LaunchAtLoginService()
        self.helperService = HelperInstallationService()
        self.powerObserver = SystemPowerObserver()
        self.notifications = NotificationManager(localization: localization)
        self.helperStatus = helperService.status

        let resolvedFactory: (_ isControlEnabled: @escaping () -> Bool) -> BatteryHardwareController =
            hardwareFactory ?? { isControlEnabled in
                MacBatteryController(clock: clock, isControlEnabled: isControlEnabled)
            }
        self.hardwareFactory = resolvedFactory

        let hw = resolvedFactory { true }
        let coord = ChargingCoordinator(hardware: hw, store: store, clock: clock, scheduler: resolvedScheduler)
        self.coordinator = coord
        self.state = coord.state
        self.batteryMonitor = BatteryMonitor(coordinator: coord)
        self.boostManager = BoostManager(coordinator: coord)
        self.scheduleManager = WeeklyScheduleManager(coordinator: coord)

        bindCoordinator(coord)
    }

    public func start() async {
        if diagnostics.signingTeamID != nil,
           helperService.status == .notRegistered {
            try? helperService.install()
        }
        helperStatus = helperService.status
        powerObserver.start(coordinator: coordinator)
        startObservingAppActivation()
        await coordinator.start()
        onMenuBarNeedsRefresh?()
    }

    public func shutdown() async {
        stopObservingAppActivation()
        powerObserver.stop()
        await coordinator.shutdown()
    }

    // MARK: - Actions

    public func setDefaultLimit(_ limit: Int) {
        lastActionError = nil
        batteryMonitor.setDefaultLimit(limit)
    }

    public func startBoost() {
        lastActionError = nil
        _ = boostManager.startBoost()
    }

    public func cancelBoost() {
        lastActionError = nil
        boostManager.cancelBoost()
    }

    public func retryHardware() async {
        lastActionError = nil
        helperStatus = helperService.status
        await batteryMonitor.refreshCapabilities()
        batteryMonitor.retryHardware()
    }

    public func setLanguage(_ language: AppLanguage) {
        coordinator.updatePreferences { $0.language = language }
        localization.language = language
        onMenuBarNeedsRefresh?()
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        lastActionError = nil
        do {
            try launchAtLoginService.setEnabled(enabled)
            coordinator.updatePreferences { $0.launchAtLogin = enabled }
        } catch {
            lastActionError = error.localizedDescription
        }
    }

    public func installHelper() async {
        lastActionError = nil
        do {
            try helperService.install()
            helperStatus = helperService.status
            if !state.settings.hardwareControlEnabled {
                coordinator.updatePreferences { $0.hardwareControlEnabled = true }
            }
            await coordinator.refreshCapabilities()
        } catch {
            lastActionError = error.localizedDescription
            helperStatus = helperService.status
        }
    }

    public func uninstallHelper() async {
        lastActionError = nil
        do {
            try await helperService.uninstall()
            helperStatus = helperService.status
            await coordinator.refreshCapabilities()
        } catch {
            lastActionError = error.localizedDescription
            helperStatus = helperService.status
        }
    }

    public func openLoginItemsSettings() {
        helperService.openLoginItemsSettings()
    }

    private func startObservingAppActivation() {
        stopObservingAppActivation()
        activeObserverToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let latestStatus = self.helperService.status
                if latestStatus != self.helperStatus || !self.state.capabilities.mode.canControl {
                    await self.retryHardware()
                }
            }
        }
    }

    private func stopObservingAppActivation() {
        if let token = activeObserverToken {
            NotificationCenter.default.removeObserver(token)
            activeObserverToken = nil
        }
    }

    // MARK: - Binding

    private func bindCoordinator(_ coord: ChargingCoordinator) {
        coord.onStateChange = { [weak self] newState in
            guard let self else { return }
            self.state = newState
            self.onMenuBarNeedsRefresh?()
        }
        coord.onEvent = { [weak self] event in
            guard let self else { return }
            let restoredLimit = self.state.policy.requestedLimit
            self.notifications.deliver(event, restoredLimit: restoredLimit)
        }
    }
}
