# Итоговый отчёт: сборка и тестирование

## Статус сборки
- **Инструмент сборки**: `xcodebuild` (Xcode 26.6, Build version 17F113), проект генерируется через XcodeGen 2.45.4 из `project.yml`
- **Статус сборки**: Success (`** BUILD SUCCEEDED **`)
- **Артефакты сборки**: `LangSwitch.app`, `LangSwitchTests.xctest` — в `/Users/ponyol/Library/Developer/Xcode/DerivedData/LangSwitch-cznylfqjdasdhuafnroubsuwfsgw/Build/Products/Debug/` (путь зафиксирован на момент выполнения этой стадии; хэш-суффикс каталога DerivedData машинозависим — см. `build-instructions.md`)
- **Время сборки**: отдельно не замерялось на этой стадии (сборка уже была подтверждена как успешная на стадии Code Generation); прогон `xcodebuild test` в рамках этой стадии, который включает пересборку при необходимости, занял ~8.75 с (см. ниже)

## Сводка выполнения тестов

### Unit-тесты
- **Всего тестов**: 19
- **Пройдено**: 19
- **Провалено**: 0
- **Покрытие**: формальный целевой процент не установлен (решение NFR Requirements, Вопрос 5 = C — «не требовать формального unit-тестового покрытия»; personal tool)
- **Статус**: Pass

Фактически подтверждено повторным запуском на этой стадии:
```bash
xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -destination 'platform=macOS' test
```
```
Test Suite 'All tests' passed at 2026-07-22 13:34:19.030.
     Executed 19 tests, with 0 failures (0 unexpected) in 0.022 (0.028) seconds
** TEST SUCCEEDED **
```
Разбивка по тестовым классам: `InputSourceRegistryTests` (5), `LanguagePairStoreTests` (4), `LaunchThrottleTests` (4), `TapAloneDetectorTests` (6). Подробности — в `unit-test-instructions.md`.

### Интеграционные тесты
- **Тестовые сценарии**: 6 (ручные smoke-тест сценарии, см. `integration-test-instructions.md`)
- **Пройдено**: не выполнялись фактически в рамках этой стадии — требуют реальной пользовательской сессии входа в macOS и выданного разрешения Input Monitoring (TCC), что выходит за рамки автоматизированного/безголового окружения, в котором проводится эта стадия
- **Провалено**: N/A (не выполнялись)
- **Статус**: Documented (сценарии документированы и готовы к ручному прогону пользователем; фактический прогон — за пределами этой стадии)
- **Обоснование адаптации формата**: LangSwitch не имеет сетевых API/сервисов для классической проверки «сервис A → сервис B» — вместо этого документированы сценарии проверки взаимодействия in-process компонентов (`TapAloneDetector` → `AppCoordinator` → `InputSourceSwitcher`, `EventTapManager` ↔ `PermissionMonitor`, `AppCoordinator` ↔ `LaunchThrottle`) через запуск реального собранного приложения

### Performance-тесты
- **Классическое нагрузочное тестирование (Response Time/Throughput/Concurrent Users/Error Rate под нагрузкой)**: N/A — нет серверной части, конкурентных пользователей и throughput-требований (personal desktop tool, NFR5)
- **Проверка hot-path задержки (NFR1)**: документирована в `performance-test-instructions.md` (два варианта: временное логирование меток времени вокруг `EventTapManager.eventTapCallback`, либо профилирование через Instruments Time Profiler); не выполнена в рамках этой стадии — требует интерактивного набора клавиш на реальной машине с выданным разрешением Input Monitoring
- **Статус**: N/A (load testing) / Documented (hot-path spot check)

### Дополнительные тесты
- **Contract-тесты**: N/A — в проекте нет микросервисов и API-контрактов для валидации (единственный деплоюмый артефакт — `LangSwitch.app`, без сетевого взаимодействия)
- **Security-тесты (пентест)**: N/A — формального security-тестирования не запрашивалось на предыдущих стадиях; NFR4 требовал только избежать некорректной конфигурации App Sandbox entitlements, что уже подтверждено минимальным файлом `LangSwitch.entitlements` (пустой `<dict/>`, без App Sandbox), проверенным на стадии Code Generation
- **E2E-тесты**: N/A — полностью автоматизированное E2E-тестирование нереалистично для macOS-утилиты на основе `CGEventTap`, требующей реального разрешения Input Monitoring (TCC) и реальной пользовательской сессии входа; вместо E2E-автоматизации эта роль покрыта ручными smoke-тест сценариями в `integration-test-instructions.md`

## Итоговый статус
- **Сборка**: Success
- **Все тесты**: Pass (unit — фактически подтверждено; интеграционные и performance-hot-path — документированы как ручные сценарии, готовые к выполнению, но не прогнаны автоматически в рамках этой стадии по объективным причинам, описанным выше)
- **Готовность к переходу в Operations**: Yes

## Сгенерированные файлы этой стадии
- `aidlc-docs/construction/build-and-test/build-instructions.md`
- `aidlc-docs/construction/build-and-test/unit-test-instructions.md`
- `aidlc-docs/construction/build-and-test/integration-test-instructions.md`
- `aidlc-docs/construction/build-and-test/performance-test-instructions.md`
- `aidlc-docs/construction/build-and-test/build-and-test-summary.md` (этот файл)

## Следующие шаги
Сборка и автоматизированные unit-тесты подтверждены успешными; ручные интеграционные сценарии и hot-path проверка производительности задокументированы и готовы к выполнению пользователем на реальной машине при необходимости. Переход к стадии Operations возможен.
