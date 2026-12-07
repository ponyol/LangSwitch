//
//  TapAloneDetector.swift
//  LangSwitch
//
//  Detects "tap-alone" of the left/right Cmd key: Cmd pressed and released
//  with no other key/modifier interleaved. Protocol shape is fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` and must
//  not be altered here.
//
//  State machine (per side, tracked completely independently — see
//  `aidlc-docs/construction/LangSwitch/functional-design/business-logic-model.md`
//  §1 and `business-rules.md` BR-1/BR-2):
//
//      Idle ──(own-side Cmd down)──▶ Candidate
//      Candidate ──(own-side Cmd up, nothing interleaved)──▶ [emit] ──▶ Idle
//      Candidate ──(ANY other keyDown, or any other modifier incl. the
//                   opposite Cmd side, activated)──▶ Invalidated
//      Invalidated ──(own-side Cmd up)──▶ Idle   (no emit)
//
//  `TapCandidate?` (from `DomainModels.swift`) is reused directly as the
//  per-side state: `nil` == Idle; non-nil with `invalidated == false` ==
//  Candidate; non-nil with `invalidated == true` == Invalidated. This avoids
//  introducing a parallel/duplicate state type.
//
//  Requirements covered: FR1.1, FR1.2.
//  Business rules covered: BR-1 (independent per-side tracking, with the
//  opposite Cmd side counting as "any other modifier"), BR-2 (exact
//  invalidation rule), BR-13/NFR4 (no persistent record of ordinary keystroke
//  content — only the bare fact "a keyDown happened" is ever inspected).
//
//  Performance (NFR1, `nfr-design-patterns.md` → "Hot path tap-callback"):
//  `process(_:type:)` is the hot path called synchronously from the
//  `CGEventTap` callback (via `EventTapManager`). It performs only field
//  reads, enum/struct comparisons and at most one Combine `send()` — no
//  logging, no heap allocation beyond the rare `TapCandidate` value (a small
//  struct, not a class), no I/O. `CGEventTap` callbacks for a given tap are
//  invoked serially by the owning run loop, so no additional synchronization
//  is introduced here; `TapAloneDetector` is not designed to be called
//  concurrently from multiple threads.
//

import Foundation
import Combine
import CoreGraphics

// MARK: - TapAloneDetecting

protocol TapAloneDetecting {
    /// Поток событий: сработал тап-алоне левого или правого Cmd
    var tapAloneEvents: AnyPublisher<CmdSide, Never> { get }

    /// Передать очередное низкоуровневое событие клавиатуры для анализа
    func process(_ event: CGEvent, type: CGEventType)
}

// MARK: - TapAloneDetector

final class TapAloneDetector: TapAloneDetecting {

    // MARK: - Keycodes / flag masks

    /// `kVK_Command` (Carbon HIToolbox keycode for the physical left Cmd key).
    private static let leftCommandKeycode: Int64 = 0x37

    /// `kVK_RightCommand` (Carbon HIToolbox keycode for the physical right
    /// Cmd key).
    private static let rightCommandKeycode: Int64 = 0x36

    /// Device-dependent flag bits from `IOLLEvent.h`
    /// (`NX_DEVICELCMDKEYMASK`/`NX_DEVICERCMDKEYMASK`). Unlike
    /// `CGEventFlags.maskCommand` (which is `true` whenever *either* Cmd key
    /// is down), these bits reflect the down/up state of one specific
    /// physical side, which is required to correctly detect e.g. "right Cmd
    /// released while left Cmd is still held".
    private static let deviceLeftCommandMask: UInt64 = 0x0000_0008
    private static let deviceRightCommandMask: UInt64 = 0x0000_0010

    // MARK: - Publisher

    private let subject = PassthroughSubject<CmdSide, Never>()

    var tapAloneEvents: AnyPublisher<CmdSide, Never> {
        subject.eraseToAnyPublisher()
    }

    // MARK: - Per-side state

    /// `nil` == Idle. See type-level doc comment for the full mapping.
    private var leftCandidate: TapCandidate?
    private var rightCandidate: TapCandidate?

    // MARK: - TapAloneDetecting

    func process(_ event: CGEvent, type: CGEventType) {
        switch type {
        case .flagsChanged:
            handleFlagsChanged(event)
        case .keyDown:
            // Any ordinary keyDown invalidates whichever side(s) currently
            // have a live candidate (BR-2). The keycode/content of the key
            // itself is never inspected or retained (BR-13/NFR4).
            invalidateLiveCandidates()
        default:
            break
        }
    }

    // MARK: - flagsChanged handling

    private func handleFlagsChanged(_ event: CGEvent) {
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)

        switch keycode {
        case Self.leftCommandKeycode:
            handleCommandTransition(
                side: .left,
                isDown: Self.isDown(event, deviceMask: Self.deviceLeftCommandMask)
            )
        case Self.rightCommandKeycode:
            handleCommandTransition(
                side: .right,
                isDown: Self.isDown(event, deviceMask: Self.deviceRightCommandMask)
            )
        default:
            // Some other modifier changed (Shift/Option/Control/Fn/Caps
            // Lock, etc.) — per BR-2 this is "any other modifier" and
            // invalidates any currently-live candidate, regardless of side.
            invalidateLiveCandidates()
        }
    }

    private static func isDown(_ event: CGEvent, deviceMask: UInt64) -> Bool {
        (event.flags.rawValue & deviceMask) != 0
    }

    private func handleCommandTransition(side: CmdSide, isDown: Bool) {
        if isDown {
            if candidate(for: side) == nil {
                setCandidate(TapCandidate(side: side, invalidated: false), for: side)
            }
            // The opposite Cmd side going down counts as "any other
            // modifier" for whatever candidate is currently live on the
            // other side (BR-1/BR-2, business-logic-model.md §1 transition 3).
            invalidateIfCandidate(side: side.opposite)
        } else {
            guard let current = candidate(for: side) else {
                // Stray up with no matching down (e.g. app started mid-hold)
                // — nothing to do.
                return
            }
            setCandidate(nil, for: side)
            if !current.invalidated {
                subject.send(side)
            }
        }
    }

    // MARK: - Invalidation

    private func invalidateLiveCandidates() {
        invalidateIfCandidate(side: .left)
        invalidateIfCandidate(side: .right)
    }

    private func invalidateIfCandidate(side: CmdSide) {
        guard var current = candidate(for: side), !current.invalidated else { return }
        current.invalidated = true
        setCandidate(current, for: side)
    }

    // MARK: - Per-side state access

    private func candidate(for side: CmdSide) -> TapCandidate? {
        switch side {
        case .left: return leftCandidate
        case .right: return rightCandidate
        }
    }

    private func setCandidate(_ candidate: TapCandidate?, for side: CmdSide) {
        switch side {
        case .left: leftCandidate = candidate
        case .right: rightCandidate = candidate
        }
    }
}

// MARK: - CmdSide.opposite

fileprivate extension CmdSide {
    var opposite: CmdSide {
        switch self {
        case .left: return .right
        case .right: return .left
        }
    }
}
