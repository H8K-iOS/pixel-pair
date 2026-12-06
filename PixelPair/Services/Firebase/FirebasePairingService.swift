import FirebaseFirestore
import FirebaseFunctions
import Foundation

/// Пара через callable-функции (server/functions/src/pairing.ts).
@MainActor
final class FirebasePairingService: PairingService {
    private let stack: FirebaseStack

    init(stack: FirebaseStack) {
        self.stack = stack
    }

    func createPair(petName: String, species: PetSpecies, myName: String) async throws -> PairState {
        let result = try await call("createPair", ["petName": petName, "species": species.rawValue, "myName": myName,
                                                  "timeZone": TimeZone.current.identifier])
        return try await loadPair(from: result)
    }

    func joinPair(code: String, myName: String) async throws -> PairState {
        guard let code = InviteCode.normalized(code) else { throw PairingError.invalidCode }
        let result = try await call("joinPair", ["code": code, "myName": myName, "timeZone": TimeZone.current.identifier])
        return try await loadPair(from: result)
    }

    func leavePair() async throws {
        _ = try await call("leavePair", [:])
    }

    func deleteAccount() async throws {
        _ = try await call("deleteAccount", [:])
        try? stack.auth.signOut()
    }

    // MARK: Private

    private func call(_ name: String, _ data: [String: Any]) async throws -> [String: Any] {
        _ = try await stack.ensureSignedIn()
        do {
            let result = try await stack.functions.httpsCallable(name).call(data)
            return result.data as? [String: Any] ?? [:]
        } catch {
            throw Self.pairingError(error)
        }
    }

    private func loadPair(from result: [String: Any]) async throws -> PairState {
        guard let pairId = result["pairId"] as? String else { throw PairingError.unknown }
        let uid = try await stack.ensureSignedIn()
        do {
            let snapshot = try await stack.db.collection("pairs").document(pairId).getDocument()
            guard let data = snapshot.data(),
                  let state = PairDocumentMapper.pairState(from: FirestoreValues.normalized(data),
                                                           pairId: pairId, myUid: uid)
            else { throw PairingError.unknown }
            return state
        } catch let error as PairingError {
            throw error
        } catch {
            throw PairingError.noConnection
        }
    }

    /// `details.reason` из server/functions/src/errors.ts → понятная ошибка.
    nonisolated static func pairingError(_ error: Error) -> PairingError {
        let nsError = error as NSError
        if nsError.domain == FunctionsErrorDomain {
            let details = nsError.userInfo[FunctionsErrorDetailsKey] as? [String: Any]
            switch details?["reason"] as? String {
            case "code-not-found": return .codeNotFound
            case "code-expired": return .codeExpired
            case "pair-full": return .pairFull
            case "own-code": return .ownCode
            case "already-paired": return .alreadyPaired
            case "invalid-input": return .invalidCode
            default: break
            }
            switch FunctionsErrorCode(rawValue: nsError.code) {
            case .unavailable, .deadlineExceeded: return .noConnection
            default: return .unknown
            }
        }
        if nsError.domain == NSURLErrorDomain { return .noConnection }
        return .unknown
    }
}
