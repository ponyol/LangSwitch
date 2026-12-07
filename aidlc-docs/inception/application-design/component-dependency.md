# Component Dependency — LangSwitch

Стиль коммуникации: **Combine** (`@Published`/`PassthroughSubject`, публикация через `AnyPublisher`) — Вопрос 5 = B. Компоненты не хранят прямых сильных ссылок друг на друга сверх необходимого — подписка на публикуемые потоки минимизирует связанность.

## Матрица зависимостей

| Компонент | Зависит от | Тип связи |
|---|---|---|
| AppCoordinator | TapAloneDetector, EventTapManager, InputSourceSwitcher, LanguagePairStore, PermissionMonitor, MenuBarController | Владение + подписка (Combine) |
| EventTapManager | PermissionMonitor (подписка на статус) | Подписка (Combine) |
| EventTapManager | TapAloneDetector (передаёт события) | Прямой вызов (`process(_:type:)`) |
| TapAloneDetector | — (не зависит от других компонентов) | — |
| InputSourceSwitcher | — (не зависит от других компонентов) | — |
| InputSourceRegistry | — (не зависит от других компонентов, читает системный API) | — |
| LanguagePairStore | — (не зависит от других компонентов, персистентность локальная) | — |
| PermissionMonitor | — (не зависит от других компонентов, читает системный API) | — |
| MenuBarController | LanguagePairStore, PermissionMonitor (подписка для отображения статуса) | Подписка (Combine) |
| SettingsWindowController | InputSourceRegistry, LanguagePairStore, PermissionMonitor | Чтение + запись (LanguagePairStore) |

## Граф зависимостей

```
                    ┌─────────────────┐
                    │  AppCoordinator  │
                    └────────┬─────────┘
          владеет и связывает│ все компоненты ниже
     ┌───────────┬───────────┼───────────┬──────────────┐
     ▼           ▼           ▼           ▼              ▼
PermissionMonitor  EventTapManager  LanguagePairStore  InputSourceSwitcher  MenuBarController
     │                  │  ▲                                                     │
     │ (статус)          │  │ (raw events)                                       │
     └──────────────────▶│  │                                                    │
                         ▼  │                                              ┌─────┴─────┐
                  TapAloneDetector                                         │  подписка  │
                         │                                                 ▼            ▼
                         │ (tapAloneEvents)                     LanguagePairStore  PermissionMonitor
                         └──────────────▶ AppCoordinator

SettingsWindowController ──▶ читает: InputSourceRegistry, LanguagePairStore, PermissionMonitor
SettingsWindowController ──▶ пишет: LanguagePairStore
```

## Паттерны коммуникации

1. **Публикация статуса (Combine, реактивно)**:
   - `PermissionMonitor.permissionStatus` → подписчики: `EventTapManager`, `MenuBarController`, `SettingsWindowController`.
   - `LanguagePairStore.currentPair` → подписчики: `MenuBarController`, `SettingsWindowController`, `AppCoordinator` (читает при событии тап-алоне).
   - `EventTapManager.status` → подписчик: `MenuBarController` (для отображения диагностики, опционально).
   - `TapAloneDetector.tapAloneEvents` → подписчик: `AppCoordinator`.

2. **Прямой вызов (императивный, для команд)**:
   - `EventTapManager` → `TapAloneDetector.process(_:type:)` — передача каждого события синхронно на hot path (NFR1 — должно быть быстро, без побочных эффектов уровня Combine здесь).
   - `AppCoordinator` → `InputSourceSwitcher.switchTo(inputSourceID:)` — команда переключения.
   - `SettingsWindowController` → `LanguagePairStore.save(_:)` — команда сохранения.
   - `MenuBarController` → `SettingsWindowController` (открытие окна), `AppCoordinator`/lifecycle (выход).

3. **Отсутствие циклических зависимостей**: `TapAloneDetector`, `InputSourceSwitcher`, `InputSourceRegistry`, `LanguagePairStore`, `PermissionMonitor` — независимые "листовые" компоненты без зависимостей друг от друга; вся оркестрация сосредоточена в `AppCoordinator`, что предотвращает циклы.
