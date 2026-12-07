# Execution Plan — LangSwitch

## Detailed Analysis Summary

### Transformation Scope
- **Project Type**: Greenfield — новый нативный macOS menu-bar app
- **Primary Changes**: Создание нового приложения "LangSwitch": CGEvent tap для перехвата тап-алоне левого/правого Cmd, переключение источника ввода, menu bar UI, окно настроек, LaunchAgent автозапуск, мониторинг разрешения Input Monitoring.
- **Related Components**: Нет (не brownfield, ничего не переиспользуется из существующего кода)

### Change Impact Assessment
- **User-facing changes**: Да — новое приложение с menu bar иконкой и окном настроек (единственный пользователь — Олег)
- **Structural changes**: Н/П (новый проект, структуры пока нет)
- **Data model changes**: Минимально — только персистентная настройка "пара языков" (простое хранение, не полноценная модель данных)
- **API changes**: Н/П (нет внешнего API)
- **NFR impact**: Да — производительность event tap (must be fast/non-blocking), надёжность (пересоздание tap при разрыве), безопасность (минимальные разрешения), уже задокументировано в requirements.md (NFR1–NFR5)

### Risk Assessment
- **Risk Level**: Low — изолированный персональный инструмент, легко откатить (не запускать / вернуться к Karabiner), нет внешних систем
- **Rollback Complexity**: Easy — удалить LaunchAgent plist и .app
- **Testing Complexity**: Moderate — низкоуровневый event tap и разрешения ОС плохо покрываются автотестами, потребуется в основном ручная проверка на реальной машине

## Workflow Visualization

```mermaid
flowchart TD
    Start(["User Request"])

    subgraph INCEPTION["🔵 INCEPTION PHASE"]
        WD["Workspace Detection<br/><b>COMPLETED</b>"]
        RA["Requirements Analysis<br/><b>COMPLETED</b>"]
        US["User Stories<br/><b>SKIP</b>"]
        WP["Workflow Planning<br/><b>IN PROGRESS</b>"]
        AD["Application Design<br/><b>EXECUTE</b>"]
        UG["Units Generation<br/><b>SKIP</b>"]
    end

    subgraph CONSTRUCTION["🟢 CONSTRUCTION PHASE"]
        FD["Functional Design<br/><b>EXECUTE</b>"]
        NFRA["NFR Requirements<br/><b>EXECUTE</b>"]
        NFRD["NFR Design<br/><b>EXECUTE</b>"]
        ID["Infrastructure Design<br/><b>SKIP</b>"]
        CG["Code Generation<br/><b>EXECUTE</b>"]
        BT["Build and Test<br/><b>EXECUTE</b>"]
    end

    subgraph OPERATIONS["🟡 OPERATIONS PHASE"]
        OPS["Operations<br/><b>PLACEHOLDER</b>"]
    end

    Start --> WD
    WD --> RA
    RA --> WP
    WP --> AD
    AD --> UG
    UG --> FD
    FD --> NFRA
    NFRA --> NFRD
    NFRD --> ID
    ID --> CG
    CG --> BT
    BT -.-> OPS
    BT --> End(["Complete"])

    style WD fill:#4CAF50,stroke:#1B5E20,stroke-width:3px,color:#fff
    style RA fill:#4CAF50,stroke:#1B5E20,stroke-width:3px,color:#fff
    style WP fill:#4CAF50,stroke:#1B5E20,stroke-width:3px,color:#fff
    style AD fill:#FFA726,stroke:#E65100,stroke-width:3px,stroke-dasharray: 5 5,color:#000
    style FD fill:#FFA726,stroke:#E65100,stroke-width:3px,stroke-dasharray: 5 5,color:#000
    style NFRA fill:#FFA726,stroke:#E65100,stroke-width:3px,stroke-dasharray: 5 5,color:#000
    style NFRD fill:#FFA726,stroke:#E65100,stroke-width:3px,stroke-dasharray: 5 5,color:#000
    style CG fill:#4CAF50,stroke:#1B5E20,stroke-width:3px,color:#fff
    style BT fill:#4CAF50,stroke:#1B5E20,stroke-width:3px,color:#fff
    style US fill:#BDBDBD,stroke:#424242,stroke-width:2px,stroke-dasharray: 5 5,color:#000
    style UG fill:#BDBDBD,stroke:#424242,stroke-width:2px,stroke-dasharray: 5 5,color:#000
    style ID fill:#BDBDBD,stroke:#424242,stroke-width:2px,stroke-dasharray: 5 5,color:#000
    style OPS fill:#BDBDBD,stroke:#424242,stroke-width:2px,stroke-dasharray: 5 5,color:#000
    style INCEPTION fill:#BBDEFB,stroke:#1565C0,stroke-width:3px,color:#000
    style CONSTRUCTION fill:#C8E6C9,stroke:#2E7D32,stroke-width:3px,color:#000
    style OPERATIONS fill:#FFF59D,stroke:#F57F17,stroke-width:3px,color:#000
    style Start fill:#CE93D8,stroke:#6A1B9A,stroke-width:3px,color:#000
    style End fill:#CE93D8,stroke:#6A1B9A,stroke-width:3px,color:#000

    linkStyle default stroke:#333,stroke-width:2px
```

## Phases to Execute

### 🔵 INCEPTION PHASE
- [x] Workspace Detection (COMPLETED)
- [x] Requirements Analysis (COMPLETED)
- [x] User Stories — **SKIP**
  - **Rationale**: Единственный стейкхолдер (Олег), персональный инструмент без нескольких персон/ролей, требования уже однозначны после клэрификации, нет необходимости в acceptance-критериях для командной синхронизации.
- [x] Execution Plan (Workflow Planning) — IN PROGRESS
- [ ] Application Design — **EXECUTE**
  - **Rationale**: Приложение состоит из нескольких логических компонентов с нетривиальным взаимодействием (детектор тап-алоне, переключатель раскладки, реестр источников ввода, хранилище настроек, монитор разрешений, контроллер menu bar UI, установщик LaunchAgent). Стоит явно зафиксировать границы компонентов и их интерфейсы перед тем как переходить к деталям бизнес-логики и коду.
- [ ] Units Generation — **SKIP**
  - **Rationale**: Это одно развёртываемое целое (один .app), не микросервисная и не многомодульная система — декомпозиция на units не добавляет ценности.

### 🟢 CONSTRUCTION PHASE (единственный юнит: `LangSwitch`)
- [ ] Functional Design — **EXECUTE**
  - **Rationale**: Алгоритм "тап-алоне" (различение одиночного тапа Cmd от начала сочетания клавиш) и логика восстановления после разрыва разрешения/tap — это нетривиальная бизнес-логика, которую стоит спроектировать явно (state machine, переходы состояний) до написания кода.
- [ ] NFR Requirements — **EXECUTE**
  - **Rationale**: В requirements.md уже зафиксированы конкретные NFR (неблокирующий event tap, самовосстановление после разрыва, минимальные разрешения, отсутствие внешних runtime-зависимостей) — стадия формализует их в конкретные технические решения (concurrency-модель, стратегия retry/polling для permission, выбор API).
- [ ] NFR Design — **EXECUTE**
  - **Rationale**: Естественное продолжение NFR Requirements — встраивание выбранных паттернов надёжности (auto re-enable tap, permission polling) в логическую архитектуру компонентов.
- [ ] Infrastructure Design — **SKIP**
  - **Rationale**: Нет облачной/серверной инфраструктуры — только локальное macOS-приложение и LaunchAgent plist; эта стадия предназначена для маппинга на облачные сервисы, что здесь неприменимо.
- [ ] Code Generation — **EXECUTE (ALWAYS)**
  - **Rationale**: Генерация Xcode-проекта, Swift-кода, LaunchAgent plist, README для сборки/установки.
- [ ] Build and Test — **EXECUTE (ALWAYS)**
  - **Rationale**: Инструкции по сборке через `xcodebuild`, юнит-тесты для тестируемой логики (детектор тап-алоне, парсинг источников ввода), а также ручной чек-лист для системных аспектов (разрешения, автозапуск), которые не покрываются автотестами.

### 🟡 OPERATIONS PHASE
- [ ] Operations — **PLACEHOLDER**
  - **Rationale**: Задел на будущее, сейчас не применяется — установка/автозапуск покрываются в Build and Test.

## Estimated Timeline
- **Total Stages to Execute**: 7 (Application Design, Functional Design, NFR Requirements, NFR Design, Code Generation, Build and Test — плюс уже завершённые Workspace Detection/Requirements Analysis/Workflow Planning)
- **Estimated Duration**: 1 рабочая сессия (small greenfield app, один юнит)

## Success Criteria
- **Primary Goal**: Работающее нативное menu-bar приложение, переключающее раскладку по тапу левого/правого Cmd, полностью заменяющее соответствующее правило Karabiner-Elements
- **Key Deliverables**: Xcode-проект `.app`, LaunchAgent plist, окно настроек пары языков, устойчивый к разрыву event tap и отзыву разрешения
- **Quality Gates**: Сборка через `xcodebuild` без ошибок; юнит-тесты на детектор тап-алоне проходят; ручная проверка на реальной машине подтверждает переключение раскладки и автозапуск
