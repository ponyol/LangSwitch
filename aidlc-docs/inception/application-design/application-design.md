# Application Design — LangSwitch (Консолидированный документ)

## Обзор

Одно нативное macOS menu-bar приложение (единый deployable-юнит `LangSwitch`), состоящее из 9 компонентов: 8 рабочих компонентов и 1 сервисный слой оркестрации (`AppCoordinator`). Разбивка подтверждена пользователем без изменений (Application Design Plan, Вопрос 1 = A).

**Ключевые архитектурные решения** (из ответов на вопросы плана):
- **UI фреймворк**: SwiftUI, `MenuBarExtra` для иконки в menu bar (Вопрос 2 = B). Требует macOS 13+.
- **Минимальная версия macOS**: 14 (Sonoma) и новее (Вопрос 3 = A) — открывает доступ к `SMAppService` и актуальному SwiftUI API без ограничений совместимости.
- **Автозапуск**: приложение само регистрируется через `SMAppService.mainApp.register()` при первом запуске, без ручных действий пользователя (Вопрос 4 = A).
- **Коммуникация между компонентами**: Combine (`@Published`/`PassthroughSubject`, `AnyPublisher`) для реактивных обновлений UI и статусов (Вопрос 5 = B).
- **Детализация методов**: только публичный интерфейс на этом этапе; детали алгоритмов — в Functional Design (Вопрос 6 = A).

## Компоненты

Полное описание — `components.md`. Краткая сводка:

| # | Компонент | Назначение |
|---|---|---|
| 1 | TapAloneDetector | Определяет "тап-алоне" левого/правого Cmd |
| 2 | EventTapManager | Владеет CGEvent tap, пересоздаёт при разрыве |
| 3 | InputSourceSwitcher | Переключает активный источник ввода через TIS API |
| 4 | InputSourceRegistry | Читает список установленных источников ввода |
| 5 | LanguagePairStore | Персистентно хранит пару "левый/правый Cmd → язык" |
| 6 | PermissionMonitor | Опрашивает статус разрешения Input Monitoring |
| 7 | MenuBarController | Иконка и меню в menu bar (SwiftUI `MenuBarExtra`) |
| 8 | SettingsWindowController | Окно настроек пары языков и статуса разрешения |
| 9 | AppCoordinator | Сервисный слой — оркестрация запуска и событий |

## Методы компонентов

Полные сигнатуры — `component-methods.md`. Все компоненты выражены как Swift `protocol` с публичными методами/свойствами; события и статусы публикуются через `AnyPublisher`, команды — через прямые вызовы методов.

## Сервисный слой

Полное описание — `services.md`. Единственный сервис — `AppCoordinator`:
- Инициализирует и связывает все 8 рабочих компонентов при запуске.
- Единственное место, где встречаются "какая сторона Cmd сработала" и "какой язык этой стороне назначен" — читает `LanguagePairStore` и вызывает `InputSourceSwitcher`.
- Регистрирует автозапуск через `SMAppService`.
- Корректно останавливает tap и опрос разрешения при выходе.

Дополнительные сервисные слои не вводятся — оркестрационная логика умещается в одном компоненте без потери ясности.

## Зависимости и коммуникация

Полная матрица и граф — `component-dependency.md`. Сводка:
- **Независимые "листовые" компоненты** (без зависимостей друг от друга): `TapAloneDetector`, `InputSourceSwitcher`, `InputSourceRegistry`, `LanguagePairStore`, `PermissionMonitor`.
- **Реактивная публикация статусов** (Combine): `PermissionMonitor` → `EventTapManager`/`MenuBarController`/`SettingsWindowController`; `LanguagePairStore` → `MenuBarController`/`SettingsWindowController`/`AppCoordinator`.
- **Прямые вызовы для команд**: `EventTapManager` → `TapAloneDetector.process()` (hot path, NFR1); `AppCoordinator` → `InputSourceSwitcher.switchTo()`; `SettingsWindowController` → `LanguagePairStore.save()`.
- Циклических зависимостей нет — вся оркестрация централизована в `AppCoordinator`.

## Трассируемость к требованиям

| Требование | Покрывается компонентом(ами) |
|---|---|
| FR1 (тап-алоне → переключение) | TapAloneDetector, EventTapManager, InputSourceSwitcher, AppCoordinator |
| FR2 (настраиваемая пара языков) | InputSourceRegistry, LanguagePairStore |
| FR3 (menu bar UI) | MenuBarController, SettingsWindowController |
| FR4 (автозапуск и устойчивость) | AppCoordinator (SMAppService) |
| FR5 (обработка разрешения) | PermissionMonitor, EventTapManager |
| FR6 (логирование) | InputSourceSwitcher и др. (через os_log, детали в Functional/NFR Design) |
| NFR1 (производительность) | EventTapManager, TapAloneDetector (hot path без сети/диска) |
| NFR2 (надёжность tap) | EventTapManager |
| NFR3 (совместимость, без сторонних runtime-зависимостей) | Вся архитектура — только системные API |
| NFR4 (безопасность/приватность) | TapAloneDetector (не логирует содержимое нажатий) |
| NFR5 (область развёртывания) | Н/П на уровне компонентов — влияет на Build and Test |

## Что дальше

- **Units Generation**: пропускается (уже решено в Workflow Planning — единственный deployable-юнит).
- **CONSTRUCTION phase** для юнита `LangSwitch`: Functional Design (детализация алгоритма тап-алоне и state machine восстановления tap'а) → NFR Requirements → NFR Design → Code Generation → Build and Test.
