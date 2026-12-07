# Business Logic Summary — LangSwitch

Краткая сводка сгенерированных сервисных компонентов и покрытия тестами (Steps 5–17 плана кодогенерации).

## Доменные модели

`LangSwitch/LangSwitch/Models/DomainModels.swift` — `CmdSide`, `TapCandidate`, `LanguagePair` (дефолт ABC/Russian), `InputSourceDescriptor`, `EventTapStatus`, `SwitchOutcome`, `TransientNotice`. `LanguagePair` — `Codable`/`Equatable` для round-trip через `UserDefaults`.

## Компоненты и протоколы

| Компонент | Протокол | Файл | Тесты |
|---|---|---|---|
| `LanguagePairStore` | `LanguagePairStoring` | `Services/LanguagePairStore.swift` | `LanguagePairStoreTests.swift` |
| `InputSourceRegistry` | `InputSourceProviding` | `Services/InputSourceRegistry.swift` | `InputSourceRegistryTests.swift` |
| `InputSourceSwitcher` | `InputSourceSwitching` | `Services/InputSourceSwitcher.swift` | — (обёртка над системным API) |
| `PermissionMonitor` | `PermissionMonitoring` | `Services/PermissionMonitor.swift` | — (обёртка над системным API) |
| `TapAloneDetector` | `TapAloneDetecting` | `Services/TapAloneDetector.swift` | `TapAloneDetectorTests.swift` |
| `LaunchThrottle` (новый, NFR Design) | `LaunchThrottling` | `Services/LaunchThrottle.swift` | `LaunchThrottleTests.swift` |
| `EventTapManager` | `EventTapManaging` | `Services/EventTapManager.swift` | — (обёртка над системным API, CGEventTap) |
| `AppCoordinator` | `AppCoordinating` | `App/AppCoordinator.swift` | — (оркестратор, покрыт транзитивно) |

## Ключевые бизнес-правила, реализованные в коде

- **BR-1, BR-2** (state machine тап-алоне, инвалидация при keyDown/конкурентных тапах) — `TapAloneDetector`, покрыто 6 тестами (чистый тап на каждой стороне, инвалидация, конкурентные тапы, независимость сторон, no-op на обычном keyDown).
- **BR-3, BR-4** (безусловное прямое переключение, false при "не найдено"/ошибке) — `InputSourceSwitcher`.
- **BR-5, BR-12** (персистентность пары, разрешение одного источника на обе стороны) — `LanguagePairStore`, покрыто 4 тестами.
- **BR-6…BR-9** (пересоздание event tap без backoff, приватный счётчик восстановлений) — `EventTapManager`.
- **BR-10** (автовосстановление разрешения без релонча) — `PermissionMonitor`, опрос 12с.
- **BR-11** (список источников строится динамически, без кэша, только selectable) — `InputSourceRegistry`, покрыто 5 тестами.
- **NFR Design "Launch Throttle"** (clean-shutdown-flag, 5 крашей/5 мин) — `LaunchThrottle`, покрыто 4 тестами.
- **Functional Design Вопрос 2 = B** (транзиентное уведомление о неудачном переключении) — `AppCoordinator.transientNotices`.

Всего: **19 unit-тестов**, все проходят (`xcodebuild test` — TEST SUCCEEDED).
