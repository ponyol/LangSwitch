//
//  LaunchThrottle.swift
//  LangSwitch
//
//  Crash-loop guard for auto-restart-at-login (FR4.2 / NFR-Requirements
//  "Доступность автозапуска"). New component introduced at the NFR Design
//  stage — see `aidlc-docs/construction/LangSwitch/nfr-design
//  /nfr-design-patterns.md` → "Resilience Pattern: Launch Throttle
//  (crash-loop guard)" for the authoritative spec, and
//  `logical-components.md` → "LaunchThrottle (новый компонент)".
//
//  Algorithm (clean-shutdown-flag based crash detection, per
//  nfr-design-patterns.md):
//  1. `recordCleanShutdown()` is called by `AppCoordinator` right before a
//     normal `quit()`. It persists a `cleanShutdown = true` flag.
//  2. `recordLaunch()` is called on every launch, before the throttle
//     decision is made. It inspects the *previous* run's `cleanShutdown`
//     flag:
//     - If it was `true` (previous exit was clean): the consecutive-crash
//       counter resets to 0, and the flag is cleared (set back to `false`)
//       to prepare for this run's lifecycle.
//     - If it was `false`/absent (previous exit was not clean, i.e. a
//       crash): this launch is a "crash-launch". If the gap between this
//       launch and the last recorded launch timestamp is more than 5
//       minutes, the consecutive streak is considered broken and restarts
//       at 1 (the current crash still counts, just as the first of a new
//       streak) rather than accumulating onto the old streak. Otherwise
//       (within the 5-minute window) the counter increments by 1 on top of
//       the existing streak. Either way, the last-launch timestamp is then
//       updated to now.
//  3. `shouldThrottleAutoRestart()` returns `true` once the consecutive
//     crash counter has reached 5 (Вопрос 2 = B: "5 крашей подряд в
//     пределах 5 минут").
//
//  Behavior when throttle is active (Вопрос 4 = A): the app still launches
//  normally (UI/event tap unaffected) — the only effect is that
//  `AppCoordinator` skips forcing auto-restart re-registration. This file
//  only surfaces the boolean decision and logs the active state; it never
//  blocks app startup itself.
//

import Foundation
import os

// MARK: - LaunchThrottling

protocol LaunchThrottling {
    /// Возвращает true, если превышен порог подряд идущих крашей (5 за 5 минут между запусками)
    /// и повторную регистрацию автозапуска форсировать не следует.
    func shouldThrottleAutoRestart() -> Bool

    /// Зафиксировать штатное завершение приложения — вызывается перед обычным `quit()`.
    func recordCleanShutdown()

    /// Зафиксировать текущий запуск — вызывается при каждом старте, до принятия решения о throttle.
    func recordLaunch()
}

// MARK: - LaunchThrottle

/// `UserDefaults`-backed implementation of `LaunchThrottling`.
///
/// State survives process restarts by design (unlike `EventTapManager`'s
/// private in-memory restart counter) — that's the whole point of a
/// crash-loop guard: it must be able to tell that N consecutive launches in
/// a row each ended without a clean shutdown.
final class LaunchThrottle: LaunchThrottling {

    /// Consecutive-crash threshold that activates the throttle (Вопрос 2 = B).
    static let crashThreshold = 5

    /// Window between crash-launches within which they still count as part
    /// of the same consecutive streak (Вопрос 2 = B).
    static let consecutiveWindow: TimeInterval = 5 * 60

    private static let logger = Logger(subsystem: "com.oleg.langswitch", category: "LaunchThrottle")

    private enum Keys {
        static let cleanShutdown = "LangSwitch.launchThrottle.cleanShutdown"
        static let lastLaunchDate = "LangSwitch.launchThrottle.lastLaunchDate"
        static let consecutiveCrashCount = "LangSwitch.launchThrottle.consecutiveCrashCount"
    }

    private let userDefaults: UserDefaults
    private let now: () -> Date

    /// - Parameters:
    ///   - userDefaults: injectable so tests can use an isolated suite
    ///     instead of touching the real user's defaults. Defaults to
    ///     `.standard` for production use.
    ///   - now: injectable clock so tests can simulate the passage of time
    ///     between launches without waiting for it. Defaults to `Date.init`.
    init(userDefaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.userDefaults = userDefaults
        self.now = now
    }

    func recordLaunch() {
        let launchTime = now()
        defer {
            userDefaults.set(launchTime, forKey: Keys.lastLaunchDate)
        }

        guard userDefaults.bool(forKey: Keys.cleanShutdown) else {
            // Previous exit was not clean -> this launch is a crash-launch.
            let previousLaunchDate = userDefaults.object(forKey: Keys.lastLaunchDate) as? Date
            let withinWindow = previousLaunchDate.map { launchTime.timeIntervalSince($0) <= Self.consecutiveWindow } ?? false

            let previousCount = userDefaults.integer(forKey: Keys.consecutiveCrashCount)
            let newCount = withinWindow ? previousCount + 1 : 1
            userDefaults.set(newCount, forKey: Keys.consecutiveCrashCount)
            return
        }

        // Previous exit was clean -> reset the streak and clear the flag so
        // this run's lifecycle is tracked afresh.
        userDefaults.set(0, forKey: Keys.consecutiveCrashCount)
        userDefaults.set(false, forKey: Keys.cleanShutdown)
    }

    func shouldThrottleAutoRestart() -> Bool {
        let count = userDefaults.integer(forKey: Keys.consecutiveCrashCount)
        let throttled = count >= Self.crashThreshold

        if throttled {
            Self.logger.error("Launch throttle active: \(count, privacy: .public) consecutive crashes detected; skipping forced auto-restart re-registration.")
        }

        return throttled
    }

    func recordCleanShutdown() {
        userDefaults.set(true, forKey: Keys.cleanShutdown)
    }
}
