//
//  AppCoordinator.swift
//  LangSwitch
//
//  Top-level orchestrator: constructs and wires together all 8 working
//  components plus `LaunchThrottle`, and owns the two cross-cutting
//  responsibilities that don't belong to any single leaf component:
//
//  1. Reacting to `TapAloneDetector.tapAloneEvents` by reading the current
//     `LanguagePair` and driving `InputSourceSwitcher.switchTo(inputSourceID:)`
//     (BR-3, BR-4).
//  2. Publishing a `TransientNotice` whenever a switch attempt fails because
//     the configured input source id no longer exists on the system — a
//     responsibility added at the Functional Design stage (Вопрос 2 = B),
//     on top of what `component-methods.md`'s `AppCoordinating` originally
//     specified (`start()` / `registerForLaunchAtLogin()` only).
//
//  `AppCoordinating` is extended here (beyond `component-methods.md`) with
//  `openSettings()`/`quit()` — the two imperative actions
//  `MenuBarPresenting` (see `component-methods.md` → `MenuBarController`)
//  delegates to — and `transientNotices`, so `MenuBarView`/`SettingsView`
//  (generated separately) have a single orchestrator to depend on instead
//  of reaching into individual services directly.
//
//  `LaunchThrottle` wiring (NFR Design `nfr-design-patterns.md` → "Launch
//  Throttle", `logical-components.md` → `LaunchThrottle`):
//  - `recordLaunch()` / `shouldThrottleAutoRestart()` are consulted at the
//    top of `start()`. Per Вопрос 4 = A, an active throttle never blocks the
//    app from starting normally (UI/event tap unaffected) — the only effect
//    is that `registerForLaunchAtLogin()` is skipped for this run.
//  - `recordCleanShutdown()` is called right before `quit()` terminates the
//    app, so the next launch can tell this exit was clean (not a crash).
//
//  `EventTapManager` note (Functional Design Вопрос 6 = A): per its own
//  generated implementation, `EventTapManager` already subscribes to
//  `permissionMonitor.permissionStatus` in its own `init` and calls
//  `start()`/`stop()` automatically on every permission transition,
//  including the initial value delivered immediately on subscription. So
//  `AppCoordinator` never calls `eventTapManager.start()` itself — doing so
//  would duplicate logic that's already fully automatic. `AppCoordinator`'s
//  only remaining responsibility toward that pipeline is kicking off
//  `permissionMonitor.startPolling()` so *later* permission transitions
//  (grant/revoke while already running, BR-8/BR-9) keep being detected.
//

import AppKit
import Combine
import Foundation
import ServiceManagement
import SwiftUI
import os

// MARK: - AppCoordinating

protocol AppCoordinating {
    /// Инициализировать и связать все компоненты; вызывается один раз при запуске приложения
    func start()

    /// Зарегистрировать приложение для автозапуска при логине (SMAppService)
    func registerForLaunchAtLogin()

    /// Открыть окно настроек (делегируется из `MenuBarView`)
    func openSettings()

    /// Открыть панель System Settings → Privacy & Security → Input
    /// Monitoring напрямую. Нужна как запасной путь: если пользователь уже
    /// один раз отклонил системный запрос разрешения, macOS больше не
    /// показывает диалог повторно (`requestAccess()`/`IOHIDRequestAccess`
    /// в этом случае ничего не покажет) — единственный способ выдать
    /// разрешение тогда — вручную включить тумблер в Настройках.
    func openInputMonitoringSettings()

    /// Завершить приложение (делегируется из `MenuBarView`)
    func quit()

    /// Поток транзиентных уведомлений о неудачном переключении раскладки
    /// (Functional Design Вопрос 2 = B, BR-4) — для отображения в menu bar /
    /// окне настроек.
    var transientNotices: AnyPublisher<TransientNotice, Never> { get }

    /// Текущая пара языков (проксируется от внутреннего `LanguagePairStore`)
    /// — для отображения статуса в `MenuBarView` (FR3.1–FR3.2), не давая ей
    /// напрямую зависеть от `LanguagePairStore`.
    var currentLanguagePair: AnyPublisher<LanguagePair, Never> { get }

    /// Текущий статус разрешения Input Monitoring (проксируется от
    /// внутреннего `PermissionMonitor`) — для отображения предупреждения в
    /// `MenuBarView` (FR5.5), не давая ей напрямую зависеть от
    /// `PermissionMonitor`.
    var permissionStatus: AnyPublisher<Bool, Never> { get }
}

// MARK: - AppCoordinator

final class AppCoordinator: AppCoordinating {

    private static let logger = Logger(subsystem: "com.oleg.langswitch", category: "AppCoordinator")

    // MARK: - Dependencies

    private let languagePairStore: LanguagePairStoring
    private let inputSourceRegistry: InputSourceProviding
    private let inputSourceSwitcher: InputSourceSwitching
    private let permissionMonitor: PermissionMonitoring
    private let tapAloneDetector: TapAloneDetecting
    private let launchThrottle: LaunchThrottling
    private let eventTapManager: EventTapManaging

    // MARK: - Transient notice publishing (Functional Design Вопрос 2 = B)

    private let transientNoticeSubject = PassthroughSubject<TransientNotice, Never>()

    var transientNotices: AnyPublisher<TransientNotice, Never> {
        transientNoticeSubject.eraseToAnyPublisher()
    }

    // MARK: - Status pass-through (for `MenuBarView`, see `AppCoordinating`)

    var currentLanguagePair: AnyPublisher<LanguagePair, Never> {
        languagePairStore.currentPair
    }

    var permissionStatus: AnyPublisher<Bool, Never> {
        permissionMonitor.permissionStatus
    }

    // MARK: - Settings window (owned here so repeated `openSettings()` calls
    // reuse a single window instead of stacking duplicates)

    private var settingsWindowController: NSWindowController?

    // MARK: - Subscriptions

    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    /// Constructs all 8 working components + `LaunchThrottle` with their
    /// production defaults and wires `EventTapManager`'s two dependencies.
    /// `LangSwitchApp` calls this parameterless initializer directly.
    init() {
        let languagePairStore = LanguagePairStore()
        let inputSourceRegistry = InputSourceRegistry()
        let inputSourceSwitcher = InputSourceSwitcher()
        let permissionMonitor = PermissionMonitor()
        let tapAloneDetector = TapAloneDetector()
        let launchThrottle = LaunchThrottle()

        self.languagePairStore = languagePairStore
        self.inputSourceRegistry = inputSourceRegistry
        self.inputSourceSwitcher = inputSourceSwitcher
        self.permissionMonitor = permissionMonitor
        self.tapAloneDetector = tapAloneDetector
        self.launchThrottle = launchThrottle
        self.eventTapManager = EventTapManager(
            permissionMonitor: permissionMonitor,
            tapAloneDetector: tapAloneDetector
        )
    }

    // MARK: - AppCoordinating

    func start() {
        // 0. Actually request Input Monitoring permission (bugfix: `checkNow()`/
        // the background poll only ever *read* the current status via
        // `IOHIDCheckAccess` — they never trigger the system prompt or
        // register the app in System Settings' Input Monitoring list.
        // `requestAccess()` is the only call that does that, so it must run
        // once at every launch, before anything else. Harmless/no-op if
        // already granted.
        permissionMonitor.requestAccess()

        // 1. Launch throttle (NFR Design "Launch Throttle"): record this
        // launch and consult the crash-loop guard *before* deciding whether
        // to (re)register auto-launch-at-login this run.
        launchThrottle.recordLaunch()
        if launchThrottle.shouldThrottleAutoRestart() {
            Self.logger.error("Launch throttle is active — skipping registerForLaunchAtLogin() for this run; app continues starting normally otherwise.")
        } else {
            registerForLaunchAtLogin()
        }

        // 2. Permission polling (FR5.3/BR-10). `EventTapManager` already
        // subscribed to `permissionMonitor.permissionStatus` in its own
        // `init` (before `start()` ever ran) and reacted to the initial
        // value, so no explicit `eventTapManager.start()` call is needed
        // here — starting the poll timer just keeps *future* transitions
        // (grant/revoke while running) flowing.
        permissionMonitor.startPolling()

        // 3. Tap-alone -> input source switch orchestration (BR-3, BR-4).
        tapAloneDetector.tapAloneEvents
            .sink { [weak self] side in
                self?.handleTapAlone(side: side)
            }
            .store(in: &cancellables)
    }

    func registerForLaunchAtLogin() {
        do {
            try SMAppService.mainApp.register()
            Self.logger.info("Registered app for launch-at-login via SMAppService.")
        } catch {
            Self.logger.error("Failed to register for launch-at-login: \(error.localizedDescription, privacy: .public)")
        }
    }

    func openSettings() {
        if let controller = settingsWindowController {
            controller.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 280),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "LangSwitch Settings"
        window.contentView = NSHostingView(rootView: SettingsView(
            languagePairStore: languagePairStore,
            inputSourceRegistry: inputSourceRegistry,
            permissionMonitor: permissionMonitor
        ))
        window.isReleasedWhenClosed = false
        window.center()

        let controller = NSWindowController(window: window)
        settingsWindowController = controller

        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func openInputMonitoringSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func quit() {
        launchThrottle.recordCleanShutdown()
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Tap-alone orchestration (BR-3, BR-4)

    private func handleTapAlone(side: CmdSide) {
        let pair = languagePairStore.loadCurrentPair()
        let inputSourceID: String
        switch side {
        case .left:
            inputSourceID = pair.leftCmdInputSourceID
        case .right:
            inputSourceID = pair.rightCmdInputSourceID
        }

        let succeeded = inputSourceSwitcher.switchTo(inputSourceID: inputSourceID)
        if succeeded {
            Self.logger.debug("Switched input source for \(String(describing: side), privacy: .public) Cmd tap-alone.")
        } else {
            Self.logger.error("Switch failed: input source \(inputSourceID, privacy: .public) not found for \(String(describing: side), privacy: .public) Cmd tap-alone.")
            transientNoticeSubject.send(
                TransientNotice(
                    side: side,
                    message: Self.notFoundMessage(for: side)
                )
            )
        }
    }

    private static func notFoundMessage(for side: CmdSide) -> String {
        switch side {
        case .left:
            return "Источник для левого Cmd больше не найден"
        case .right:
            return "Источник для правого Cmd больше не найден"
        }
    }
}
