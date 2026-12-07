//
//  InputSourceSwitcher.swift
//  LangSwitch
//
//  Switches the active keyboard input source via the Text Input Source
//  Services API. Protocol shape is fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` and must
//  not be altered here.
//
//  Business rules covered:
//  - BR-3: switching is an unconditional direct assignment — no confirmation
//          dialog, no debouncing, no toggle semantics. If a matching input
//          source is found, the switch is attempted immediately (FR1.3–FR1.5).
//  - BR-4: if the configured input source id no longer exists on the system,
//          no switch is performed, the outcome is `false`, and the failure
//          is logged (FR6.1). This type has no knowledge of `LanguagePair` /
//          `TransientNotice` — surfacing `SwitchOutcome.sourceNotFound` to
//          the UI is `AppCoordinator`'s responsibility, driven by this
//          method's `Bool` result.
//
//  Note: this component never touches keystroke content (BR-13 is N/A here
//  by construction — it only ever sees input source identifiers).
//

import Carbon.HIToolbox
import os.log

// MARK: - InputSourceSwitching

protocol InputSourceSwitching {
    /// Переключить активный источник ввода на указанный идентификатор (например, "com.apple.keylayout.Russian")
    /// Возвращает false, если источник с таким идентификатором не найден или переключение не удалось
    func switchTo(inputSourceID: String) -> Bool
}

// MARK: - InputSourceSwitcher

/// `TISSelectInputSource`-backed implementation of `InputSourceSwitching`.
final class InputSourceSwitcher: InputSourceSwitching {

    private static let logger = Logger(subsystem: "com.oleg.langswitch", category: "InputSourceSwitcher")

    func switchTo(inputSourceID: String) -> Bool {
        guard let source = Self.findInputSource(id: inputSourceID) else {
            Self.logger.error("Input source not found: \(inputSourceID, privacy: .public)")
            return false
        }

        let status = TISSelectInputSource(source)
        guard status == noErr else {
            Self.logger.error("TISSelectInputSource failed for \(inputSourceID, privacy: .public), OSStatus=\(status, privacy: .public)")
            return false
        }

        Self.logger.debug("Switched active input source to \(inputSourceID, privacy: .public)")
        return true
    }

    /// Looks up the enabled/selectable `TISInputSource` whose
    /// `kTISPropertyInputSourceID` equals `id`, or `nil` if none exists
    /// (BR-4 "not found" case — e.g. the user removed the input source
    /// after configuring the pair).
    private static func findInputSource(id: String) -> TISInputSource? {
        // `includeAllInstalled: false` restricts the list to input sources
        // currently enabled/selectable by the user — matching what
        // `TISSelectInputSource` can actually switch to.
        guard let list = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] else {
            return nil
        }

        return list.first { source in
            guard let rawID = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
                return false
            }
            let sourceID = Unmanaged<CFString>.fromOpaque(rawID).takeUnretainedValue() as String
            return sourceID == id
        }
    }
}
