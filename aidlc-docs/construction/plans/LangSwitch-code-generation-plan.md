# Code Generation Plan — LangSwitch

## Контекст

**Юнит**: единственный deployable-юнит `LangSwitch` (без декомпозиции — Units Generation пропущен). Проект greenfield, приложений-код в репозитории отсутствует.

**Зависимости юнита (внутренние, между компонентами)** — согласно `component-dependency.md`:
- Независимые ("листовые") компоненты, без зависимостей друг от друга: `TapAloneDetector`, `InputSourceSwitcher`, `InputSourceRegistry`, `LanguagePairStore`, `PermissionMonitor`, `LaunchThrottle` (новый, NFR Design).
- `EventTapManager` зависит от `PermissionMonitor` (подписка на статус) и передаёт события в `TapAloneDetector` (прямой вызов).
- `MenuBarController`/`SettingsWindowController` (UI) зависят от `LanguagePairStore`, `PermissionMonitor`, `InputSourceRegistry` (подписка/чтение).
- `AppCoordinator` — верхний оркестратор, зависит от всех 8 рабочих компонентов + новый `LaunchThrottle` (внедряется как DI-зависимость, NFR Design `logical-components.md`). Он также владеет новым publisher'ом транзиентных уведомлений о неудачном переключении раскладки (`TransientNotice`, Functional Design Вопрос 2 = B) — этой обязанности нет в `component-methods.md` Application Design, она добавлена на стадии Functional Design.
- Внешних зависимостей юнита (других юнитов/сервисов) нет — весь функционал в одном `.app`.

**Требования и бизнес-правила, покрываемые этим планом**: FR1–FR6, NFR1–NFR5 (`requirements.md`), BR-1…BR-13 (`business-rules.md`), паттерны NFR Design — Launch Throttle (clean-shutdown-flag, 5 крашей/5 мин), Hot-path performance (без изменений архитектуры), Event tap scope (без изменений). Технологические решения — Swift, SwiftUI `MenuBarExtra`, Combine, macOS 14+, `SMAppService`, `os_log`, Automatic Signing, сборка через `xcodebuild` CLI (`tech-stack-decisions.md`).

**Тестирование**: формального требования покрытия нет (NFR-Requirements Вопрос 5 = C). Юнит-тесты генерируются только для чисто-логических частей без побочных эффектов на системные API: `TapAloneDetector` (state machine тап-алоне), `LaunchThrottle` (алгоритм crash-detection), `InputSourceRegistry`/`LanguagePairStore` (валидация/трансформация данных). Компоненты, обёртывающие системные API напрямую (`EventTapManager`, `PermissionMonitor`, `InputSourceSwitcher`) и SwiftUI-views — без формальных unit-тестов; ручная проверка — на стадии Build and Test.

**Правила расположения кода** (`aidlc-state.md`, Critical Rules из `code-generation.md`):
- **Код приложения** — только в корне рабочего пространства `/Users/ponyol/my-projects/LangSwitch/`, никогда в `aidlc-docs/`.
- **Документация** (краткие markdown-сводки) — только в `aidlc-docs/construction/LangSwitch/code/`.
- Проект — нативный Xcode/Swift-проект (не generic `src/`/`tests/`/`config/` из общего паттерна "Greenfield single unit"), поэтому структура адаптирована под конвенции Xcode: `LangSwitch/LangSwitch.xcodeproj`, `LangSwitch/LangSwitch/` (исходники), `LangSwitch/LangSwitchTests/` (тесты).

---

## Структура проекта

```
/Users/ponyol/my-projects/LangSwitch/            # workspace root
├── LangSwitch/                                  # Xcode-проект
│   ├── LangSwitch.xcodeproj/
│   ├── LangSwitch/                               # Sources (target "LangSwitch")
│   │   ├── App/
│   │   │   ├── LangSwitchApp.swift               # @main, MenuBarExtra scene
│   │   │   └── AppCoordinator.swift
│   │   ├── Models/
│   │   │   └── DomainModels.swift                # CmdSide, TapCandidate, LanguagePair,
│   │   │                                         # InputSourceDescriptor, EventTapStatus,
│   │   │                                         # SwitchOutcome, TransientNotice
│   │   ├── Services/
│   │   │   ├── LanguagePairStore.swift
│   │   │   ├── InputSourceRegistry.swift
│   │   │   ├── InputSourceSwitcher.swift
│   │   │   ├── PermissionMonitor.swift
│   │   │   ├── TapAloneDetector.swift
│   │   │   ├── LaunchThrottle.swift
│   │   │   └── EventTapManager.swift
│   │   ├── Views/
│   │   │   ├── MenuBarView.swift
│   │   │   └── SettingsView.swift
│   │   ├── Info.plist
│   │   └── LangSwitch.entitlements
│   └── LangSwitchTests/                          # Unit test target
│       ├── TapAloneDetectorTests.swift
│       ├── LaunchThrottleTests.swift
│       ├── InputSourceRegistryTests.swift
│       └── LanguagePairStoreTests.swift
├── scripts/
│   └── build.sh                                  # xcodebuild CLI wrapper
└── aidlc-docs/
    └── construction/LangSwitch/code/
        ├── business-logic-summary.md
        ├── frontend-summary.md
        ├── architecture-overview.md
        └── deployment-summary.md
```

---

## Шаги

### Project Structure Setup

- [x] Step 1: Создать Xcode-проект `LangSwitch.xcodeproj` с target `LangSwitch` (macOS app, SwiftUI lifecycle), deployment target macOS 14.0, Swift 5.9+, Automatic Signing (личный Apple ID/Team), без App Sandbox capability — файлы: `LangSwitch/LangSwitch.xcodeproj/project.pbxproj`. *Реализует: Tech Stack Decisions (packaging, macOS 14+, Automatic Signing), NFR5.*
- [x] Step 2: Создать `Info.plist` с `LSUIElement = true` (приложение без Dock-иконки/главного окна, только menu bar) — файл: `LangSwitch/LangSwitch/Info.plist`. *Реализует: FR3.1.*
- [x] Step 3: Создать `LangSwitch.entitlements` — минимальный набор (без App Sandbox; Input Monitoring — TCC-разрешение, не entitlement, поэтому файл фиксирует только базовые настройки Automatic Signing) — файл: `LangSwitch/LangSwitch/LangSwitch.entitlements`. *Реализует: Tech Stack Decisions → Code Signing, NFR4.*
- [x] Step 4: Создать точку входа `LangSwitchApp.swift` (`@main`, `MenuBarExtra` scene, создание `AppCoordinator` и вызов `start()` в `.onAppear`/инициализаторе сцены) — файл: `LangSwitch/LangSwitch/App/LangSwitchApp.swift`. *Реализует: FR3.1, Application Design (SwiftUI `MenuBarExtra`).*

### Domain/Model Generation

- [x] Step 5: Сгенерировать доменные модели — `CmdSide`, `TapCandidate`, `LanguagePair` (с дефолтами `com.apple.keylayout.ABC`/`com.apple.keylayout.Russian`), `InputSourceDescriptor`, `EventTapStatus`, `SwitchOutcome`, `TransientNotice` — файл: `LangSwitch/LangSwitch/Models/DomainModels.swift`. *Реализует: `domain-entities.md` целиком, FR1.3–FR1.4, FR2, BR-4, BR-5, BR-12.*

### Business Logic Generation

- [x] Step 6: Реализовать `LanguagePairStore` (протокол `LanguagePairStoring`, персистентность через `UserDefaults`, `@Published`/`PassthroughSubject` для `currentPair`, дефолтная пара при первом запуске) — файл: `LangSwitch/LangSwitch/Services/LanguagePairStore.swift`. *Реализует: FR2.1–FR2.3, BR-5, BR-12.*
- [x] Step 7: Реализовать `InputSourceRegistry` (протокол `InputSourceProviding`, чтение списка через Text Input Source Services API `TISCreateInputSourceList`, построение списка динамически при каждом вызове) — файл: `LangSwitch/LangSwitch/Services/InputSourceRegistry.swift`. *Реализует: FR2.2, BR-11.*
- [x] Step 8: Реализовать `InputSourceSwitcher` (протокол `InputSourceSwitching`, `TISSelectInputSource`, безусловное прямое присваивание, логирование успеха/неудачи через `os_log`) — файл: `LangSwitch/LangSwitch/Services/InputSourceSwitcher.swift`. *Реализует: FR1.3–FR1.5, FR6.1, BR-3, BR-4.*
- [x] Step 9: Реализовать `PermissionMonitor` (протокол `PermissionMonitoring`, `IOHIDCheckAccess`/`CGPreflightListenEventAccess`, периодический опрос 10–15 сек через `Timer`, `@Published permissionStatus`) — файл: `LangSwitch/LangSwitch/Services/PermissionMonitor.swift`. *Реализует: FR5.1–FR5.3, BR-10.*
- [x] Step 10: Реализовать `TapAloneDetector` (протокол `TapAloneDetecting`, state machine `Idle → Candidate → [эмит] → Idle` / `Candidate → Invalidated → Idle` независимо на каждую сторону, без хранения содержимого обычных нажатий) — файл: `LangSwitch/LangSwitch/Services/TapAloneDetector.swift`. *Реализует: FR1.1–FR1.2, NFR4, BR-1, BR-2, `business-logic-model.md` §1.*
- [x] Step 11: Реализовать `LaunchThrottle` (новый компонент из NFR Design: `shouldThrottleAutoRestart()`, `recordCleanShutdown()`, `recordLaunch()`; персистентное состояние в `UserDefaults` — clean-shutdown-flag + timestamp + счётчик крашей подряд; порог 5 крашей за 5 минут между запусками) — файл: `LangSwitch/LangSwitch/Services/LaunchThrottle.swift`. *Реализует: `nfr-design-patterns.md` → Launch Throttle, `logical-components.md` → LaunchThrottle, NFR-Requirements "Доступность автозапуска".*
- [x] Step 12: Реализовать `EventTapManager` (протокол `EventTapManaging`, создание/включение `CGEvent` tap через Quartz Event Services на `flagsChanged`, пересоздание при `kCGEventTapDisabledByTimeout`/`kCGEventTapDisabledByUserInput`, приватный in-memory счётчик restart-попыток, включаемый в текст `os_log`-сообщения, передача событий в `TapAloneDetector.process(_:type:)` на hot path) — файл: `LangSwitch/LangSwitch/Services/EventTapManager.swift`. *Реализует: FR5.2, FR5.4, NFR1, NFR2, BR-6, BR-7, BR-8, BR-9, `business-logic-model.md` §3/§5, NFR-Requirements "in-memory счётчик disable/restart".*
- [x] Step 13: Реализовать `AppCoordinator` (протокол `AppCoordinating`, инициализация всех 8 рабочих компонентов + `LaunchThrottle` как DI-зависимость, подписка `EventTapManager` на `PermissionMonitor.permissionStatus`, подписка себя на `TapAloneDetector.tapAloneEvents` → чтение `LanguagePairStore.currentPair` → вызов `InputSourceSwitcher.switchTo(inputSourceID:)`, публикация `TransientNotice` при `SwitchOutcome.sourceNotFound` через новый `PassthroughSubject`/`AnyPublisher`, регистрация автозапуска через `registerForLaunchAtLogin()` → `SMAppService.mainApp.register()` с учётом `LaunchThrottle.shouldThrottleAutoRestart()`, вызов `LaunchThrottle.recordCleanShutdown()` перед штатным `quit()`) — файл: `LangSwitch/LangSwitch/App/AppCoordinator.swift`. *Реализует: FR1.3–FR1.5, FR4.1–FR4.2, `services.md` целиком, BR-3, BR-4; новая обязанность (transient switch-failure notification publisher) — Functional Design Вопрос 2 = B, дополнение к `component-methods.md`; зависимость от `LaunchThrottle` — `logical-components.md`.*

### Business Logic Unit Testing

- [x] Step 14: Написать unit-тесты state machine тап-алоне — сценарии: чистый тап (эмит события), тап с промежуточным `keyDown` (инвалидация, без эмита), конкурентные тапы обеих сторон (левый инвалидируется нажатием правого Cmd, правый остаётся валиден при своём отпускании без помех) — файл: `LangSwitch/LangSwitchTests/TapAloneDetectorTests.swift`. *Реализует: проверку BR-1, BR-2.*
- [x] Step 15: Написать unit-тесты алгоритма `LaunchThrottle` — сценарии: 5 крашей подряд в пределах 5 минут → throttle активен; краш вне окна 5 минут → счётчик сбрасывается; штатный `recordCleanShutdown()` перед следующим `recordLaunch()` → счётчик сбрасывается в 0 — файл: `LangSwitch/LangSwitchTests/LaunchThrottleTests.swift`. *Реализует: проверку `nfr-design-patterns.md` → Launch Throttle (clean-shutdown-flag, 5/5мин).*
- [x] Step 16: Написать unit-тесты трансформации/валидации `InputSourceRegistry` — выделить чистую функцию маппинга "сырые данные TIS → `[InputSourceDescriptor]`" за инжектируемым seam'ом (без реального системного вызова в тесте) и покрыть её фикстурами — файл: `LangSwitch/LangSwitchTests/InputSourceRegistryTests.swift`. *Реализует: проверку BR-11, FR2.2.*
- [x] Step 17: Написать unit-тесты `LanguagePairStore` — сценарии: сохранение/загрузка пары переживает пересоздание store (round-trip через `UserDefaults`), дефолтная пара при отсутствии сохранённого значения, допустимость одинакового источника для обеих сторон — файл: `LangSwitch/LangSwitchTests/LanguagePairStoreTests.swift`. *Реализует: проверку BR-5, BR-12, FR2.1, FR2.3.*

### Business Logic Summary

- [x] Step 18: Сформировать краткую markdown-сводку по бизнес-логике (список компонентов, их протоколы, ключевые бизнес-правила и покрытие тестами) — файл: `aidlc-docs/construction/LangSwitch/code/business-logic-summary.md`. *Документирует: Steps 5–17.*

### Frontend Components Generation

- [x] Step 19: Реализовать `MenuBarView` (SwiftUI-view для `MenuBarExtra`: иконка в menu bar, отображение текущей пары языков/статуса разрешения из подписки на `LanguagePairStore.currentPair`/`PermissionMonitor.permissionStatus`, пункт "Открыть настройки", пункт "Выйти" вызывающий `AppCoordinator`-эквивалент `quit()`, отображение активного `TransientNotice` при наличии) — файл: `LangSwitch/LangSwitch/Views/MenuBarView.swift` (сцена подключается в `LangSwitchApp.swift`, Step 4). *Реализует: FR3.1–FR3.2, FR5.5, отображение `TransientNotice` (Functional Design Вопрос 2 = B).*
- [x] Step 20: Реализовать `SettingsView` (SwiftUI-view окна настроек: выбор источника для левого/правого Cmd из списка `InputSourceRegistry.availableInputSources()`, вызов `applySelection(left:right:)` → запись в `LanguagePairStore`, отображение статуса разрешения Input Monitoring из `PermissionMonitor`) — файл: `LangSwitch/LangSwitch/Views/SettingsView.swift`. *Реализует: FR3.3, FR5.5, BR-5, BR-11.*

### Frontend Components Unit Testing

- [x] Step 21: Формально unit-тесты для SwiftUI-views не генерируются — зафиксировать это решение как явный шаг (NFR-Requirements Вопрос 5 = C: формальное покрытие не требуется; `MenuBarView`/`SettingsView` не содержат самостоятельной бизнес-логики сверх вызовов уже протестированных сервисов) — решение фиксируется в `frontend-summary.md` (Step 22), ручная проверка UI — в Build and Test. *Реализует: NFR-Requirements "Поддерживаемость", Вопрос 5 = C.*

### Frontend Summary

- [x] Step 22: Сформировать краткую markdown-сводку по UI-компонентам (структура `MenuBarView`/`SettingsView`, их зависимости, обоснование отсутствия автотестов) — файл: `aidlc-docs/construction/LangSwitch/code/frontend-summary.md`. *Документирует: Steps 19–21.*

### Documentation Generation

- [x] Step 23: Сформировать общий architecture overview — карта компонентов, граф зависимостей (по аналогии с `component-dependency.md`), трассируемость FR1–FR6/NFR1–NFR5 → файлы кода — файл: `aidlc-docs/construction/LangSwitch/code/architecture-overview.md`. *Документирует: весь юнит `LangSwitch`, обновляет трассируемость из `application-design.md`.*

### Deployment Artifacts

- [x] Step 24: Создать вспомогательный build-скрипт, оборачивающий `xcodebuild` CLI (build/test без открытия Xcode GUI) — файл: `/Users/ponyol/my-projects/LangSwitch/scripts/build.sh`. *Реализует: Technical/Build Decisions ("сборка через `xcodebuild` CLI, без необходимости открывать Xcode GUI"), NFR5.*
- [x] Step 25: Зафиксировать в сводке, что единственный артефакт развёртывания — `.app`-бандл (+ `.entitlements`, Automatic Signing); формальная инфраструктура развёртывания (notarization, App Store, CI/CD) не требуется — файл: `aidlc-docs/construction/LangSwitch/code/deployment-summary.md`. *Реализует: NFR5, Tech Stack Decisions → Code Signing.*
