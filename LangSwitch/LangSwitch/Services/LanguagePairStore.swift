//
//  LanguagePairStore.swift
//  LangSwitch
//
//  Persists the user-configured `LanguagePair` (FR2.1–FR2.3) and publishes
//  changes to it via Combine. Protocol shape is fixed by
//  `aidlc-docs/inception/application-design/component-methods.md` and must
//  not be altered here.
//
//  Business rules covered:
//  - BR-5:  saving the same input source for both left and right Cmd is
//           allowed — this store performs no such validation.
//  - BR-12: the saved pair survives app restarts (persisted in
//           `UserDefaults`); when nothing has been saved yet, `LanguagePair
//           .default` (ABC / Russian) is used.
//

import Foundation
import Combine

// MARK: - LanguagePairStoring

protocol LanguagePairStoring {
    /// Текущая пара языков; публикует изменения через Combine
    var currentPair: AnyPublisher<LanguagePair, Never> { get }

    /// Сохранить новую пару языков (персистентно)
    func save(_ pair: LanguagePair)

    /// Загрузить сохранённую пару (или пару по умолчанию, если не задана)
    func loadCurrentPair() -> LanguagePair
}

// MARK: - LanguagePairStore

/// `UserDefaults`-backed implementation of `LanguagePairStoring`.
///
/// The current pair is cached in a `CurrentValueSubject` so subscribers get
/// the current value immediately on subscribe, and a fresh value every time
/// `save(_:)` is called — without re-reading `UserDefaults` on every access.
final class LanguagePairStore: LanguagePairStoring {

    private static let storageKey = "LangSwitch.currentLanguagePair"

    private let userDefaults: UserDefaults
    private let subject: CurrentValueSubject<LanguagePair, Never>

    var currentPair: AnyPublisher<LanguagePair, Never> {
        subject.eraseToAnyPublisher()
    }

    /// - Parameter userDefaults: injectable so tests can use an isolated
    ///   suite instead of touching the real user's defaults. Defaults to
    ///   `.standard` for production use.
    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        self.subject = CurrentValueSubject(LanguagePairStore.load(from: userDefaults))
    }

    func save(_ pair: LanguagePair) {
        if let data = try? JSONEncoder().encode(pair) {
            userDefaults.set(data, forKey: Self.storageKey)
        }
        subject.send(pair)
    }

    func loadCurrentPair() -> LanguagePair {
        LanguagePairStore.load(from: userDefaults)
    }

    /// Decodes the persisted pair from `defaults`, falling back to
    /// `LanguagePair.default` (BR-12) when nothing is stored or decoding
    /// fails (e.g. corrupted/legacy data).
    private static func load(from defaults: UserDefaults) -> LanguagePair {
        guard
            let data = defaults.data(forKey: storageKey),
            let pair = try? JSONDecoder().decode(LanguagePair.self, from: data)
        else {
            return .default
        }
        return pair
    }
}
