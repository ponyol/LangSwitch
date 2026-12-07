//
//  InputSourceRegistry.swift
//  LangSwitch
//
//  Enumerates the keyboard input sources installed on the system (FR2.2).
//  Protocol shape is fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` and must
//  not be altered here.
//
//  Business rules covered:
//  - BR-11: the list is rebuilt from the system on every call to
//           `availableInputSources()` — never cached across calls and never
//           hardcoded — since input sources may be added/removed by the
//           user at any time.
//  - FR2.2: only input sources that are actually installed *and* selectable
//           by the user are offered (palette/ink/non-keyboard input modes
//           that cannot be chosen as a keyboard layout are excluded).
//

import Foundation
import Carbon.HIToolbox

// MARK: - InputSourceProviding

protocol InputSourceProviding {
    /// Список всех источников ввода, установленных в системе и доступных для выбора
    func availableInputSources() -> [InputSourceDescriptor]
}

// MARK: - InputSourceRegistry

/// Text Input Source Services–backed implementation of
/// `InputSourceProviding`.
///
/// The heavy lifting of talking to `TISCreateInputSourceList` is isolated
/// behind an injectable `rawSourceProvider` closure so tests can supply
/// fixture data without touching real system APIs. The actual
/// filtering/mapping rule (BR-11 / FR2.2) lives in the pure, standalone
/// `InputSourceRegistry.map(rawSources:)` function so it can be unit-tested
/// in isolation from both the closure and the TIS API.
final class InputSourceRegistry: InputSourceProviding {

    /// Minimal raw shape extracted from a `TISInputSource`: just enough for
    /// the pure mapping/filtering logic to work with, independent of Carbon
    /// types. Exposed so tests can build fixtures without any Carbon
    /// dependency.
    struct RawInputSource {
        let id: String
        let name: String
        let isSelectable: Bool
    }

    /// Injectable seam: produces the raw, unfiltered list of input sources
    /// currently installed on the system. Defaults to the real
    /// TIS-backed implementation for production use; tests inject fixture
    /// data instead.
    private let rawSourceProvider: () -> [RawInputSource]

    /// - Parameter rawSourceProvider: injectable so tests can supply fixture
    ///   raw data instead of calling `TISCreateInputSourceList`. Defaults to
    ///   the real Text Input Source Services–backed implementation.
    init(rawSourceProvider: @escaping () -> [RawInputSource] = InputSourceRegistry.fetchFromTIS) {
        self.rawSourceProvider = rawSourceProvider
    }

    /// Per BR-11, the list is built fresh from the system on every call —
    /// it is never cached across invocations.
    func availableInputSources() -> [InputSourceDescriptor] {
        InputSourceRegistry.map(rawSources: rawSourceProvider())
    }

    // MARK: - Pure mapping/filtering logic (unit-testable in isolation)

    /// Pure transformation "raw TIS-derived data → `[InputSourceDescriptor]`".
    ///
    /// Filters out any source that is not user-selectable (e.g. palette/ink
    /// input modes) — per FR2.2, only sources that are actually installed
    /// *and* selectable by the user belong in the result (BR-11).
    static func map(rawSources: [RawInputSource]) -> [InputSourceDescriptor] {
        rawSources
            .filter { $0.isSelectable }
            .map { InputSourceDescriptor(id: $0.id, displayName: $0.name) }
    }

    // MARK: - Real TIS-backed raw data provider (default production seam)

    /// Queries `TISCreateInputSourceList` for every installed input source
    /// and extracts the raw properties needed by `map(rawSources:)`.
    ///
    /// `includeAllInstalled: true` is passed so that sources which are
    /// installed but not currently enabled are still visible to the pure
    /// filter below (the filter itself decides selectability via
    /// `kTISPropertyInputSourceIsSelectCapable`, not via enabled state).
    static func fetchFromTIS() -> [RawInputSource] {
        guard
            let list = TISCreateInputSourceList(nil, true)?.takeRetainedValue() as? [TISInputSource]
        else {
            return []
        }

        return list.compactMap { source -> RawInputSource? in
            guard let id = stringProperty(source, kTISPropertyInputSourceID) else {
                return nil
            }
            let name = stringProperty(source, kTISPropertyLocalizedName) ?? id
            let isSelectable = boolProperty(source, kTISPropertyInputSourceIsSelectCapable)
            return RawInputSource(id: id, name: name, isSelectable: isSelectable)
        }
    }

    /// Reads a `CFString`-typed TIS property as a Swift `String`.
    private static func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    /// Reads a `CFBoolean`-typed TIS property as a Swift `Bool`. Absent
    /// properties are treated as `false` (not selectable), which is the
    /// safe default for filtering.
    private static func boolProperty(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue() == kCFBooleanTrue
    }
}
