
import AuthenticationServices
#if os(iOS)
import Flutter
#elseif os(macOS)
import FlutterMacOS
#endif

/**
 A protocol that defines passkey-based authentication and registration services.

 Implementations of this protocol should handle the necessary steps for both user authentication and registration using passkey challenges.
 */
protocol PasskeyAuthService {
    /**
     Authenticates a user using a passkey.

     This method initiates the authentication process by using the provided request options to generate and verify a passkey challenge. The result is returned asynchronously through the completion handler.

     - Parameter request: An instance of `AuthGenerateOptionResponseData` that contains the challenge and options required for authentication.
     - Parameter completion: A closure executed once authentication is complete. It provides a `Result` which, on success, contains a `GetPasskeyAuthenticationResponseData` with the authentication details, or on failure, an `Error` describing what went wrong.
     */
    func authenticate(request: AuthGenerateOptionResponseData, completion: @escaping (Result<GetPasskeyAuthenticationResponseData, Error>) -> Void)
    
    /**
     Registers a user using a passkey.

     This method initiates the registration process by processing the registration option data to generate and verify a registration challenge. The result is delivered asynchronously via the completion handler.

     - Parameter option: An instance of `RegisterGenerateOptionData` that contains the registration options and challenge details.
     - Parameter completion: A closure executed after registration completes. It provides a `Result` which, on success, includes a `CreatePasskeyResponseData` with the registration details, or on failure, an `Error` indicating the problem encountered.
     */
    func register(option: RegisterGenerateOptionData, completion: @escaping (Result<CreatePasskeyResponseData, Error>) -> Void)

    /// Starts a conditional (background) registration. Requires iOS 18 / macOS 15; below that it
    /// completes with `platformNotSupported` and shows no UI.
    func registerConditionally(option: RegisterGenerateOptionData, completion: @escaping (Result<CreatePasskeyResponseData, Error>) -> Void)

    /// Combined passkey / saved-password sign-in in one system sheet. Modal.
    func signIn(passkey: AuthGenerateOptionResponseData?, password: Bool, completion: @escaping (Result<SignInResponse, Error>) -> Void)

    /// Saves a password via `ASCredentialDataManager` (iOS 26.2+ only). Modal.
    func savePassword(request: SavePasswordRequest, completion: @escaping (Result<Void, Error>) -> Void)
}


@available(iOS 16.0, macOS 13.0, *)
class PasskeyAuthServiceImpl: PasskeyAuthService {
    private let window: ASPresentationAnchor
    private var registerController: RegisterController? = nil
    private var authenController: AuthenticateController? = nil
    private var signInController: SignInController? = nil
    private var conditionalController: RegisterController? = nil
    /// Completes the pending background request with NOT_PERFORMED and frees its slot.
    private var forceCompleteBackground: (() -> Void)? = nil
    /// Tracks modal and background requests. Pigeon calls arrive on the main thread, so no locking.
    private var slots = RequestSlots()

    init(window: ASPresentationAnchor) {
        self.window = window
    }

    // MARK: PasskeyAuthService

    func authenticate(request: AuthGenerateOptionResponseData, completion: @escaping (Result<GetPasskeyAuthenticationResponseData, Error>) -> Void) {
        guard beginModalOperation() else {
            completion(.failure(pigeonError(operationInProgressError())))
            return
        }
        let finish = wrapCompletion(completion, finishing: { $0.slots.finishModal() })

        guard let challenge = Data.fromBase64Url(request.challenge), !challenge.isEmpty else {
            finish(.failure(pigeonError(convertCustomError(.decodingChallenge))))
            return
        }

        let requests: [ASAuthorizationRequest]
        switch makeAssertionRequests(request, challenge: challenge) {
        case .success(let built): requests = built
        case .failure(let e):
            finish(.failure(e))
            return
        }

        let preferImmediate = request.preferImmediatelyAvailableCredentials ?? false
        authenController = AuthenticateController(
            window: window,
            preferImmediatelyAvailableCredentials: preferImmediate,
            completion: finish
        )
        authenController?.run(requests: requests)
    }

    func register(option: RegisterGenerateOptionData, completion: @escaping (Result<CreatePasskeyResponseData, Error>) -> Void) {
        guard beginModalOperation() else {
            completion(.failure(pigeonError(operationInProgressError())))
            return
        }
        let finish = wrapCompletion(completion, finishing: { $0.slots.finishModal() })

        let kinds = registrationKinds(
            attachment: option.authenticatorSelection?.authenticatorAttachment,
            hints: normalizedStrings(option.hints)
        )
        var requests: [ASAuthorizationRequest] = []
        for kind in kinds {
            switch kind {
            case .platform:
                switch makeRegistrationRequest(option) {
                case .success(let r): requests.append(r)
                case .failure(let e):
                    finish(.failure(e))
                    return
                }
            case .securityKey:
                switch makeSecurityKeyRegistrationRequest(option) {
                case .success(let r): requests.append(r)
                case .failure(let e):
                    finish(.failure(e))
                    return
                }
            }
        }
        registerController = RegisterController(window: window, username: option.user.name, completion: finish)
        registerController?.run(requests: requests)
    }

    func registerConditionally(option: RegisterGenerateOptionData, completion: @escaping (Result<CreatePasskeyResponseData, Error>) -> Void) {
        guard #available(iOS 18.0, macOS 15.0, *) else {
            completion(.failure(pigeonError(PasskeyException(
                errorType: .platformNotSupported,
                message: "Conditional registration requires iOS 18 / macOS 15",
                details: "registerConditionally is not available on this OS version"
            ))))
            return
        }
        switch slots.beginBackground() {
        case .reject:
            completion(.failure(pigeonError(operationInProgressError())))
            return
        case .cancelBackgroundThenProceed:
            cancelPendingBackground()
            _ = slots.beginBackground()
        case .proceed:
            break
        }
        var controllerRef: RegisterController? = nil
        let finish = wrapCompletion(completion, finishing: { me in
            me.slots.finishBackground()
            // The wrapper runs once, so this only clears this request's own state.
            if me.conditionalController === controllerRef { me.conditionalController = nil }
            me.forceCompleteBackground = nil
        })
        forceCompleteBackground = {
            finish(.failure(pigeonError(PasskeyException(
                errorType: .conditionalCreateNotPerformed,
                message: "Conditional registration was not performed",
                details: "Superseded by another passkey request"
            ))))
        }

        let request: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest
        switch makeRegistrationRequest(option) {
        case .success(let r): request = r
        case .failure(let e):
            finish(.failure(e))
            return
        }
        request.requestStyle = .conditional
        let controller = RegisterController(window: window, username: option.user.name, isConditional: true, completion: finish)
        controllerRef = controller
        conditionalController = controller
        // Conditional create is platform-only and ignores hints / authenticatorAttachment.
        controller.run(requests: [request])
    }

    func signIn(passkey: AuthGenerateOptionResponseData?, password: Bool, completion: @escaping (Result<SignInResponse, Error>) -> Void) {
        let inputs = passkey.map {
            SignInPasskeyInputs(
                hints: normalizedStrings($0.hints),
                allowTransports: $0.allowCredentials.flatMap { $0.transports ?? [] }
            )
        }
        guard signInRequestKinds(passkey: inputs, password: password) != nil else {
            completion(.failure(pigeonError(PasskeyException(
                errorType: .invalidParameters,
                message: "signIn needs a passkey request, a password request, or both",
                details: "passkey is null and password is false"
            ))))
            return
        }
        guard beginModalOperation() else {
            completion(.failure(pigeonError(operationInProgressError())))
            return
        }
        let finish = wrapCompletion(completion, finishing: { me in
            me.slots.finishModal()
            me.signInController = nil
        })

        var requests: [ASAuthorizationRequest] = []
        if password {
            requests.append(ASAuthorizationPasswordProvider().createRequest())
        }
        if let passkey = passkey {
            guard let challenge = Data.fromBase64Url(passkey.challenge), !challenge.isEmpty else {
                finish(.failure(pigeonError(convertCustomError(.decodingChallenge))))
                return
            }
            switch makeAssertionRequests(passkey, challenge: challenge) {
            case .success(let built): requests += built
            case .failure(let e):
                finish(.failure(e))
                return
            }
        }
        let controller = SignInController(
            window: window,
            preferImmediatelyAvailableCredentials: passkey?.preferImmediatelyAvailableCredentials ?? false,
            completion: finish
        )
        signInController = controller
        controller.run(requests: requests)
    }

    func savePassword(request: SavePasswordRequest, completion: @escaping (Result<Void, Error>) -> Void) {
        #if os(iOS)
        guard #available(iOS 26.2, *) else {
            completion(.failure(pigeonError(savePasswordNotSupportedError())))
            return
        }
        guard beginModalOperation() else {
            completion(.failure(pigeonError(operationInProgressError())))
            return
        }
        let finish = wrapCompletion(completion, finishing: { $0.slots.finishModal() })
        let window = self.window
        Task { @MainActor in
            do {
                try await ASCredentialDataManager().save(
                    password: ASPasswordCredential(user: request.username, password: request.password),
                    for: ASAutoFillURLScope(host: request.domain),
                    title: request.title,
                    anchor: window
                )
                finish(.success(()))
            } catch {
                // Never put the password in the error.
                finish(.failure(pigeonError(convertAuthorizationError(error, preferImmediatelyAvailableCredentials: false))))
            }
        }
        #else
        completion(.failure(pigeonError(savePasswordNotSupportedError())))
        #endif
    }

    private func savePasswordNotSupportedError() -> PasskeyException {
        PasskeyException(
            errorType: .platformNotSupported,
            message: "Saving a password requires iOS 26.2",
            details: "savePassword is not available on this OS version"
        )
    }

    /// Builds the assertion requests (platform and/or security key) shared by `authenticate` and `signIn`.
    private func makeAssertionRequests(_ request: AuthGenerateOptionResponseData, challenge: Data) -> Result<[ASAuthorizationRequest], PigeonError> {
        let kinds = assertionKinds(
            hints: normalizedStrings(request.hints),
            allowTransports: request.allowCredentials.flatMap { $0.transports ?? [] }
        )
        var requests: [ASAuthorizationRequest] = []
        for kind in kinds {
            switch kind {
            case .platform:
                let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: request.rpId)
                let assertion = provider.createCredentialAssertionRequest(challenge: challenge)
                assertion.allowedCredentials = parseCredentials(credentialIDs: request.allowCredentials.map { $0.id })
                if let uv = userVerificationPreference(from: request.userVerification) {
                    assertion.userVerificationPreference = uv
                }
                guard applyPrfAssertionInput(request.extensions?.prf, to: assertion) else {
                    return .failure(pigeonError(invalidPrfEvalError()))
                }
                applyLargeBlobAssertionInput(request.extensions?.largeBlob, to: assertion)
                requests.append(assertion)
            case .securityKey:
                requests.append(makeSecurityKeyAssertionRequest(request, challenge: challenge))
            }
        }
        return .success(requests)
    }

    /// Validates `option` and builds the platform registration request shared by modal and
    /// conditional registration.
    private func decodeRegistrationInputs(_ option: RegisterGenerateOptionData) -> Result<(challenge: Data, userID: Data), PigeonError> {
        guard let challenge = Data.fromBase64Url(option.challenge), !challenge.isEmpty else {
            return .failure(pigeonError(convertCustomError(.decodingChallenge)))
        }

        // WebAuthn JSON carries user.id as base64url bytes. Android's Credential Manager decodes
        // it the same way, so both platforms now produce the same user handle.
        guard let userID = Data.fromBase64Url(option.user.id), !userID.isEmpty else {
            return .failure(pigeonError(PasskeyException(
                errorType: .invalidFormat,
                message: "user.id must be base64url-encoded",
                details: "WebAuthn user.id is the base64url encoding of the user handle bytes; received \"\(option.user.id)\""
            )))
        }
        return .success((challenge, userID))
    }

    private func makeRegistrationRequest(_ option: RegisterGenerateOptionData) -> Result<ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest, PigeonError> {
        let challenge: Data
        let userID: Data
        switch decodeRegistrationInputs(option) {
        case .success(let decoded): (challenge, userID) = decoded
        case .failure(let e): return .failure(e)
        }

        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: option.rp.id)
        let request = provider.createCredentialRegistrationRequest(
            challenge: challenge,
            name: option.user.name,
            userID: userID
        )
        if !option.user.displayName.isEmpty {
            request.displayName = option.user.displayName
        }
        if let uv = userVerificationPreference(from: option.authenticatorSelection?.userVerification) {
            request.userVerificationPreference = uv
        }
        if let kind = attestationKind(from: option.attestation) {
            request.attestationPreference = kind
        }
        if #available(iOS 17.4, macOS 13.5, *) {
            request.excludedCredentials = parseCredentials(credentialIDs: option.excludeCredentials.map { $0.id })
        }
        guard applyPrfRegistrationInput(option.extensions.prf, to: request) else {
            return .failure(pigeonError(invalidPrfEvalError()))
        }
        applyLargeBlobRegistrationInput(option.extensions.largeBlob, to: request)
        return .success(request)
    }

    /// Builds the security-key (USB / NFC / BLE) registration request.
    /// PRF and largeBlob are intentionally not applied: security-key PRF only exists from
    /// iOS/macOS 26.4 and largeBlob has no security-key API.
    private func makeSecurityKeyRegistrationRequest(_ option: RegisterGenerateOptionData) -> Result<ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest, PigeonError> {
        let challenge: Data
        let userID: Data
        switch decodeRegistrationInputs(option) {
        case .success(let decoded): (challenge, userID) = decoded
        case .failure(let e): return .failure(e)
        }

        let provider = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: option.rp.id)
        let displayName = option.user.displayName.isEmpty ? option.user.name : option.user.displayName
        let request = provider.createCredentialRegistrationRequest(
            challenge: challenge,
            displayName: displayName,
            name: option.user.name,
            userID: userID
        )
        let params = option.pubKeyCredParams.map {
            ASAuthorizationPublicKeyCredentialParameters(algorithm: ASCOSEAlgorithmIdentifier(rawValue: Int($0.alg)))
        }
        if !params.isEmpty {
            request.credentialParameters = params
        }
        if let rk = residentKeyPreference(from: option.authenticatorSelection?.residentKey) {
            request.residentKeyPreference = rk
        }
        request.excludedCredentials = securityKeyDescriptors(
            ids: option.excludeCredentials.map { (id: $0.id, transports: $0.transports) }
        )
        if let uv = userVerificationPreference(from: option.authenticatorSelection?.userVerification) {
            request.userVerificationPreference = uv
        }
        if let kind = attestationKind(from: option.attestation) {
            request.attestationPreference = kind
        }
        return .success(request)
    }

    private func makeSecurityKeyAssertionRequest(_ request: AuthGenerateOptionResponseData, challenge: Data) -> ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest {
        let provider = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: request.rpId)
        let assertion = provider.createCredentialAssertionRequest(challenge: challenge)
        assertion.allowedCredentials = securityKeyDescriptors(
            ids: request.allowCredentials.map { (id: $0.id, transports: $0.transports) }
        )
        if let uv = userVerificationPreference(from: request.userVerification) {
            assertion.userVerificationPreference = uv
        }
        // appid is accepted but ignored: `ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest.appID`
        // is a web-browser-only option, restricted to entitled web browsers.
        return assertion
    }

    // MARK: In-flight guard

    /// Claims the modal slot. A pending background (conditional) request is cancelled first;
    /// its own completion then fires once with `.conditionalCreateNotPerformed`.
    private func beginModalOperation() -> Bool {
        switch slots.beginModal() {
        case .reject:
            return false
        case .cancelBackgroundThenProceed:
            cancelPendingBackground()
            return true
        case .proceed:
            return true
        }
    }

    /// Completes the pending conditional request itself (so the slot cannot get stuck if the
    /// system never calls back), then cancels its controller. The late delegate callback hits the
    /// completion wrapper's `done` flag and is dropped.
    private func cancelPendingBackground() {
        let controller = conditionalController
        forceCompleteBackground?()
        controller?.cancel()
    }

    /// Frees the slot and completes at most once, even if the system calls back twice.
    private func wrapCompletion<T>(_ completion: @escaping (Result<T, Error>) -> Void, finishing: @escaping (PasskeyAuthServiceImpl) -> Void) -> (Result<T, Error>) -> Void {
        var done = false
        return { [weak self] result in
            if done { return }
            done = true
            if let self = self { finishing(self) }
            completion(result)
        }
    }

    private func operationInProgressError() -> PasskeyException {
        PasskeyException(
            errorType: .operationNotSupported,
            message: "A passkey operation is already in progress",
            details: "Wait for the pending register/authenticate call to complete before starting another"
        )
    }

    // MARK: Extension inputs

    @available(iOS 18.0, macOS 15.0, *)
    private func prfInputValues(from eval: [String?: String?]) -> ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues? {
        guard let firstStr = eval["first"] as? String, let salt1 = Data.fromBase64Url(firstStr) else {
            return nil
        }
        var salt2: Data? = nil
        if let secondStr = eval["second"] as? String {
            salt2 = Data.fromBase64Url(secondStr)
        }
        return ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues(saltInput1: salt1, saltInput2: salt2)
    }

    /// Returns false when eval is present but its "first" salt is missing or not base64url.
    private func applyPrfAssertionInput(_ prf: PrfExtensionInput?, to request: ASAuthorizationPlatformPublicKeyCredentialAssertionRequest) -> Bool {
        guard #available(iOS 18.0, macOS 15.0, *), let eval = prf?.eval else { return true }
        guard let values = prfInputValues(from: eval) else { return false }
        request.prf = .inputValues(values)
        return true
    }

    private func applyPrfRegistrationInput(_ prf: PrfExtensionInput?, to request: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest) -> Bool {
        guard #available(iOS 18.0, macOS 15.0, *), let prf = prf else { return true }
        guard let eval = prf.eval else {
            request.prf = .checkForSupport
            return true
        }
        guard let values = prfInputValues(from: eval) else { return false }
        // Evaluate salts at creation time; results come back in clientExtensionResults.prf.results.
        request.prf = .inputValues(values)
        return true
    }

    private func invalidPrfEvalError() -> PasskeyException {
        PasskeyException(
            errorType: .invalidFormat,
            message: "prf.eval.first must be base64url-encoded",
            details: "The PRF extension was requested with an eval dictionary whose \"first\" salt is missing or not base64url"
        )
    }

    private func applyLargeBlobAssertionInput(_ input: LargeBlobExtensionAuthInput?, to request: ASAuthorizationPlatformPublicKeyCredentialAssertionRequest) {
        guard #available(iOS 17.0, macOS 14.0, *), let input = input else {
            return
        }
        if input.read == true {
            request.largeBlob = .read
        } else if let write = input.write {
            request.largeBlob = .write(write.data)
        }
    }

    private func applyLargeBlobRegistrationInput(_ input: LargeBlobExtensionRegistrationInput?, to request: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest) {
        guard #available(iOS 17.0, macOS 14.0, *), let input = input else {
            return
        }
        request.largeBlob = input.support == "required" ? .supportRequired : .supportPreferred
    }

    private func parseCredentials(credentialIDs: [String]) -> [ASAuthorizationPlatformPublicKeyCredentialDescriptor] {
        credentialIDs.compactMap { id in
            Data.fromBase64Url(id).map { ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0) }
        }
    }
}

