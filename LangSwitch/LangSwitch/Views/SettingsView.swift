//
//  SettingsView.swift
//  LangSwitch
//
//  SwiftUI content view for the settings window (hosted by an `NSWindow` /
//  `NSHostingView` created in `AppCoordinator.openSettings()`).
//
//  Depends directly on the three services `component-methods.md`'s
//  `SettingsPresenting` describes (`InputSourceProviding` for the picker
//  contents, `LanguagePairStoring` for the current selection + persistence,
//  `PermissionMonitoring` for the permission status line) rather than on
//  `AppCoordinating` — `AppCoordinator` passes its already-owned instances
//  into this view's `init` (see `openSettings()`), since it constructs this
//  window directly and no other component needs to reach the settings UI.
//
//  Requirements covered:
//  - FR3.3: pick left/right Cmd input source from
//    `InputSourceRegistry.availableInputSources()`; show Input Monitoring
//    permission status.
//  - FR5.5: permission status text.
//  - BR-5/BR-11: selecting the same input source for both sides is allowed —
//    no validation blocks it.
//

import AppKit
import Combine
import SwiftUI

// MARK: - SettingsView

struct SettingsView: View {

    @StateObject private var viewModel: SettingsViewModel

    private let permissionMonitor: PermissionMonitoring

    init(
        languagePairStore: LanguagePairStoring,
        inputSourceRegistry: InputSourceProviding,
        permissionMonitor: PermissionMonitoring
    ) {
        self.permissionMonitor = permissionMonitor
        _viewModel = StateObject(wrappedValue: SettingsViewModel(
            languagePairStore: languagePairStore,
            inputSourceRegistry: inputSourceRegistry,
            permissionMonitor: permissionMonitor
        ))
    }

    var body: some View {
        Form {
            Section {
                Picker("Левый Cmd", selection: $viewModel.leftInputSourceID) {
                    ForEach(viewModel.availableInputSources) { source in
                        Text(source.displayName).tag(source.id)
                    }
                }

                Picker("Правый Cmd", selection: $viewModel.rightInputSourceID) {
                    ForEach(viewModel.availableInputSources) { source in
                        Text(source.displayName).tag(source.id)
                    }
                }
            }

            Section {
                Text(permissionStatusText)
                    .foregroundStyle(viewModel.permissionGranted ? Color.secondary : Color.orange)

                if !viewModel.permissionGranted {
                    Button("Запросить разрешение") {
                        permissionMonitor.requestAccess()
                    }

                    Button("Открыть Настройки…") {
                        openInputMonitoringSettings()
                    }
                }
            } header: {
                Text("Разрешение")
            }
        }
        .formStyle(.grouped)
        .padding()
        .frame(minWidth: 380, minHeight: 240)
        .onChange(of: viewModel.leftInputSourceID) { _, _ in
            viewModel.applySelection()
        }
        .onChange(of: viewModel.rightInputSourceID) { _, _ in
            viewModel.applySelection()
        }
    }

    private var permissionStatusText: String {
        viewModel.permissionGranted
            ? "Input Monitoring: разрешение предоставлено"
            : "Input Monitoring: разрешение не предоставлено"
    }

    private func openInputMonitoringSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

// MARK: - SettingsViewModel

/// Bridges the three injected services into `@Published`/`@Binding`-friendly
/// state for `SettingsView`, and applies picker changes back to
/// `LanguagePairStoring.save(_:)` (BR-5: no validation blocks saving the
/// same source on both sides).
@MainActor
private final class SettingsViewModel: ObservableObject {

    @Published var leftInputSourceID: String
    @Published var rightInputSourceID: String
    @Published private(set) var availableInputSources: [InputSourceDescriptor]
    @Published private(set) var permissionGranted = true

    private let languagePairStore: LanguagePairStoring
    private var cancellables = Set<AnyCancellable>()

    /// Guards against `applySelection()` re-saving (and the resulting
    /// `currentPair` republish) while the pickers are just being synced from
    /// an externally-driven pair update.
    private var isSyncingFromStore = false

    init(
        languagePairStore: LanguagePairStoring,
        inputSourceRegistry: InputSourceProviding,
        permissionMonitor: PermissionMonitoring
    ) {
        self.languagePairStore = languagePairStore

        let initialPair = languagePairStore.loadCurrentPair()
        self.leftInputSourceID = initialPair.leftCmdInputSourceID
        self.rightInputSourceID = initialPair.rightCmdInputSourceID
        self.availableInputSources = inputSourceRegistry.availableInputSources()

        languagePairStore.currentPair
            .receive(on: DispatchQueue.main)
            .sink { [weak self] pair in
                self?.syncPickers(from: pair)
            }
            .store(in: &cancellables)

        permissionMonitor.permissionStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] granted in
                self?.permissionGranted = granted
            }
            .store(in: &cancellables)
    }

    /// Called on every picker change. Per BR-5/BR-11, the same source
    /// selected on both sides is valid and saved as-is — no blocking
    /// validation.
    func applySelection() {
        guard !isSyncingFromStore else { return }
        languagePairStore.save(LanguagePair(
            leftCmdInputSourceID: leftInputSourceID,
            rightCmdInputSourceID: rightInputSourceID
        ))
    }

    private func syncPickers(from pair: LanguagePair) {
        isSyncingFromStore = true
        leftInputSourceID = pair.leftCmdInputSourceID
        rightInputSourceID = pair.rightCmdInputSourceID
        isSyncingFromStore = false
    }
}
