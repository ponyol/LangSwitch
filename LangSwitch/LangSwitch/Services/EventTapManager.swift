//
//  EventTapManager.swift
//  LangSwitch
//
//  Owns the lifecycle of the low-level CGEvent tap (Quartz Event Services):
//  creation, enabling, and automatic recreation when the system disables it.
//  Protocol shape is fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` and must
//  not be altered here.
//
//  Requirements covered:
//  - FR5.2: the tap is never created while Input Monitoring permission is
//           missing (BR-7) — `start()` is only ever invoked, by this type
//           itself, once `permissionMonitor.permissionStatus` reports `true`.
//  - FR5.4: when permission is granted at any point during a run (not just
//           at launch), the tap is (re)created automatically, with no app
//           relaunch required (BR-9).
//  - NFR1:  the tap callback stays synchronous and minimal on the hot path —
//           it forwards the event straight to `tapAloneDetector.process` and
//           returns; no I/O, no network, no dispatch hop (NFR-Design
//           "Performance Pattern: Hot path tap-callback").
//  - NFR2:  `kCGEventTapDisabledByTimeout`/`kCGEventTapDisabledByUserInput`
//           trigger an unconditional, immediate re-enable — no retry-count
//           limit, no backoff (BR-6).
//
//  Business rules covered:
//  - BR-6: unconditional immediate tap recovery on system-initiated disable.
//  - BR-7: tap is never created before permission exists.
//  - BR-8: `stop()` is called automatically when permission flips true ->
//          false, without waiting for the next tap or app restart.
//  - BR-9: `start()` is called automatically when permission flips false ->
//          true, without an app restart.
//
//  Event mask/tap type (fixed by Application Design + NFR Design "Security
//  Pattern: Event tap scope" — listening only to `flagsChanged`/`keyDown`,
//  the minimum `TapAloneDetector`'s state machine needs, per BR-1/BR-2):
//  - Event types: `.flagsChanged` and `.keyDown` only — nothing broader.
//  - `.listenOnly`: this app only ever *observes* events to detect
//    tap-alone and decide on a language switch; no functional-design rule
//    asks it to swallow/transform the event stream, so a passive
//    listen-only tap is the minimal-privilege choice. The callback always
//    returns the event unchanged.
//
//  Recovery counter (NFR-Requirements "in-memory счётчик disable/restart",
//  Вопрос 8 = A): `recoveryCount` below is intentionally `private` — a
//  diagnostic aid surfaced only via `os_log`, never through the public
//  `EventTapManaging` protocol or any UI. It is process-lifetime only (not
//  persisted), unlike `LaunchThrottle`'s deliberately-persistent state.
//

import Foundation
import Combine
import CoreGraphics
import os

// MARK: - EventTapManaging

protocol EventTapManaging {
    /// Текущий статус tap'а
    var status: AnyPublisher<EventTapStatus, Never> { get }

    /// Создать и включить event tap (вызывается при запуске и при восстановлении разрешения)
    func start()

    /// Остановить и удалить event tap (например, при отзыве разрешения или выходе)
    func stop()
}

// MARK: - EventTapManager

/// `CGEvent.tapCreate`-backed implementation of `EventTapManaging`.
///
/// Depends only on the *protocols* `PermissionMonitoring`/`TapAloneDetecting`
/// (constructor-injected), never on their concrete implementations, so this
/// file has no compile-time dependency on `PermissionMonitor.swift`/
/// `TapAloneDetector.swift`.
final class EventTapManager: EventTapManaging {

    private static let logger = Logger(subsystem: "com.oleg.langswitch", category: "EventTapManager")

    /// Only the two event types `TapAloneDetector`'s state machine actually
    /// needs (BR-1/BR-2): the Cmd-down/up signal itself (`flagsChanged`) and
    /// the invalidating "any other key" signal (`keyDown`). Nothing broader
    /// is listened to (NFR-Design "Security Pattern: Event tap scope").
    private static let eventMask: CGEventMask =
        (CGEventMask(1) << CGEventType.flagsChanged.rawValue) | (CGEventMask(1) << CGEventType.keyDown.rawValue)

    private let permissionMonitor: PermissionMonitoring
    private let tapAloneDetector: TapAloneDetecting

    private let statusSubject = CurrentValueSubject<EventTapStatus, Never>(.disabledNoPermission)

    var status: AnyPublisher<EventTapStatus, Never> {
        statusSubject.eraseToAnyPublisher()
    }

    private var cancellables = Set<AnyCancellable>()

    /// Non-nil exactly while the tap is created; used to enable/disable and
    /// to tear down on `stop()`.
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// Diagnostic-only, in-memory, process-lifetime counter of
    /// disable/restart events. Deliberately private — see NFR-Requirements
    /// "Вопрос 8 = A": not exposed publicly, not persisted, only ever
    /// surfaced via `os_log`.
    private var recoveryCount = 0

    init(permissionMonitor: PermissionMonitoring, tapAloneDetector: TapAloneDetecting) {
        self.permissionMonitor = permissionMonitor
        self.tapAloneDetector = tapAloneDetector

        // BR-7/BR-8/BR-9: react to every permission transition for the
        // whole app lifetime, not just at construction time.
        //
        // `PermissionMonitor` publishes on its own background state queue,
        // not necessarily the main thread. `receive(on: .main)` marshals
        // every transition onto the main thread/run loop, which is where
        // `start()`/`stop()` attach and detach the tap's run loop source
        // (see `CFRunLoopGetMain()` below) and where the tap callback itself
        // fires — keeping all mutation of `eventTap`/`runLoopSource`/
        // `recoveryCount` on a single thread, with no locking needed.
        permissionMonitor.permissionStatus
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] granted in
                self?.handlePermissionChange(granted: granted)
            }
            .store(in: &cancellables)
    }

    // MARK: - EventTapManaging

    func start() {
        // Idempotent: BR-9's caller already checks `status != active`
        // before calling, but stay safe regardless of caller.
        guard eventTap == nil else { return }

        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: Self.eventMask,
            callback: Self.eventTapCallback,
            userInfo: selfPointer
        ) else {
            // e.g. permission was actually missing despite `PermissionMonitor`
            // reporting granted, or some other OS-level failure.
            statusSubject.send(.disabledByError("CGEvent.tapCreate returned nil (permission missing or OS-level failure)"))
            Self.logger.error("CGEvent.tapCreate failed to create the event tap.")
            return
        }

        // Added to the main run loop (not merely "current") since `start()`
        // itself always runs on the main thread: either from
        // `LangSwitchApp`'s initial `onAppear`/`AppCoordinator.start()`, or
        // from `handlePermissionChange` after the `receive(on: .main)` hop
        // above. Anchoring on the main run loop keeps tap creation/removal
        // and the callback's firing thread consistent.
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        statusSubject.send(.active)
        Self.logger.info("Event tap created and enabled.")
    }

    func stop() {
        guard let tap = eventTap else {
            statusSubject.send(.disabledNoPermission)
            return
        }

        CGEvent.tapEnable(tap: tap, enable: false)
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }

        eventTap = nil
        runLoopSource = nil
        statusSubject.send(.disabledNoPermission)
        Self.logger.info("Event tap stopped and removed.")
    }

    // MARK: - Permission subscription (BR-7/BR-8/BR-9)

    private func handlePermissionChange(granted: Bool) {
        if granted {
            if eventTap == nil {
                start()
            }
        } else {
            stop()
        }
    }

    // MARK: - Recovery (BR-6/NFR2)

    /// Called from the C callback when the tap reports it was disabled by
    /// the system. Per BR-6: unconditional, immediate re-enable — no
    /// attempt-count limit, no backoff.
    private func handleTapDisabled(reason: CGEventType) {
        recoveryCount += 1

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }

        let reasonDescription = reason == .tapDisabledByTimeout ? "timeout" : "user input"
        Self.logger.info("Event tap disabled by system (\(reasonDescription, privacy: .public)); re-enabled immediately. restart attempt #\(self.recoveryCount, privacy: .public) since launch.")
    }

    // MARK: - C callback bridging

    /// `CGEventTapCallBack` is a C function pointer — Swift instance methods
    /// can't be used directly as one. A `static let` bound to a closure
    /// *literal* with no captures is the form the compiler accepts as
    /// convertible to a C function pointer (a top-level `func` reference or
    /// a `static func` reference are not, per Swift's C-function-pointer
    /// rules). This bridges back to the owning instance via the
    /// `refcon`/`userInfo` opaque pointer set in `start()`.
    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let manager = Unmanaged<EventTapManager>.fromOpaque(userInfo).takeUnretainedValue()

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            manager.handleTapDisabled(reason: type)
        default:
            // Hot path (NFR1): forward synchronously and return immediately —
            // no I/O, no dispatch hop, no allocation beyond whatever
            // `process` itself needs.
            manager.tapAloneDetector.process(event, type: type)
        }

        // `.listenOnly` tap: never consumes/transforms the event, always
        // pass it through unchanged.
        return Unmanaged.passUnretained(event)
    }
}
