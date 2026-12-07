# Architecture Overview — LangSwitch (Code Generation)

Итоговая карта реализованного кода и трассируемость к требованиям. Дополняет `component-dependency.md` (Application Design) фактическим состоянием после Code Generation.

## Структура кода

```
LangSwitch/                                  # Xcode-проект (xcodegen, project.yml в корне)
├── LangSwitch.xcodeproj/
├── LangSwitch/
│   ├── App/
│   │   ├── LangSwitchApp.swift               # @main, MenuBarExtra scene
│   │   └── AppCoordinator.swift               # оркестратор
│   ├── Models/DomainModels.swift
│   ├── Services/
│   │   ├── LanguagePairStore.swift
│   │   ├── InputSourceRegistry.swift
│   │   ├── InputSourceSwitcher.swift
│   │   ├── PermissionMonitor.swift
│   │   ├── TapAloneDetector.swift
│   │   ├── LaunchThrottle.swift               # новый компонент, NFR Design
│   │   └── EventTapManager.swift
│   ├── Views/
│   │   ├── MenuBarView.swift
│   │   └── SettingsView.swift
│   ├── Info.plist                             # LSUIElement = true
│   └── LangSwitch.entitlements
└── LangSwitchTests/                           # 19 unit-тестов, все проходят
```

## Граф зависимостей (фактический, после генерации)

Совпадает с матрицей из `component-dependency.md`, с одним уточнением: `AppCoordinator` дополнительно зависит от `LaunchThrottle` (NFR Design) и владеет publisher'ом `transientNotices: AnyPublisher<TransientNotice, Never>` — публикуется при неудачном переключении раскладки (`InputSourceSwitcher.switchTo` → `false`). `AppCoordinating` также расширен двумя read-only publisher'ами (`currentLanguagePair`, `permissionStatus`) для UI-слоя (см. `frontend-summary.md`).

`EventTapManager` самостоятельно подписывается на `PermissionMonitor.permissionStatus` в своём `init` и вызывает `start()`/`stop()` автоматически — `AppCoordinator` не дублирует этот вызов, только запускает `permissionMonitor.startPolling()`.

## Трассируемость требований → код

| Требование/правило | Реализация |
|---|---|
| FR1.1–FR1.2 (детекция тап-алоне) | `TapAloneDetector.swift` |
| FR1.3–FR1.5, FR6.1 (переключение раскладки) | `InputSourceSwitcher.swift`, `AppCoordinator.swift` |
| FR2.1–FR2.3 (пара языков, персистентность) | `LanguagePairStore.swift` |
| FR2.2, BR-11 (список источников) | `InputSourceRegistry.swift` |
| FR3.1–FR3.3 (menu bar UI, настройки) | `LangSwitchApp.swift`, `MenuBarView.swift`, `SettingsView.swift` |
| FR4.1–FR4.2 (автозапуск, throttling) | `AppCoordinator.registerForLaunchAtLogin()`, `LaunchThrottle.swift` |
| FR5.1–FR5.5 (разрешение Input Monitoring) | `PermissionMonitor.swift`, отображение в `MenuBarView`/`SettingsView` |
| NFR1, NFR2 (производительность hot path, восстановление tap'а) | `EventTapManager.swift` (синхронный callback, приватный счётчик восстановлений) |
| NFR4, NFR5 (безопасность, personal tool) | `LangSwitch.entitlements`, отсутствие серверной инфраструктуры |
| BR-1…BR-13 | см. `business-logic-summary.md` |
| NFR Design — Launch Throttle | `LaunchThrottle.swift` |
| Functional Design Вопрос 2 = B (transient notice) | `AppCoordinator.transientNotices`, `MenuBarView.swift` |

## Верификация

`xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch build` — **BUILD SUCCEEDED**.
`xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch test` — **TEST SUCCEEDED** (19/19 тестов пройдено).
