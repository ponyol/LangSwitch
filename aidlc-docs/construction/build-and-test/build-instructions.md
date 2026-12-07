# Инструкции по сборке

## Предварительные требования
- **Инструмент сборки**: Xcode 26.6 (Build version 17F113), CLI `xcodebuild`
- **Генератор проекта**: XcodeGen 2.45.4 (`xcodegen generate` из `project.yml` в корне репозитория — генерирует `LangSwitch.xcodeproj`)
- **Компилятор**: Swift 6.3.3 (Apple Swift, вместе с Xcode 26.6, target `arm64-apple-macosx26.0`)
- **Зависимости**: отсутствуют — проект не использует Swift Package Manager и не подключает сторонние библиотеки (весь код — SwiftUI/Combine/Foundation/Quartz из системных фреймворков macOS)
- **Переменные окружения**: не требуются
- **Системные требования**:
  - macOS для сборки: любая версия, поддерживающая Xcode 26.6 (де-факто актуальная версия macOS на машине разработчика)
  - Deployment target приложения: macOS 14.0 (Sonoma)+ (`MACOSX_DEPLOYMENT_TARGET: "14.0"` в `project.yml`)
  - Диск/память: типовые требования для сборки небольшого SwiftUI-приложения (десятки МБ на DerivedData), отдельных требований не зафиксировано

## Шаги сборки

### 1. Установка зависимостей
Внешних зависимостей нет, шаг `install dependencies` в классическом смысле (npm/pip/maven) не применим.

Единственное, что нужно установить на машине разработчика (однократно) — сам XcodeGen, если он ещё не установлен:
```bash
brew install xcodegen
```

### 2. Генерация Xcode-проекта
`LangSwitch.xcodeproj` — генерируемый артефакт, не редактируется вручную. После любого изменения `project.yml` (добавление файлов через `syncedFolder` перегенерации обычно не требует, но настройки таргетов/схем — требуют) выполнить:
```bash
cd /Users/ponyol/my-projects/LangSwitch
xcodegen generate
```

### 3. Сборка (Debug)
Через wrapper-скрипт:
```bash
cd /Users/ponyol/my-projects/LangSwitch
./scripts/build.sh build
```
Что эквивалентно:
```bash
xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -configuration Debug build CODE_SIGNING_ALLOWED=NO
```
`CODE_SIGNING_ALLOWED=NO` используется в Debug-сборке скрипта, чтобы сборка проходила на любой машине без привязки к Apple ID/Team — уместно для personal-tool сценария (см. NFR5).

### 3'. Сборка релизной конфигурации
```bash
./scripts/build.sh release
```
Эквивалентно:
```bash
xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -configuration Release build
```
Release-сборка использует `CODE_SIGN_STYLE: Automatic` (см. `project.yml`), без явного `DEVELOPMENT_TEAM` — для локального personal-use подписание не является блокером сборки на машине с настроенным Xcode-аккаунтом; нотаризация и App Store distribution вне скоупа (NFR5).

### 4. Проверка успешности сборки
- **Ожидаемый вывод**: строка `** BUILD SUCCEEDED **` в конце вывода `xcodebuild`
- **Артефакты сборки**: `LangSwitch.app` (bundle) и `LangSwitchTests.xctest` (тестовый бандл)
- **Расположение (Debug)**: подтверждено фактическим запуском `xcodebuild -showBuildSettings` в этом окружении:
  ```
  /Users/ponyol/Library/Developer/Xcode/DerivedData/LangSwitch-cznylfqjdasdhuafnroubsuwfsgw/Build/Products/Debug/LangSwitch.app
  ```
  Хэш-суффикс каталога DerivedData (`cznylfqjdasdhuafnroubsuwfsgw`) генерируется Xcode на основе пути к проекту и может отличаться на другой машине/после переноса каталога — при необходимости получить точный путь заново командой:
  ```bash
  xcodebuild -project LangSwitch.xcodeproj -scheme LangSwitch -showBuildSettings | grep BUILT_PRODUCTS_DIR
  ```
- **Известные предупреждения**: в момент верификации (Code Generation) сборка проходила без warning'ов, специфичных допустимых предупреждений не зафиксировано.

## Диагностика проблем

### Сборка падает с ошибками зависимостей
- **Причина**: проект не имеет внешних зависимостей (SPM/CocoaPods), поэтому этот класс ошибок практически не применим. Единственный смежный случай — устаревший/отсутствующий XcodeGen, из-за чего `LangSwitch.xcodeproj` не соответствует `project.yml`.
- **Решение**: переустановить/обновить XcodeGen (`brew upgrade xcodegen`) и перегенерировать проект (`xcodegen generate`).

### Сборка падает с ошибками компиляции
- **Причина**: несовместимая версия Swift/Xcode с кодом (например, использование API, недоступного на `deploymentTarget: 14.0`), либо рассинхронизация `LangSwitch.xcodeproj` с фактическими файлами в `LangSwitch/LangSwitch/` (файлы добавлены/удалены на диске, но `xcodegen generate` не запускался — таргет использует `syncedFolder`, поэтому обычно синхронизация автоматическая, но безопаснее перегенерировать явно при сомнениях).
- **Решение**: запустить `xcodegen generate`, затем пересобрать; изучить конкретное сообщение компилятора в выводе `xcodebuild` (путь к файлу и строка указываются явно).

### Отсутствие разрешения Input Monitoring — это НЕ проблема сборки
- **Важно**: ошибки/предупреждения о недостающем разрешении Input Monitoring (`IOHIDCheckAccess`, `CGEvent.tapCreate` возвращает `nil`) проявляются только во время выполнения (runtime) при попытке приложения перехватывать события клавиатуры — они не влияют на `xcodebuild build` и не являются признаком неуспешной сборки. Диагностика и сценарии для этого случая — в `integration-test-instructions.md` (Сценарий 1).
