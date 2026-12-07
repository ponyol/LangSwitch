//
//  LaunchThrottleTests.swift
//  LangSwitchTests
//
//  Covers the crash-loop guard algorithm in `LaunchThrottle` (Step 15 of the
//  code generation plan): clean-shutdown-flag based crash detection with a
//  5-crashes-in-5-minutes consecutive threshold. See
//  `aidlc-docs/construction/LangSwitch/nfr-design/nfr-design-patterns.md`
//  → "Resilience Pattern: Launch Throttle (crash-loop guard)".
//

import XCTest
@testable import LangSwitch

final class LaunchThrottleTests: XCTestCase {

    private static let suiteName = "LaunchThrottleTests"

    private var userDefaults: UserDefaults!

    /// Mutable "current time" advanced manually between simulated launches
    /// so tests can control the gap between crash-launches without waiting.
    private var currentDate: Date!

    override func setUp() {
        super.setUp()
        userDefaults = UserDefaults(suiteName: Self.suiteName)
        userDefaults.removePersistentDomain(forName: Self.suiteName)
        currentDate = Date(timeIntervalSince1970: 1_700_000_000)
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: Self.suiteName)
        userDefaults = nil
        currentDate = nil
        super.tearDown()
    }

    private func makeThrottle() -> LaunchThrottle {
        LaunchThrottle(userDefaults: userDefaults, now: { [weak self] in self!.currentDate })
    }

    /// Advances the simulated clock by `seconds` before the next `recordLaunch()`.
    private func advanceTime(by seconds: TimeInterval) {
        currentDate = currentDate.addingTimeInterval(seconds)
    }

    // MARK: - Scenario 1: 5 crashes in a row within 5 minutes each -> throttle active

    func testFiveConsecutiveCrashesWithinFiveMinutesActivatesThrottle() {
        let throttle = makeThrottle()

        // First-ever launch: no prior state, not yet a crash streak.
        throttle.recordLaunch()
        XCTAssertFalse(throttle.shouldThrottleAutoRestart())

        // Simulate 4 more crash-launches, each within the 5-minute window
        // and none preceded by a clean shutdown.
        for _ in 0..<4 {
            advanceTime(by: 60) // 1 minute apart, well within the 5-minute window
            throttle.recordLaunch()
        }

        // 5 consecutive crash-launches total -> throttle activates.
        XCTAssertTrue(throttle.shouldThrottleAutoRestart())
    }

    // MARK: - Scenario 2: a gap > 5 minutes between crash-launches resets the streak

    func testCrashLaunchGapOverFiveMinutesResetsConsecutiveStreak() {
        let throttle = makeThrottle()

        // 4 close-together crash-launches (streak = 4, not yet throttled).
        throttle.recordLaunch()
        for _ in 0..<3 {
            advanceTime(by: 60)
            throttle.recordLaunch()
        }
        XCTAssertFalse(throttle.shouldThrottleAutoRestart())

        // A crash-launch more than 5 minutes after the previous one — the
        // streak must reset (this counts as 1, not 5).
        advanceTime(by: 6 * 60)
        throttle.recordLaunch()
        XCTAssertFalse(throttle.shouldThrottleAutoRestart())

        // 4 more close-together crash-launches on top of the reset streak:
        // total launches since the gap = 1 (post-gap) + 4 = 5, but if the
        // streak had NOT reset, the pre-gap 4 + post-gap 5 = 9 would have
        // already crossed the threshold much earlier. Assert throttle only
        // becomes active once the *reset* streak itself reaches 5.
        for i in 0..<4 {
            advanceTime(by: 60)
            throttle.recordLaunch()
            if i < 2 {
                // Streak-since-reset is only 2, 3 respectively -> not yet throttled.
                XCTAssertFalse(throttle.shouldThrottleAutoRestart())
            }
        }

        // Streak-since-reset is now 1 (post-gap) + 4 (this loop) = 5 -> throttled.
        XCTAssertTrue(throttle.shouldThrottleAutoRestart())
    }

    // MARK: - Scenario 3: recordCleanShutdown() resets the counter to 0

    func testRecordCleanShutdownResetsCounterBeforeNextLaunch() {
        let throttle = makeThrottle()

        // Build up a crash streak of 4 (not yet throttled).
        throttle.recordLaunch()
        for _ in 0..<3 {
            advanceTime(by: 60)
            throttle.recordLaunch()
        }
        XCTAssertFalse(throttle.shouldThrottleAutoRestart())

        // A normal quit happens: AppCoordinator calls recordCleanShutdown().
        throttle.recordCleanShutdown()

        // Next launch sees the clean-shutdown flag -> streak resets to 0,
        // even though this "next launch" happens quickly afterwards.
        advanceTime(by: 30)
        throttle.recordLaunch()
        XCTAssertFalse(throttle.shouldThrottleAutoRestart())

        // Confirm it truly reset to 0, not just "still below threshold": four
        // more close crash-launches on top should NOT reach the threshold of 5.
        for _ in 0..<4 {
            advanceTime(by: 60)
            throttle.recordLaunch()
        }
        XCTAssertFalse(throttle.shouldThrottleAutoRestart())
    }

    // MARK: - Scenario 4: fresh install -> first launch never throttles

    func testFreshInstallFirstLaunchDoesNotThrottle() {
        // No prior state written to `userDefaults` at all.
        let throttle = makeThrottle()

        throttle.recordLaunch()

        XCTAssertFalse(throttle.shouldThrottleAutoRestart())
    }
}
