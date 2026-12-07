# Deployment Summary — LangSwitch

Personal tool для одной машины/пользователя (NFR5) — формальная инфраструктура развёртывания не требуется.

## Единственный артефакт развёртывания

`.app`-бандл `LangSwitch.app`, собираемый через `xcodebuild` (см. `scripts/build.sh`):
- Подпись: Automatic Signing (личный Apple ID/Team), без App Sandbox.
- Автозапуск: `SMAppService.mainApp.register()`, вызывается `AppCoordinator.registerForLaunchAtLogin()` при старте (если не подавлено `LaunchThrottle` — см. `nfr-design-patterns.md`).
- Разрешения: Input Monitoring запрашивается через TCC во время выполнения (не декларируется в `.entitlements` — это разрешение уровня приложения, не sandbox entitlement).

## Что не требуется

- Notarization / распространение через App Store — не входит в область (личный инструмент, Tech Stack Decisions).
- CI/CD пайплайн — не требуется (NFR5).
- Инфраструктура очередей/кэшей/масштабирования — подтверждено N/A на стадии NFR Design.

## Установка/обновление (вручную, разработчиком)

1. `scripts/build.sh build` — собрать Debug-бандл в DerivedData, либо `scripts/build.sh release` для Release-конфигурации.
2. Запустить `.app` вручную (Xcode Run, либо `open`) — при пересборках Xcode может сбрасывать разрешение Input Monitoring (ожидаемое поведение, зафиксировано в NFR Requirements Вопрос 4 = A); разрешение переустанавливается через Системные настройки при следующем запуске.
