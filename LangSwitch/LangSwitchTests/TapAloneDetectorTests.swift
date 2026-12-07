//
//  TapAloneDetectorTests.swift
//  LangSwitchTests
//
//  Covers the tap-alone state machine (Step 14 of the code generation plan):
//  clean tap emission, invalidation by an interleaving keyDown, and
//  concurrent-taps semantics where the opposite Cmd side going down
//  invalidates the current candidate. See
//  `aidlc-docs/construction/LangSwitch/functional-design/business-logic-model.md`
//  §1 and `business-rules.md` BR-1/BR-2.
//
//  Testing approach: real `CGEvent` instances, constructed via
//  `CGEvent(keyboardEventSource: nil, virtualKey:keyDown:)`. This was
//  verified to work reliably in a headless/no-display sandbox (no HID
//  system state or display connection is required for construction — only
//  for *posting* events, which these tests never do), so the "thin adapter
//  + pure function" fallback described in the code generation plan was not
//  needed. Synthetic Cmd down/up events automatically carry the correct
//  device-dependent left/right bits
//  (`NX_DEVICELCMDKEYMASK`/`NX_DEVICERCMDKEYMASK`) and `.maskCommand` from
//  `CGEvent`'s own construction logic, without any manual flag manipulation.
//

import XCTest
import CoreGraphics
import Combine
@testable import LangSwitch

final class TapAloneDetectorTests: XCTestCase {

    private var detector: TapAloneDetector!
    private var emitted: [CmdSide] = []
    private var cancellable: AnyCancellable?

    // MARK: - Keycodes (kVK_Command / kVK_RightCommand)

    private static let leftCommandKeycode: Int64 = 0x37
    private static let rightCommandKeycode: Int64 = 0x36

    /// An arbitrary ordinary key (kVK_ANSI_A). Only its *type* matters for
    /// the detector (`.keyDown`) — its identity/content is never inspected.
    private static let ordinaryKeyKeycode: Int64 = 0x00

    override func setUp() {
        super.setUp()
        detector = TapAloneDetector()
        emitted = []
        cancellable = detector.tapAloneEvents.sink { [weak self] side in
            self?.emitted.append(side)
        }
    }

    override func tearDown() {
        cancellable?.cancel()
        cancellable = nil
        detector = nil
        emitted = []
        super.tearDown()
    }

    // MARK: - Event construction helpers

    private func commandEvent(keycode: Int64, keyDown: Bool) -> CGEvent {
        guard let event = CGEvent(
            keyboardEventSource: nil,
            virtualKey: CGKeyCode(keycode),
            keyDown: keyDown
        ) else {
            XCTFail("Failed to construct synthetic CGEvent for keycode \(keycode)")
            return CGEvent(source: nil)!
        }
        return event
    }

    private func leftCommandDown() -> CGEvent { commandEvent(keycode: Self.leftCommandKeycode, keyDown: true) }
    private func leftCommandUp() -> CGEvent { commandEvent(keycode: Self.leftCommandKeycode, keyDown: false) }
    private func rightCommandDown() -> CGEvent { commandEvent(keycode: Self.rightCommandKeycode, keyDown: true) }
    private func rightCommandUp() -> CGEvent { commandEvent(keycode: Self.rightCommandKeycode, keyDown: false) }

    private func ordinaryKeyDown() -> CGEvent {
        guard let event = CGEvent(
            keyboardEventSource: nil,
            virtualKey: CGKeyCode(Self.ordinaryKeyKeycode),
            keyDown: true
        ) else {
            XCTFail("Failed to construct synthetic ordinary keyDown CGEvent")
            return CGEvent(source: nil)!
        }
        return event
    }

    private func process(_ event: CGEvent) {
        detector.process(event, type: event.type)
    }

    // MARK: - Scenario 1: clean tap on left -> emits .left

    func testCleanTapOnLeftEmitsLeft() {
        process(leftCommandDown())
        process(leftCommandUp())

        XCTAssertEqual(emitted, [.left])
    }

    // MARK: - Scenario 2: clean tap on right -> emits .right

    func testCleanTapOnRightEmitsRight() {
        process(rightCommandDown())
        process(rightCommandUp())

        XCTAssertEqual(emitted, [.right])
    }

    // MARK: - Scenario 3: tap on left interrupted by an interleaving keyDown -> no emission

    func testLeftTapInterruptedByKeyDownDoesNotEmitAndReturnsToIdle() {
        process(leftCommandDown())
        process(ordinaryKeyDown())
        process(leftCommandUp())

        XCTAssertTrue(emitted.isEmpty)

        // Returned cleanly to Idle: a subsequent, uninterrupted tap on the
        // same side must emit normally.
        process(leftCommandDown())
        process(leftCommandUp())

        XCTAssertEqual(emitted, [.left])
    }

    // MARK: - Scenario 4: concurrent taps — right Cmd down invalidates left's candidate;
    // right's own clean release still emits .right unaffected.

    func testConcurrentTapsRightInvalidatesLeftButRightStillEmits() {
        process(leftCommandDown())   // left -> Candidate
        process(rightCommandDown())  // right -> Candidate; left invalidated (opposite modifier)
        process(leftCommandUp())     // left -> Idle, no emit (was invalidated)
        process(rightCommandUp())    // right -> emit (own candidate never invalidated)

        XCTAssertEqual(emitted, [.right])
    }

    // MARK: - Additional: ordinary keyDown with no live candidate is a no-op

    func testOrdinaryKeyDownWithNoCandidateDoesNothing() {
        process(ordinaryKeyDown())

        XCTAssertTrue(emitted.isEmpty)

        // Sides remain Idle: a subsequent clean tap still emits.
        process(leftCommandDown())
        process(leftCommandUp())

        XCTAssertEqual(emitted, [.left])
    }

    // MARK: - Additional: independent sides — a clean right tap while left is Idle
    // does not interfere with a subsequent left tap.

    func testIndependentSidesDoNotInterfereAfterResolution() {
        process(rightCommandDown())
        process(rightCommandUp())
        process(leftCommandDown())
        process(leftCommandUp())

        XCTAssertEqual(emitted, [.right, .left])
    }
}
