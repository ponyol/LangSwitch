# Logical Components (NFR) — LangSwitch

Новые/уточнённые логические компоненты, добавленные на стадии NFR Design сверх состава из Application Design (`components.md`, `component-methods.md`). Не заменяют существующий состав — дополняют его для нужд NFR.

---

## LaunchThrottle (новый компонент)

- **Назначение**: guard от busy-loop автоперезапуска при повторяющихся крашах, реализует Resilience Pattern "Launch Throttle" (см. `nfr-design-patterns.md`).
- **Зависимости**: `UserDefaults` (или аналогичное персистентное key-value хранилище) — для флага clean-shutdown, timestamp последнего запуска/краша, счётчика крашей подряд.
- **Потребители**: `AppCoordinator` — вызывает `recordLaunch()`/`shouldThrottleAutoRestart()` при старте и `recordCleanShutdown()` перед штатным `quit()`.
- **Состояние**: персистентное (переживает перезапуск процесса, в отличие от in-memory счётчика восстановлений tap'а ниже) — иначе throttle не работал бы через несколько запусков подряд.
- **Видимость**: внутренний компонент уровня приложения, не имеет UI-представления (Вопрос 4 не предполагает отображение статуса throttle пользователю — только `os_log`).

## EventTapManager — уточнение счётчика восстановлений (без нового компонента)

- **Источник**: `nfr-requirements.md` (Вопрос 2 = B), `tech-stack-decisions.md`.
- **Решение по видимости** (Вопрос 8 = A): счётчик disable/restart-событий остаётся **чисто внутренним (private)** свойством существующего компонента `EventTapManager` — никакого нового публичного API, никакого нового логического компонента не вводится. Используется только для формирования текста `os_log`-сообщения при восстановлении.
- **Отличие от `LaunchThrottle`**: этот счётчик in-memory и сбрасывается при перезапуске процесса (диагностика в рамках одной "жизни" процесса), в отличие от персистентного состояния `LaunchThrottle`, которое должно переживать перезапуск, чтобы отследить N крашей подряд между запусками.

## Без изменений

- Остальные 9 компонентов из Application Design (`TapAloneDetector`, `EventTapManager` как целое, `InputSourceSwitcher`, `InputSourceRegistry`, `LanguagePairStore`, `PermissionMonitor`, `MenuBarController`, `SettingsWindowController`, `AppCoordinator`) не меняют свой состав методов сверх уже определённого в `component-methods.md`, за исключением:
  - `AppCoordinator` получает новую зависимость `LaunchThrottle` (внедряется через конструктор/DI, аналогично другим зависимостям) — конкретная сигнатура метода уточняется в Code Generation.
- Инфраструктурные элементы (очереди, кэши, circuit breakers) не требуются — подтверждено отсутствием таких категорий в NFR Requirements для personal tool.
