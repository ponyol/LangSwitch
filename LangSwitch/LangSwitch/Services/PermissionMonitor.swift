//
//  PermissionMonitor.swift
//  LangSwitch
//
//  Tracks the Input Monitoring permission status and publishes changes via
//  Combine so `EventTapManager`/UI can react without an app relaunch.
//  Protocol shape is fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` and must
//  not be altered here.
//
//  Requirements covered:
//  - FR5.1: checks Input Monitoring permission (via `checkNow()` /
//           the initial value published on construction).
//  - FR5.2: performs a pure system-permission check only — never creates
//           an event tap itself; that decision belongs to `EventTapManager`.
//  - FR5.3: `startPolling()` re-checks in the background, continuously,
//           without user interaction, for the app's whole lifetime.
//
//  Business rules covered:
//  - BR-10: background polling interval is 10-15s; `pollInterval` below is
//           fixed at 12.0s, inside that window.
//  - BR-8/BR-9 (indirectly): by emitting only on granted<->denied
//           transitions, subscribers (e.g. `EventTapManager`) can detect
//           permission being revoked or granted at any point during a run
//           and react without requiring an app relaunch.
//

import Foundation
import Combine
import IOKit.hid
import os

// MARK: - PermissionMonitoring

protocol PermissionMonitoring {
    /// Текущий статус разрешения Input Monitoring; публикует изменения через Combine
    var permissionStatus: AnyPublisher<Bool, Never> { get }

    /// Немедленно проверить статус разрешения (вне обычного цикла опроса)
    func checkNow()

    /// Явно запросить разрешение Input Monitoring через `IOHIDRequestAccess`.
    /// В отличие от `checkNow()`/фонового опроса (которые только читают
    /// текущий статус через `IOHIDCheckAccess` и никогда не инициируют
    /// системный запрос), это единственный вызов, из-за которого macOS:
    /// (а) на первом запуске показывает системный алерт и/или
    /// (б) регистрирует приложение в списке
    /// System Settings → Privacy & Security → Input Monitoring — без этого
    /// вызова приложение может вообще не появиться в списке, и пользователю
    /// нечего включать.
    func requestAccess()

    /// Начать периодический фоновый опрос статуса
    func startPolling()

    /// Остановить периодический опрос
    func stopPolling()
}

// MARK: - PermissionMonitor

/// `IOHIDCheckAccess`-backed implementation of `PermissionMonitoring`.
///
/// The current status is cached in a `CurrentValueSubject` so subscribers get
/// the current value immediately on subscribe. All reads/writes of that
/// subject and of the polling timer are funneled through a private serial
/// queue so `checkNow()` and the periodic timer callback never race each
/// other, and `startPolling()`/`stopPolling()` are safe to call repeatedly
/// or from any thread.
final class PermissionMonitor: PermissionMonitoring {

    /// Fixed background poll interval per BR-10 (FR5.3): the rule allows any
    /// value within 10-15s; 12.0s is the concrete constant chosen here.
    static let pollInterval: TimeInterval = 12.0

    private static let logger = Logger(subsystem: "com.oleg.langswitch", category: "PermissionMonitor")

    /// Serializes all reads of `subject.value`, all `subject.send(_:)` calls,
    /// and all mutation of `timer` — guards against `checkNow()` and the
    /// polling timer's callback racing each other.
    private let stateQueue = DispatchQueue(label: "com.oleg.langswitch.PermissionMonitor.state")

    /// Dedicated background/utility queue the repeating timer fires on.
    private let timerQueue = DispatchQueue(
        label: "com.oleg.langswitch.PermissionMonitor.timer",
        qos: .utility
    )

    /// `nil` when not polling; non-nil while `startPolling()` is active.
    /// Only ever touched on `stateQueue`.
    private var timer: DispatchSourceTimer?

    private let subject: CurrentValueSubject<Bool, Never>

    var permissionStatus: AnyPublisher<Bool, Never> {
        subject.eraseToAnyPublisher()
    }

    init() {
        subject = CurrentValueSubject(Self.currentPermissionGranted())
    }

    func checkNow() {
        stateQueue.async { [weak self] in
            self?.checkAndUpdateIfChanged()
        }
    }

    func requestAccess() {
        stateQueue.async { [weak self] in
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            Self.logger.info("IOHIDRequestAccess invoked (triggers first-run system prompt / registers app in Input Monitoring settings list).")
            self?.checkAndUpdateIfChanged()
        }
    }

    func startPolling() {
        stateQueue.async { [weak self] in
            self?.startPollingOnStateQueue()
        }
    }

    func stopPolling() {
        stateQueue.async { [weak self] in
            self?.stopPollingOnStateQueue()
        }
    }

    // MARK: - stateQueue-only helpers

    /// Idempotent: does nothing if a timer is already running.
    private func startPollingOnStateQueue() {
        guard timer == nil else { return }

        let newTimer = DispatchSource.makeTimerSource(queue: timerQueue)
        newTimer.schedule(deadline: .now() + Self.pollInterval, repeating: Self.pollInterval)
        newTimer.setEventHandler { [weak self] in
            self?.stateQueue.async {
                self?.checkAndUpdateIfChanged()
            }
        }
        newTimer.resume()
        timer = newTimer
    }

    /// Safe to call when not polling.
    private func stopPollingOnStateQueue() {
        timer?.cancel()
        timer = nil
    }

    /// Re-checks the current permission and, if it flipped since the last
    /// published value, sends the new value and logs the transition
    /// (BR-10/BR-8/BR-9: recovery/revocation must be observable without an
    /// app relaunch). Redundant checks that see no change never emit.
    private func checkAndUpdateIfChanged() {
        let newValue = Self.currentPermissionGranted()
        let oldValue = subject.value
        guard newValue != oldValue else { return }

        subject.send(newValue)

        if newValue {
            Self.logger.info("Input Monitoring permission transitioned denied -> granted (auto-detected, no relaunch required).")
        } else {
            Self.logger.info("Input Monitoring permission transitioned granted -> denied.")
        }
    }

    private static func currentPermissionGranted() -> Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }
}
