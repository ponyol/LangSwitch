# Frontend Summary — LangSwitch

Краткая сводка UI-компонентов (Steps 19–21 плана кодогенерации).

## MenuBarView

`LangSwitch/LangSwitch/Views/MenuBarView.swift` — содержимое `MenuBarExtra`. Принимает `coordinator: AppCoordinating`. Через приватный `@StateObject`-view-model подписывается на:
- `coordinator.currentLanguagePair` — отображение текущей пары (например, "ABC ⇄ Russian");
- `coordinator.permissionStatus` — предупреждение, если разрешение Input Monitoring не выдано (FR5.5);
- `coordinator.transientNotices` — краткое предупреждение при неудачном переключении (Functional Design Вопрос 2 = B), автоматически скрывается через несколько секунд.

Пункты меню: "Настройки…" → `coordinator.openSettings()`, "Выйти" → `coordinator.quit()`.

## SettingsView

`LangSwitch/LangSwitch/Views/SettingsView.swift` — окно настроек, создаётся `AppCoordinator.openSettings()` (переиспользует уже открытое окно вместо дублирования). Принимает напрямую `LanguagePairStoring`, `InputSourceProviding`, `PermissionMonitoring` (передаются `AppCoordinator`'ом из уже созданных экземпляров сервисов). Два `Picker` ("Левый Cmd" / "Правый Cmd") из `availableInputSources()`, изменение вызывает `save(_:)` — без валидации, разрешён один источник на обе стороны (BR-5, BR-11). Отображает статус разрешения Input Monitoring.

## Обоснование отсутствия автотестов (Step 21)

Формального требования покрытия нет (NFR-Requirements Вопрос 5 = C). `MenuBarView`/`SettingsView` не содержат самостоятельной бизнес-логики сверх вызовов уже протестированных сервисов (`LanguagePairStore`, `InputSourceRegistry`, `PermissionMonitor` — все покрыты unit-тестами) и оркестратора `AppCoordinator`. Ручная проверка UI выполняется на стадии Build and Test.

## Дополнение к AppCoordinating (сделано при генерации UI)

Чтобы `SettingsView`/`MenuBarView` могли получать нужные данные без прямого доступа к приватным сервисам `AppCoordinator`, в протокол `AppCoordinating` добавлены два read-only publisher'а: `currentLanguagePair: AnyPublisher<LanguagePair, Never>` и `permissionStatus: AnyPublisher<Bool, Never>` (простые pass-through к `languagePairStore.currentPair`/`permissionMonitor.permissionStatus`, без изменения существующей логики).
