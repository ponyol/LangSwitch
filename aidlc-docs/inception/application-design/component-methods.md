# Component Methods — LangSwitch

Детализация: только публичный интерфейс каждого компонента (Вопрос 6 = A). Конкретные бизнес-правила и внутренние детали алгоритмов — в Functional Design (CONSTRUCTION phase).

Коммуникация — Combine (`@Published` свойства и `PassthroughSubject`/`AnyPublisher` события), согласно Вопросу 5 = B.

---

## TapAloneDetector

```swift
protocol TapAloneDetecting {
    /// Поток событий: сработал тап-алоне левого или правого Cmd
    var tapAloneEvents: AnyPublisher<CmdSide, Never> { get }

    /// Передать очередное низкоуровневое событие клавиатуры для анализа
    func process(_ event: CGEvent, type: CGEventType)
}

enum CmdSide {
    case left
    case right
}
```

---

## EventTapManager

```swift
protocol EventTapManaging {
    /// Текущий статус tap'а
    var status: AnyPublisher<EventTapStatus, Never> { get }

    /// Создать и включить event tap (вызывается при запуске и при восстановлении разрешения)
    func start()

    /// Остановить и удалить event tap (например, при отзыве разрешения или выходе)
    func stop()
}

enum EventTapStatus {
    case disabledNoPermission
    case active
    case disabledByError(String)
}
```

---

## InputSourceSwitcher

```swift
protocol InputSourceSwitching {
    /// Переключить активный источник ввода на указанный идентификатор (например, "com.apple.keylayout.Russian")
    /// Возвращает false, если источник с таким идентификатором не найден или переключение не удалось
    func switchTo(inputSourceID: String) -> Bool
}
```

---

## InputSourceRegistry

```swift
protocol InputSourceProviding {
    /// Список всех источников ввода, установленных в системе и доступных для выбора
    func availableInputSources() -> [InputSourceDescriptor]
}

struct InputSourceDescriptor {
    let id: String          // например, "com.apple.keylayout.ABC"
    let displayName: String // например, "ABC" / "Russian"
}
```

---

## LanguagePairStore

```swift
protocol LanguagePairStoring {
    /// Текущая пара языков; публикует изменения через Combine
    var currentPair: AnyPublisher<LanguagePair, Never> { get }

    /// Сохранить новую пару языков (персистентно)
    func save(_ pair: LanguagePair)

    /// Загрузить сохранённую пару (или пару по умолчанию, если не задана)
    func loadCurrentPair() -> LanguagePair
}

struct LanguagePair {
    let leftCmdInputSourceID: String   // по умолчанию "com.apple.keylayout.ABC"
    let rightCmdInputSourceID: String  // по умолчанию "com.apple.keylayout.Russian"
}
```

---

## PermissionMonitor

```swift
protocol PermissionMonitoring {
    /// Текущий статус разрешения Input Monitoring; публикует изменения через Combine
    var permissionStatus: AnyPublisher<Bool, Never> { get }

    /// Немедленно проверить статус разрешения (вне обычного цикла опроса)
    func checkNow()

    /// Начать периодический фоновый опрос статуса
    func startPolling()

    /// Остановить периодический опрос
    func stopPolling()
}
```

---

## MenuBarController

```swift
protocol MenuBarPresenting {
    /// Открыть окно настроек
    func openSettings()

    /// Завершить приложение
    func quit()
}
```

*Примечание: `MenuBarController` — преимущественно SwiftUI `MenuBarExtra`-view, подписанная на `LanguagePairStore.currentPair` и `PermissionMonitor.permissionStatus` для отображения статуса; `openSettings()`/`quit()` — единственные императивные действия, вызываемые из меню.*

---

## SettingsWindowController

```swift
protocol SettingsPresenting {
    /// Список источников ввода для отображения в UI выбора
    var availableInputSources: [InputSourceDescriptor] { get }

    /// Применить выбор пользователя как новую пару языков
    func applySelection(left: InputSourceDescriptor, right: InputSourceDescriptor)
}
```

---

## AppCoordinator

```swift
protocol AppCoordinating {
    /// Инициализировать и связать все компоненты; вызывается один раз при запуске приложения
    func start()

    /// Зарегистрировать приложение для автозапуска при логине (SMAppService)
    func registerForLaunchAtLogin()
}
```
