//
//  DomainModels.swift
//  LangSwitch
//
//  Domain model shared by all components. Types here are the technology-
//  independent domain entities from
//  `aidlc-docs/construction/LangSwitch/functional-design/domain-entities.md`,
//  reconciled with the exact shapes already fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` (which is
//  authoritative for any type it already defines, since 8 other components
//  import these types as-is).
//

import Foundation

// MARK: - CmdSide

/// Identifies which side of the Cmd key is involved (left or right).
///
/// Invariant: exactly two possible values; the two sides are tracked
/// independently and never confused at any stage of processing.
enum CmdSide: Codable, Equatable, Hashable {
    case left
    case right
}

// MARK: - TapCandidate

/// Internal tap-alone detection state: represents one "candidate" tap — the
/// period between key-down and key-up of one Cmd side, while it is still
/// undecided whether this will resolve into a tap-alone event.
///
/// Invariant: at most one `TapCandidate` exists per side at any given time;
/// left and right sides are tracked independently and may have candidates
/// in flight concurrently (see `business-rules.md` BR-1).
///
/// Lifecycle: created on key-down of its side, lives until key-up of that
/// same side, then is removed — either turning into a `tapAloneEvents`
/// emission, or being discarded without emitting anything.
struct TapCandidate: Codable, Equatable {
    let side: CmdSide
    var invalidated: Bool
}

// MARK: - LanguagePair

/// User-configurable pair of "input source assigned to left Cmd" / "input
/// source assigned to right Cmd" (FR2).
///
/// Invariant: both fields must be valid input source identifiers at the
/// moment they are saved (validated against `InputSourceProviding` in the
/// UI), but they are **not required to differ** — a duplicate is allowed
/// and is not an error.
///
/// `Codable` so it can round-trip through `UserDefaults`.
struct LanguagePair: Codable, Equatable {
    let leftCmdInputSourceID: String
    let rightCmdInputSourceID: String

    /// Default pair used when the user has never saved a value (FR2.3).
    static let `default` = LanguagePair(
        leftCmdInputSourceID: "com.apple.keylayout.ABC",
        rightCmdInputSourceID: "com.apple.keylayout.Russian"
    )
}

// MARK: - InputSourceDescriptor

/// A single input source installed on the system (FR2.2).
///
/// Invariant: the list of descriptors is built dynamically from the system
/// each time it is requested — it is not cached persistently, since input
/// sources may be added/removed by the user at any time (see
/// `SwitchOutcome` below).
struct InputSourceDescriptor: Codable, Equatable, Hashable, Identifiable {
    /// e.g. "com.apple.keylayout.ABC"
    let id: String
    /// e.g. "ABC" / "Russian"
    let displayName: String
}

// MARK: - EventTapStatus

/// Status of the low-level keyboard event tap.
///
/// Invariant: `.active` is only possible if Input Monitoring permission has
/// been granted (the tap is never created before permission exists), so
/// `.disabledNoPermission` and `.active` are mutually exclusive by
/// construction rather than by an additional check.
enum EventTapStatus: Equatable {
    case disabledNoPermission
    case active
    case disabledByError(String)
}

// MARK: - SwitchOutcome

/// Result of an attempt to switch the active input source (elaboration of
/// what happens after `InputSourceSwitching.switchTo()`).
///
/// Invariant: `.sourceNotFound` occurs when a `LanguagePair` references an
/// input source identifier that no longer exists on the system (the user
/// removed it after configuring the pair). This is not an application
/// crash/error, but an expected (if undesirable) business outcome.
enum SwitchOutcome: Equatable {
    case succeeded
    case sourceNotFound(side: CmdSide)
}

// MARK: - TransientNotice

/// Transient warning shown in the menu bar / settings window when a
/// `SwitchOutcome.sourceNotFound` occurs.
///
/// Invariant: not persisted — exists only in memory until the next event
/// replaces it (see `business-rules.md` BR-3). Not to be confused with
/// `LanguagePair` — the saved pair value itself is never changed
/// automatically as a result of `sourceNotFound`.
struct TransientNotice: Equatable, Identifiable {
    let id = UUID()
    let side: CmdSide
    /// e.g. "Источник для правого Cmd больше не найден"
    let message: String
}
