// SPDX-License-Identifier: GPL-3.0-only
// This file is part of iBattery.

import Dispatch
import Foundation

/// Source of the current time. Injected so that tests control time.
public protocol DateProviding: AnyObject {
    var now: Date { get }
}

public final class SystemClock: DateProviding {
    public init() {}
    public var now: Date { Date() }
}

/// Cancels a scheduled timer when cancelled or deinitialized.
public final class TimerToken {
    private var onCancel: (() -> Void)?
    public init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    public func cancel() { onCancel?(); onCancel = nil }
    deinit { cancel() }
}

/// Schedules one-shot callbacks at wall-clock dates.
@MainActor
public protocol TimerScheduling: AnyObject {
    func schedule(at date: Date, _ action: @escaping @MainActor () -> Void) -> TimerToken
}

/// Production scheduler: a single one-shot `DispatchSourceTimer` on the main
/// queue using a *wall-clock* deadline, so it fires at the right moment even
/// after the Mac slept through part of the wait. A small leeway lets the
/// system coalesce wakeups.
@MainActor
public final class WallClockTimerScheduler: TimerScheduling {
    public init() {}

    public func schedule(at date: Date, _ action: @escaping @MainActor () -> Void) -> TimerToken {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        let interval = max(date.timeIntervalSince1970, 0)
        let seconds = interval.rounded(.down)
        let spec = timespec(tv_sec: Int(seconds), tv_nsec: Int((interval - seconds) * 1_000_000_000))
        timer.schedule(wallDeadline: DispatchWallTime(timespec: spec), leeway: .seconds(1))
        timer.setEventHandler {
            MainActor.assumeIsolated { action() }
        }
        timer.resume()
        return TimerToken { timer.cancel() }
    }
}

/// Deterministic clock + scheduler for tests and previews.
@MainActor
public final class ManualClock: DateProviding, TimerScheduling {
    private struct Entry {
        let id: Int
        let date: Date
        let action: @MainActor () -> Void
    }

    private final class LockedDate: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: Date

        init(_ date: Date) { self.storage = date }

        var value: Date {
            get {
                lock.lock()
                defer { lock.unlock() }
                return storage
            }
            set {
                lock.lock()
                storage = newValue
                lock.unlock()
            }
        }
    }

    private nonisolated let lockedNow: LockedDate
    public nonisolated var now: Date { lockedNow.value }

    private var entries: [Entry] = []
    private var nextID = 0

    public nonisolated init(now: Date) { self.lockedNow = LockedDate(now) }

    public var pendingTimerDates: [Date] { entries.map(\.date).sorted() }

    public func schedule(at date: Date, _ action: @escaping @MainActor () -> Void) -> TimerToken {
        nextID += 1
        let id = nextID
        entries.append(Entry(id: id, date: date, action: action))
        return TimerToken { [weak self] in
            MainActor.assumeIsolated { self?.entries.removeAll { $0.id == id } }
        }
    }

    /// Moves time forward, firing due timers in order.
    public func advance(to date: Date) {
        while let next = entries.filter({ $0.date <= date }).min(by: { $0.date < $1.date }) {
            entries.removeAll { $0.id == next.id }
            lockedNow.value = max(lockedNow.value, next.date)
            next.action()
        }
        lockedNow.value = date
    }

    public func advance(by interval: TimeInterval) { advance(to: now.addingTimeInterval(interval)) }

    /// Jumps the clock without firing timers (simulates sleep or a manual
    /// system clock change, where the app is notified separately).
    public func jump(to date: Date) { lockedNow.value = date }
}
