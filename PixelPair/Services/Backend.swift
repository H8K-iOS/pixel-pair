import Foundation

/// Куда ходит приложение. Выбирается при запуске (`BackendConfig.resolve`).
enum Backend: Equatable {
    /// Мок-сервер на телефоне с партнёром-симулятором (Debug-меню).
    case mock
    /// Эмулятор Firebase на Mac (`cd server/functions && npm run serve`).
    case emulator(host: String)
    /// Настоящий проект Firebase: в бандле есть `GoogleService-Info.plist`.
    case firebase
}

enum BackendConfig {
    /// Правила выбора:
    /// 1. В Debug можно указать явно аргументами запуска схемы: `-backend mock`,
    ///    `-backend emulator` (+ `-emulatorHost 192.168.1.10` для реального iPhone, по умолчанию 127.0.0.1).
    /// 2. Есть `GoogleService-Info.plist` в бандле — настоящий Firebase.
    /// 3. Иначе мок: приложение собирается и работает без проекта Firebase.
    static func resolve(bundle: Bundle = .main, defaults: UserDefaults = .standard) -> Backend {
        #if DEBUG
        switch defaults.string(forKey: "backend") {
        case "mock":
            return .mock
        case "emulator":
            return .emulator(host: defaults.string(forKey: "emulatorHost") ?? "127.0.0.1")
        default:
            break
        }
        #endif
        if bundle.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            return .firebase
        }
        return .mock
    }
}
