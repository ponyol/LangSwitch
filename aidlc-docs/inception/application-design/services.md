# Services — LangSwitch

Единственный сервисный слой — **AppCoordinator**. Приложение простое (один deployable-юнит, 8 рабочих компонентов), поэтому многоуровневая сервисная архитектура не требуется — весь оркестрирующий сервис умещается в одном компоненте.

---

## AppCoordinator

**Роль**: Оркестрация запуска приложения и связывание событий тап-алоне с переключением раскладки.

**Ответственности**:
1. **Инициализация при запуске** (`AppCoordinator.start()`):
   - Создать экземпляры всех 8 компонентов.
   - Подписать `EventTapManager` на `PermissionMonitor.permissionStatus` (запускать/останавливать tap при смене разрешения).
   - Подписать себя (`AppCoordinator`) на `TapAloneDetector.tapAloneEvents`.
   - Вызвать `PermissionMonitor.checkNow()` и `PermissionMonitor.startPolling()`.
   - Вызвать `registerForLaunchAtLogin()`.
   - Инициализировать `MenuBarController` (SwiftUI `MenuBarExtra` сцену).

2. **Оркестрация тап-алоне → переключение раскладки**:
   - При получении `CmdSide.left` от `TapAloneDetector` — прочитать `LanguagePairStore.currentPair.leftCmdInputSourceID` и вызвать `InputSourceSwitcher.switchTo(inputSourceID:)`.
   - При получении `CmdSide.right` — аналогично с `rightCmdInputSourceID`.
   - Это единственное место в приложении, где встречаются "какая сторона Cmd" и "какой язык этой стороне назначен" (FR1.3–FR1.5).

3. **Автозапуск** (`registerForLaunchAtLogin()`):
   - При первом запуске регистрирует приложение через `SMAppService.mainApp.register()` (Вопрос 4 = A — полностью автоматическая установка, без ручных действий пользователя).
   - Идемпотентно — повторные вызовы при последующих запусках не создают дублей.

4. **Завершение приложения**:
   - По вызову `MenuBarController.quit()` — корректно останавливает `EventTapManager` (`stop()`) и `PermissionMonitor` (`stopPolling()`) перед выходом.

**Оркестрационный поток (данные)**:

```
PermissionMonitor ──(permissionStatus)──▶ EventTapManager (start/stop tap)
EventTapManager ───(raw CGEvents)───────▶ TapAloneDetector
TapAloneDetector ──(tapAloneEvents)─────▶ AppCoordinator
AppCoordinator ────(read)────────────────▶ LanguagePairStore (текущая пара)
AppCoordinator ────(switchTo:)───────────▶ InputSourceSwitcher
```

**Почему не нужно больше сервисов**: приложение — один процесс с одним потоком управления жизненным циклом; вводить дополнительные сервисные слои (например, отдельный "оркестратор разрешений" или "оркестратор UI") добавило бы косвенность без пользы при таком объёме логики.
