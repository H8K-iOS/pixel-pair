import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import Foundation

/// Настройка Firebase и общие объекты для сервисов. Создаётся, только если `Backend` не `.mock`,
/// поэтому без `GoogleService-Info.plist` Firebase вообще не трогается.
@MainActor
final class FirebaseStack {
    /// Регион callable-функций, совпадает с `REGION` в server/functions/src/index.ts.
    static let functionsRegion = "europe-west1"
    static let emulatorProjectID = "demo-pixel-pair"

    let db: Firestore
    let functions: Functions
    let auth: Auth

    init(backend: Backend) {
        if FirebaseApp.app() == nil {
            switch backend {
            case .emulator:
                // Эмулятору не нужен настоящий проект: проект demo-* и формальные ключи.
                let options = FirebaseOptions(googleAppID: "1:1234567890:ios:0000000000000000",
                                              gcmSenderID: "1234567890")
                options.projectID = Self.emulatorProjectID
                options.apiKey = "AIzaSyDemoKeyForLocalEmulatorOnly000000"
                options.bundleID = Bundle.main.bundleIdentifier ?? "com.pixelpair.app"
                FirebaseApp.configure(options: options)
            case .firebase, .mock:
                FirebaseApp.configure()
            }
        }

        auth = Auth.auth()
        db = Firestore.firestore()
        functions = Functions.functions(region: Self.functionsRegion)

        if case .emulator(let host) = backend {
            auth.useEmulator(withHost: host, port: 9099)
            functions.useEmulator(withHost: host, port: 5001)
            let settings = db.settings
            settings.host = "\(host):8080"
            settings.isSSLEnabled = false
            settings.cacheSettings = MemoryCacheSettings()
            db.settings = settings
        }
    }

    /// uid анонимного пользователя. Входит при первом вызове (docs/architecture-sync.md, раздел 2).
    func ensureSignedIn() async throws -> String {
        if let uid = auth.currentUser?.uid { return uid }
        return try await auth.signInAnonymously().user.uid
    }

    var currentUID: String? { auth.currentUser?.uid }
}

/// Значения из Firestore для `PairDocumentMapper`: `Timestamp` → `Date`, и обратно для записи.
enum FirestoreValues {
    static func normalizedValue(_ value: Any) -> Any {
        switch value {
        case let timestamp as Timestamp:
            return timestamp.dateValue()
        case let dictionary as [String: Any]:
            return dictionary.mapValues { normalizedValue($0) }
        case let array as [Any]:
            return array.map { normalizedValue($0) }
        default:
            return value
        }
    }

    static func normalized(_ data: [String: Any]) -> [String: Any] {
        data.mapValues { normalizedValue($0) }
    }

    static func forWriting(_ data: [String: Any]) -> [String: Any] {
        data.mapValues { value in
            if let date = value as? Date { return Timestamp(date: date) }
            return value
        }
    }
}
