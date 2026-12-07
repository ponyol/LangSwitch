//
//  LangSwitchApp.swift
//  LangSwitch
//
//  Entry point: SwiftUI `App` using a menu-bar-only `MenuBarExtra` scene
//  (no Dock icon / main window — see Info.plist `LSUIElement = true`).
//
//  Owns the single `AppCoordinator` instance for the whole app lifetime and
//  starts it once, as soon as the menu bar extra's label appears.
//

import SwiftUI

@main
struct LangSwitchApp: App {
    /// Top-level orchestrator: wires up all working components and owns
    /// their lifecycle. Implemented by another component (`AppCoordinator.swift`);
    /// referenced here only through its public protocol, `AppCoordinating`.
    private let coordinator: AppCoordinating = AppCoordinator()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(coordinator: coordinator)
        } label: {
            Image(systemName: "keyboard")
                .onAppear {
                    coordinator.start()
                }
        }
        .menuBarExtraStyle(.window)
    }
}
