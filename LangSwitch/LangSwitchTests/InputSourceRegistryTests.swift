//
//  InputSourceRegistryTests.swift
//  LangSwitchTests
//
//  Unit tests for the pure "raw TIS-derived data → [InputSourceDescriptor]"
//  mapping/filtering logic in `InputSourceRegistry` (Step 16 of the code
//  generation plan). No real Text Input Source Services calls are made —
//  fixture raw data is injected via the `rawSourceProvider` seam / passed
//  directly to the pure `InputSourceRegistry.map(rawSources:)` function.
//
//  Business rule covered:
//  - BR-11: the list of selectable input sources is always derived fresh
//    from raw data — this suite verifies the filtering rule itself (only
//    user-selectable keyboard layout sources are surfaced, non-selectable
//    palette-type sources are excluded) and the id/displayName mapping.
//

import XCTest
@testable import LangSwitch

final class InputSourceRegistryTests: XCTestCase {

    // MARK: - Fixtures

    private let selectableABC = InputSourceRegistry.RawInputSource(
        id: "com.apple.keylayout.ABC",
        name: "ABC",
        isSelectable: true
    )

    private let selectableRussian = InputSourceRegistry.RawInputSource(
        id: "com.apple.keylayout.Russian",
        name: "Russian",
        isSelectable: true
    )

    /// A non-selectable palette-type source (e.g. an Emoji & Symbols
    /// palette or handwriting input mode) that is installed but cannot be
    /// chosen by the user as a keyboard layout — must be excluded per
    /// BR-11/FR2.2.
    private let nonSelectablePalette = InputSourceRegistry.RawInputSource(
        id: "com.apple.CharacterPaletteIM",
        name: "Character Palette",
        isSelectable: false
    )

    // MARK: - Tests

    /// Only selectable keyboard layout sources should appear in the
    /// mapped output; non-selectable palette-type sources must be
    /// filtered out entirely.
    func test_map_excludesNonSelectableSources() {
        let raw = [selectableABC, nonSelectablePalette, selectableRussian]

        let result = InputSourceRegistry.map(rawSources: raw)

        XCTAssertEqual(result.count, 2)
        XCTAssertTrue(result.contains(InputSourceDescriptor(id: "com.apple.keylayout.ABC", displayName: "ABC")))
        XCTAssertTrue(result.contains(InputSourceDescriptor(id: "com.apple.keylayout.Russian", displayName: "Russian")))
        XCTAssertFalse(result.contains { $0.id == "com.apple.CharacterPaletteIM" })
    }

    /// `id`/`displayName` must map directly and correctly from the raw
    /// fixture's `id`/`name` fields.
    func test_map_mapsIdAndDisplayNameCorrectly() {
        let raw = [selectableABC]

        let result = InputSourceRegistry.map(rawSources: raw)

        XCTAssertEqual(result, [InputSourceDescriptor(id: "com.apple.keylayout.ABC", displayName: "ABC")])
    }

    /// An empty fixture list must produce an empty result without
    /// crashing.
    func test_map_emptyInput_returnsEmptyResult() {
        let result = InputSourceRegistry.map(rawSources: [])

        XCTAssertTrue(result.isEmpty)
    }

    /// A fixture list containing only non-selectable sources must also
    /// produce an empty result.
    func test_map_allNonSelectable_returnsEmptyResult() {
        let raw = [nonSelectablePalette]

        let result = InputSourceRegistry.map(rawSources: raw)

        XCTAssertTrue(result.isEmpty)
    }

    /// End-to-end through the injectable seam: `InputSourceRegistry`
    /// initialized with a fixture `rawSourceProvider` must surface only
    /// the selectable sources, built fresh on every call (BR-11) rather
    /// than cached.
    func test_availableInputSources_usesInjectedProviderAndFiltersNonSelectable() {
        let registry = InputSourceRegistry(rawSourceProvider: {
            [self.selectableABC, self.nonSelectablePalette, self.selectableRussian]
        })

        let result = registry.availableInputSources()

        XCTAssertEqual(
            Set(result),
            Set([
                InputSourceDescriptor(id: "com.apple.keylayout.ABC", displayName: "ABC"),
                InputSourceDescriptor(id: "com.apple.keylayout.Russian", displayName: "Russian"),
            ])
        )
    }
}
