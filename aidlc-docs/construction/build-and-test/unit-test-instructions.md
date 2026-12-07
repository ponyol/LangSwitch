# Выполнение unit-тестов

## Запуск unit-тестов

### 1. Выполнить все unit-тесты
Через wrapper-скрипт:
```bash
cd /Users/ponyol/my-projects/LangSwitch
./scripts/build.sh test
```
Что эквивалентно:
```bash
xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -configuration Debug test CODE_SIGNING_ALLOWED=NO -destination 'platform=macOS'
```
Схема `LangSwitch` (см. `project.yml`, секция `schemes`) запускает таргет `LangSwitchTests` в конфигурации Debug; `LangSwitchTests` собирается с `TEST_HOST` = собранный `LangSwitch.app`, т.е. тесты выполняются как unit-тест-бандл, инжектированный в реальный app-хост (стандартная схема XCTest для macOS-приложений), но не требуют реального взаимодействия пользователя — сами тесты используют инжектируемые фейки/протоколы, а не реальный `CGEventTap`/`TIS`/`IOHIDCheckAccess`.

### 2. Просмотр результатов теста
- **Ожидаемый результат**: 19 из 19 тестов проходят, 0 провалов. Подтверждено фактическим запуском в рамках этой стадии (Build and Test):
  ```
  Test Suite 'All tests' passed at 2026-07-22 13:34:19.030.
       Executed 19 tests, with 0 failures (0 unexpected) in 0.022 (0.028) seconds
  ** TEST SUCCEEDED **
  ```
- **Покрытие тестами**: формального требования к проценту покрытия не установлено. На стадии NFR Requirements (Вопрос 5, `nfr-requirements-plan.md`) был выбран вариант **C** — «не требовать формального unit-тестового покрытия; personal tool, ручной smoke-тест через сборку и использование приложения достаточен; Build and Test стадия сама определит минимальный набор проверок». Соответственно, здесь фиксируется фактическое состояние (19 тестов, что покрыто), а не целевой процент.
- **Что покрыто 19 тестами** (по тестовым файлам в `LangSwitch/LangSwitchTests/`):
  - `InputSourceRegistryTests.swift` — 5 тестов: маппинг/фильтрация списка источников ввода (`InputSourceRegistry`, FR2.2/BR-11).
  - `LanguagePairStoreTests.swift` — 4 теста: загрузка пары языков по умолчанию, сохранение/загрузка через `UserDefaults`, публикация изменений через Combine (`LanguagePairStore`, FR2.1–FR2.3).
  - `LaunchThrottleTests.swift` — 4 теста: активация throttle при 5 подряд крашах в течение 5 минут, сброс счётчика при чистом завершении, сброс streak при паузе > 5 минут (`LaunchThrottle`, NFR Design).
  - `TapAloneDetectorTests.swift` — 6 тестов: детекция «чистого» тапа left/right Cmd, прерывание тапа другим keyDown, независимость и конкурентность левой/правой стороны (`TapAloneDetector`, FR1.1–FR1.2).
- **Расположение отчёта о тестах**: `.xcresult`-бандл, путь выводится `xcodebuild` в конце лога, например:
  ```
  /Users/ponyol/Library/Developer/Xcode/DerivedData/LangSwitch-cznylfqjdasdhuafnroubsuwfsgw/Logs/Test/Test-LangSwitch-<timestamp>.xcresult
  ```
  Открывается через `open <путь>.xcresult` (запускает Xcode) либо просматривается прямо в Xcode через Test Navigator (⌘6) после запуска тестов из IDE (Product → Test, ⌘U).

### 3. Исправление падающих тестов
Если тесты падают:
1. Изучить вывод `xcodebuild test` — падение конкретного `Test Case` печатается с сообщением ассерта и файлом/строкой.
2. При необходимости открыть `.xcresult` в Xcode для просмотра деталей/стектрейса конкретного теста.
3. Исправить код в `LangSwitch/LangSwitch/Services/` или `Models/`, отвечающий за нарушенное поведение (см. трассируемость выше — какой файл соответствует какому тестовому классу).
4. Повторно запустить `./scripts/build.sh test` до тех пор, пока все тесты не пройдут.

На момент выполнения этой стадии (Build and Test) исправлений не потребовалось — все 19 тестов прошли с первого запуска.
