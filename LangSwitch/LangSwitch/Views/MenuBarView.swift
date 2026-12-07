//
//  MenuBarView.swift
//  LangSwitch
//
//  SwiftUI content view for the `MenuBarExtra` scene (`LangSwitchApp.swift`).
//  Presented in `.window` style, so plain `Button`/`VStack` content (rather
//  than a native `Menu`) is the right shape here.
//
//  Depends only on `AppCoordinating` — never reaches into
//  `LanguagePairStore`/`InputSourceRegistry`/`PermissionMonitor` directly.
//  `AppCoordinator` proxies the two status publishers it needs
//  (`currentLanguagePair`, `permissionStatus`) alongside the pre-existing
//  `transientNotices`, so this view has a single dependency to construct
//  with and to preview/fake in isolation.
//
//  Requirements covered:
//  - FR3.1/FR3.2: menu bar icon (label, set in `LangSwitchApp.swift`) with a
//    menu offering the current language pair status, "Настройки…" and
//    "Выйти".
//  - FR5.5: shows a warning when Input Monitoring permission isn't granted.
//  - Functional Design Вопрос 2 = B: shows a short-lived warning when a
//    tap-alone switch fails (`AppCoordinator.transientNotices`), auto
//    dismissed after a few seconds.
//

import Combine
import SwiftUI

// MARK: - MenuBarView

struct MenuBarView: View {

    @StateObject private var viewModel: MenuBarViewModel

    private let coordinator: AppCoordinating

    init(coordinator: AppCoordinating) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: MenuBarViewModel(coordinator: coordinator))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pairStatusText)
                .font(.headline)

            if !viewModel.permissionGranted {
                Text("⚠️ Нет разрешения Input Monitoring")
                    .font(.caption)
                    .foregroundStyle(.orange)

                Button("Открыть Настройки…") {
                    coordinator.openInputMonitoringSettings()
                }
                .font(.caption)
            }

            if let notice = viewModel.activeNotice {
                Text("⚠️ \(notice.message)")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Divider()

            Button("Настройки…") {
                coordinator.openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)

            Button("Выйти") {
                coordinator.quit()
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(12)
        .frame(minWidth: 220)
    }

    /// e.g. "ABC ⇄ Russian" — derives a short display name from each input
    /// source id's last dot-separated component (e.g.
    /// "com.apple.keylayout.Russian" -> "Russian"). Kept simple deliberately:
    /// this is a small personal-tool menu, not a full settings surface, so a
    /// full `InputSourceRegistry` lookup (id -> localized display name) is
    /// left to `SettingsView`.
    private var pairStatusText: String {
        "\(shortName(viewModel.currentPair.leftCmdInputSourceID)) ⇄ \(shortName(viewModel.currentPair.rightCmdInputSourceID))"
    }

    private func shortName(_ inputSourceID: String) -> String {
        inputSourceID.split(separator: ".").last.map(String.init) ?? inputSourceID
    }
}

// MARK: - MenuBarViewModel

/// Bridges `AppCoordinating`'s Combine publishers into `@Published` state
/// `MenuBarView` can observe, and owns the auto-dismiss timer for
/// `activeNotice`.
@MainActor
private final class MenuBarViewModel: ObservableObject {

    @Published private(set) var currentPair: LanguagePair = .default
    @Published private(set) var permissionGranted = true
    @Published private(set) var activeNotice: TransientNotice?

    private var cancellables = Set<AnyCancellable>()
    private var noticeDismissTask: Task<Void, Never>?

    /// How long a `TransientNotice` stays visible before auto-dismissing.
    private static let noticeDisplayDuration: Duration = .seconds(4)

    init(coordinator: AppCoordinating) {
        coordinator.currentLanguagePair
            .receive(on: DispatchQueue.main)
            .sink { [weak self] pair in
                self?.currentPair = pair
            }
            .store(in: &cancellables)

        coordinator.permissionStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] granted in
                self?.permissionGranted = granted
            }
            .store(in: &cancellables)

        coordinator.transientNotices
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notice in
                self?.show(notice)
            }
            .store(in: &cancellables)
    }

    private func show(_ notice: TransientNotice) {
        activeNotice = notice

        noticeDismissTask?.cancel()
        noticeDismissTask = Task { [weak self] in
            try? await Task.sleep(for: Self.noticeDisplayDuration)
            guard !Task.isCancelled else { return }
            // Only clear if this is still the notice we scheduled dismissal
            // for — a newer notice may have replaced it in the meantime.
            if self?.activeNotice?.id == notice.id {
                self?.activeNotice = nil
            }
        }
    }
}
