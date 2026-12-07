//
//  LanguagePairStoreTests.swift
//  LangSwitchTests
//
//  Covers BR-5 (same input source allowed on both sides), BR-12
//  (persistence + default fallback), and FR2.1/FR2.3.
//

import XCTest
import Combine
@testable import LangSwitch

final class LanguagePairStoreTests: XCTestCase {

    private static let suiteName = "LanguagePairStoreTests"

    private var userDefaults: UserDefaults!
    private var cancellables: Set<AnyCancellable> = []

    override func setUp() {
        super.setUp()
        userDefaults = UserDefaults(suiteName: Self.suiteName)
        userDefaults.removePersistentDomain(forName: Self.suiteName)
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: Self.suiteName)
        userDefaults = nil
        cancellables.removeAll()
        super.tearDown()
    }

    // MARK: - Default pair

    func testLoadCurrentPairReturnsDefaultWhenNothingSaved() {
        let store = LanguagePairStore(userDefaults: userDefaults)

        XCTAssertEqual(store.loadCurrentPair(), LanguagePair.default)
    }

    // MARK: - Round-trip persistence (BR-12)

    func testSaveThenLoadCurrentPairRoundTripsAcrossFreshStoreInstance() {
        let pair = LanguagePair(
            leftCmdInputSourceID: "com.apple.keylayout.German",
            rightCmdInputSourceID: "com.apple.keylayout.French"
        )

        let firstStore = LanguagePairStore(userDefaults: userDefaults)
        firstStore.save(pair)

        // Fresh instance, same suite — must read back the persisted value.
        let secondStore = LanguagePairStore(userDefaults: userDefaults)

        XCTAssertEqual(secondStore.loadCurrentPair(), pair)
    }

    // MARK: - Publisher emits on save

    func testSaveTriggersCurrentPairPublisherToEmitNewValue() {
        let store = LanguagePairStore(userDefaults: userDefaults)
        let newPair = LanguagePair(
            leftCmdInputSourceID: "com.apple.keylayout.Spanish",
            rightCmdInputSourceID: "com.apple.keylayout.Italian"
        )

        var received: [LanguagePair] = []
        let expectation = expectation(description: "publisher emits saved pair")

        store.currentPair
            .sink { pair in
                received.append(pair)
                if pair == newPair {
                    expectation.fulfill()
                }
            }
            .store(in: &cancellables)

        store.save(newPair)

        wait(for: [expectation], timeout: 1.0)

        // First emission on subscribe is the default, second is the saved pair.
        XCTAssertEqual(received.first, LanguagePair.default)
        XCTAssertEqual(received.last, newPair)
    }

    // MARK: - Same source allowed on both sides (BR-5)

    func testSameInputSourceAllowedForBothLeftAndRight() {
        let store = LanguagePairStore(userDefaults: userDefaults)
        let samePair = LanguagePair(
            leftCmdInputSourceID: "com.apple.keylayout.ABC",
            rightCmdInputSourceID: "com.apple.keylayout.ABC"
        )

        store.save(samePair)

        XCTAssertEqual(store.loadCurrentPair(), samePair)
    }
}
