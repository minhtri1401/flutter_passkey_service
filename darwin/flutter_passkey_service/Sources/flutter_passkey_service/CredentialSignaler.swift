import Foundation
import AuthenticationServices

/// Error carrying a ready-made PasskeyException, thrown while decoding Signal API arguments.
struct SignalArgumentError: Error {
    let exception: PasskeyException
}

enum SignalBackend: Equatable {
    case dataManager
    case updater
    case unsupported
}

/// WebAuthn Signal API on Apple platforms. Signals are not modal: no key window, no RequestSlots.
enum CredentialSignaler {
    /// ASCredentialDataManager is iOS/macOS 26.2+; ASCredentialUpdater (deprecated in 26.2) covers 26.0-26.1.
    static func backend(for os: OperatingSystemVersion) -> SignalBackend {
        if os.majorVersion > 26 || (os.majorVersion == 26 && os.minorVersion >= 2) {
            return .dataManager
        }
        if os.majorVersion == 26 {
            return .updater
        }
        return .unsupported
    }

    static func decodeId(_ value: String, field: String) throws -> Data {
        guard !value.isEmpty, let data = Data.fromBase64Url(value), !data.isEmpty else {
            throw SignalArgumentError(exception: PasskeyException(
                errorType: .invalidFormat,
                message: "Invalid base64url value for \(field)",
                details: field
            ))
        }
        return data
    }

    static func decodeIds(_ values: [String], field: String) throws -> [Data] {
        try values.enumerated().map { index, value in
            try decodeId(value, field: "\(field)[\(index)]")
        }
    }

    // MARK: Public entry points

    static func signalUnknownCredential(rpId: String, credentialId: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let id: Data
        do { id = try decodeId(credentialId, field: "credentialId") } catch { return fail(error, completion) }
        run("signalUnknownCredential", .unknown(rpId: rpId, credentialId: id), completion)
    }

    static func signalAllAcceptedCredentials(rpId: String, userId: String, allAcceptedCredentialIds: [String], completion: @escaping (Result<Void, Error>) -> Void) {
        let user: Data
        let ids: [Data]
        do {
            user = try decodeId(userId, field: "userId")
            ids = try decodeIds(allAcceptedCredentialIds, field: "allAcceptedCredentialIds")
        } catch { return fail(error, completion) }
        run("signalAllAcceptedCredentials", .allAccepted(rpId: rpId, userId: user, credentialIds: ids), completion)
    }

    /// Apple only supports updating the account name; `displayName` has no counterpart and is ignored.
    static func signalCurrentUserDetails(rpId: String, userId: String, name: String, displayName: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let user: Data
        do { user = try decodeId(userId, field: "userId") } catch { return fail(error, completion) }
        run("signalCurrentUserDetails", .update(rpId: rpId, userId: user, name: name), completion)
    }

    // MARK: Routing

    private enum Operation {
        case unknown(rpId: String, credentialId: Data)
        case allAccepted(rpId: String, userId: Data, credentialIds: [Data])
        case update(rpId: String, userId: Data, name: String)
    }

    private static func fail(_ error: Error, _ completion: (Result<Void, Error>) -> Void) {
        if let e = error as? SignalArgumentError {
            completion(.failure(pigeonError(e.exception)))
        } else {
            completion(.failure(pigeonError(unknown(error))))
        }
    }

    private static func unknown(_ error: Error) -> PasskeyException {
        PasskeyException(errorType: .unknownError, message: error.localizedDescription, details: String(describing: error))
    }

    private static func run(_ method: String, _ op: Operation, _ completion: @escaping (Result<Void, Error>) -> Void) {
        let work: (() async throws -> Void)?
        if #available(iOS 26.2, macOS 26.2, *) {
            work = { try await performWithDataManager(op) }
        } else if #available(iOS 26.0, macOS 26.0, *) {
            work = { try await performWithUpdater(op) }
        } else {
            work = nil
        }
        guard let work else {
            completion(.failure(pigeonError(PasskeyException(
                errorType: .platformNotSupported,
                message: "The Signal API requires iOS 26 / macOS 26",
                details: method
            ))))
            return
        }
        Task { @MainActor in
            do {
                try await work()
                completion(.success(()))
            } catch {
                completion(.failure(pigeonError(unknown(error))))
            }
        }
    }

    @available(iOS 26.2, macOS 26.2, *)
    private static func performWithDataManager(_ op: Operation) async throws {
        let manager = ASCredentialDataManager()
        switch op {
        case let .unknown(rpId, id):
            try await manager.reportUnknownPublicKeyCredential(relyingPartyIdentifier: rpId, credentialID: id)
        case let .allAccepted(rpId, user, ids):
            try await manager.reportAllAcceptedPublicKeyCredentials(relyingPartyIdentifier: rpId, userHandle: user, acceptedCredentialIDs: ids)
        case let .update(rpId, user, name):
            try await manager.reportPublicKeyCredentialUpdate(relyingPartyIdentifier: rpId, userHandle: user, newName: name)
        }
    }

    @available(iOS, introduced: 26.0, deprecated: 26.2)
    @available(macOS, introduced: 26.0, deprecated: 26.2)
    private static func performWithUpdater(_ op: Operation) async throws {
        let updater = ASCredentialUpdater()
        switch op {
        case let .unknown(rpId, id):
            try await updater.reportUnknownPublicKeyCredential(relyingPartyIdentifier: rpId, credentialID: id)
        case let .allAccepted(rpId, user, ids):
            try await updater.reportAllAcceptedPublicKeyCredentials(relyingPartyIdentifier: rpId, userHandle: user, acceptedCredentialIDs: ids)
        case let .update(rpId, user, name):
            try await updater.reportPublicKeyCredentialUpdate(relyingPartyIdentifier: rpId, userHandle: user, newName: name)
        }
    }
}
