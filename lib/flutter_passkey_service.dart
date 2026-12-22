import 'dart:convert';
import 'dart:typed_data';
import 'flutter_passkey_service_platform_interface.dart';
import 'pigeons/messages.g.dart';
import 'src/sign_in_result.dart';

export 'pigeons/messages.g.dart' show ClientCapabilities;
export 'src/sign_in_result.dart' hide signInResultFromResponse;

/// Main API class for Flutter Passkey Service
class FlutterPasskeyService {
  /// Registers a new passkey for the user
  ///
  /// [options] - Registration options containing user info, RP info, etc.
  /// Returns [CreatePasskeyResponseData] with the created credential information
  ///
  /// Throws [PasskeyException] if registration fails
  static Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) async {
    return FlutterPasskeyServicePlatform.instance.register(
      _unpadRegistration(options),
    );
  }

  /// Authenticates the user with an existing passkey
  ///
  /// [request] - Authentication request containing challenge, RP ID, etc.
  /// Returns [GetPasskeyAuthenticationResponseData] with authentication result
  ///
  /// Throws [PasskeyException] if authentication fails
  static Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) async {
    return FlutterPasskeyServicePlatform.instance.authenticate(
      _unpadAuthentication(request),
    );
  }

  /// Shows one sheet offering saved passwords and passkeys, and returns the
  /// one the user picks.
  ///
  /// [passkey] - Authentication options for a passkey. Omit to skip passkeys.
  /// [password] - Whether saved passwords are offered. Defaults to true.
  ///
  /// [authenticate] stays passkey-only. On web, signIn is passkey-only and
  /// [password] is ignored.
  ///
  /// Modal: a pending [registerConditionally] call completes with
  /// `conditionalCreateNotPerformed`.
  ///
  /// Throws [PasskeyException] with `invalidParameters` when [passkey] is
  /// null and [password] is false. Throws [PasskeyException] if sign-in fails.
  static Future<SignInResult> signIn({
    AuthGenerateOptionResponseData? passkey,
    bool password = true,
  }) async {
    if (passkey == null && !password) {
      throw PasskeyException(
        errorType: PasskeyErrorType.invalidParameters,
        message: 'passkey or password must be requested',
        details: 'passkey,password',
      );
    }
    final response = await FlutterPasskeyServicePlatform.instance.signIn(
      passkey: passkey == null ? null : _unpadAuthentication(passkey),
      password: password,
    );
    return signInResultFromResponse(response);
  }

  /// Offers to save a password to the platform password manager.
  ///
  /// [domain] is required by Apple: it becomes the host of the
  /// ASAutoFillURLScope. Android ignores it.
  ///
  /// Modal: a pending [registerConditionally] call completes with
  /// `conditionalCreateNotPerformed`.
  ///
  /// Throws [PasskeyException] with `invalidParameters` when [username],
  /// [password] or [domain] is empty. Throws `platformNotSupported` on iOS
  /// below 26.2, on macOS and on web.
  static Future<void> savePassword({
    required String username,
    required String password,
    required String domain,
    String? title,
  }) async {
    final fields = {
      'username': username,
      'password': password,
      'domain': domain,
    };
    for (final field in fields.entries) {
      if (field.value.isEmpty) {
        throw PasskeyException(
          errorType: PasskeyErrorType.invalidParameters,
          message: '${field.key} must not be empty',
          details: field.key,
        );
      }
    }
    return FlutterPasskeyServicePlatform.instance.savePassword(
      SavePasswordRequest(
        username: username,
        password: password,
        domain: domain,
        title: title,
      ),
    );
  }

  /// Reports which passkey features this device can use, without showing UI.
  ///
  /// Best-effort and client-side, like WebAuthn `getClientCapabilities()`.
  /// Each key is `true` when the OS exposes the API, `false` when it
  /// definitely does not, and `null` when the answer is unknown. Android
  /// reports `null` for keys that depend on the credential provider.
  static Future<ClientCapabilities> getClientCapabilities() async {
    return FlutterPasskeyServicePlatform.instance.getClientCapabilities();
  }

  /// Opportunistically upgrades the signed-in user to a passkey, without UI.
  ///
  /// Intended to be called right after a password sign-in succeeds. It may
  /// fail without UI with `PasskeyErrorType.conditionalCreateNotPerformed`;
  /// callers should ignore that and retry on the next sign-in.
  ///
  /// Only the platform authenticator is used, so `hints` and
  /// `authenticatorAttachment` in [options] are ignored.
  ///
  /// If a modal [register] or [authenticate] starts while this call is
  /// pending, this call completes with `conditionalCreateNotPerformed`.
  ///
  /// Throws [PasskeyException] if the request fails.
  static Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) async {
    return FlutterPasskeyServicePlatform.instance.registerConditionally(
      _unpadRegistration(options),
    );
  }

  /// Tells the credential manager that [credentialId] is unknown to the
  /// relying party [rpId], so it can hide the credential from the user.
  ///
  /// Fire-and-forget hint (WebAuthn Signal API). Success only means the
  /// request was well-formed, not that anything changed. Ids are base64url.
  ///
  /// Platform support: Android via Credential Manager (provider-dependent);
  /// iOS and macOS 26.0+; web where the browser exposes
  /// `PublicKeyCredential.signalUnknownCredential`. Elsewhere throws
  /// `PasskeyErrorType.platformNotSupported`.
  ///
  /// Throws [PasskeyException] if the input is invalid.
  static Future<void> signalUnknownCredential({
    required String rpId,
    required String credentialId,
  }) async {
    _validateSignalInputs(
      rpId: rpId,
      base64UrlFields: {'credentialId': credentialId},
    );
    return FlutterPasskeyServicePlatform.instance.signalUnknownCredential(
      rpId: rpId,
      credentialId: _unpad(credentialId),
    );
  }

  /// Tells the credential manager every credential that [rpId] still accepts
  /// for [userId]. Typical use: after the server drops a credential (for
  /// example during key rotation), pass every credential id the server still
  /// accepts. An empty list means the user has no passkeys left.
  ///
  /// Fire-and-forget hint (WebAuthn Signal API). Success only means the
  /// request was well-formed, not that anything changed. Ids are base64url.
  ///
  /// Platform support: Android via Credential Manager (provider-dependent);
  /// iOS and macOS 26.0+; web where the browser exposes
  /// `PublicKeyCredential.signalAllAcceptedCredentials`. Elsewhere throws
  /// `PasskeyErrorType.platformNotSupported`.
  ///
  /// Throws [PasskeyException] if the input is invalid.
  static Future<void> signalAllAcceptedCredentials({
    required String rpId,
    required String userId,
    required List<String> allAcceptedCredentialIds,
  }) async {
    _validateSignalInputs(
      rpId: rpId,
      base64UrlFields: {
        'userId': userId,
        for (var i = 0; i < allAcceptedCredentialIds.length; i++)
          'allAcceptedCredentialIds[$i]': allAcceptedCredentialIds[i],
      },
    );
    return FlutterPasskeyServicePlatform.instance.signalAllAcceptedCredentials(
      rpId: rpId,
      userId: _unpad(userId),
      allAcceptedCredentialIds: allAcceptedCredentialIds.map(_unpad).toList(),
    );
  }

  /// Tells the credential manager the current [name] and [displayName] of
  /// [userId] at [rpId], so it can update its account label.
  ///
  /// On Apple platforms only [name] is used; [displayName] is ignored.
  ///
  /// Fire-and-forget hint (WebAuthn Signal API). Success only means the
  /// request was well-formed, not that anything changed. [userId] is
  /// base64url. [name] and [displayName] are not validated.
  ///
  /// Platform support: Android via Credential Manager (provider-dependent);
  /// iOS and macOS 26.0+; web where the browser exposes
  /// `PublicKeyCredential.signalCurrentUserDetails`. Elsewhere throws
  /// `PasskeyErrorType.platformNotSupported`.
  ///
  /// Throws [PasskeyException] if the input is invalid.
  static Future<void> signalCurrentUserDetails({
    required String rpId,
    required String userId,
    required String name,
    required String displayName,
  }) async {
    _validateSignalInputs(rpId: rpId, base64UrlFields: {'userId': userId});
    return FlutterPasskeyServicePlatform.instance.signalCurrentUserDetails(
      rpId: rpId,
      userId: _unpad(userId),
      name: name,
      displayName: displayName,
    );
  }

  /// WebAuthn base64url is unpadded: strips trailing `=` only.
  static String _unpad(String value) => value.replaceFirst(RegExp(r'=+$'), '');

  /// Returns [options] with unpadded user and exclude-credential ids. Returns
  /// the same instance when nothing needs stripping; never mutates [options].
  static RegisterGenerateOptionData _unpadRegistration(
    RegisterGenerateOptionData options,
  ) {
    bool padded(String id) => _unpad(id) != id;
    if (!padded(options.user.id) &&
        !options.excludeCredentials.any((c) => padded(c.id))) {
      return options;
    }
    // encode()/decode() is shallow (nested objects are shared), so rebuild
    // the list and the entries whose ids change.
    final copy = RegisterGenerateOptionData.decode(options.encode());
    copy.user = RegisterGenerateOptionUser.decode(options.user.encode())
      ..id = _unpad(options.user.id);
    copy.excludeCredentials = [
      for (final c in options.excludeCredentials)
        RegisterGenerateOptionExcludeCredential.decode(c.encode())
          ..id = _unpad(c.id),
    ];
    return copy;
  }

  /// Returns [request] with unpadded allow-credential ids. Returns the same
  /// instance when nothing needs stripping; never mutates [request].
  static AuthGenerateOptionResponseData _unpadAuthentication(
    AuthGenerateOptionResponseData request,
  ) {
    if (!request.allowCredentials.any((c) => _unpad(c.id) != c.id)) {
      return request;
    }
    final copy = AuthGenerateOptionResponseData.decode(request.encode());
    copy.allowCredentials = [
      for (final c in request.allowCredentials)
        AuthGenerateOptionAllowCredential.decode(c.encode())..id = _unpad(c.id),
    ];
    return copy;
  }

  /// Validates Signal API inputs before they reach the platform.
  ///
  /// [base64UrlFields] maps each field name (also used as the exception
  /// `details`) to its value, which must be non-empty base64url.
  static void _validateSignalInputs({
    required String rpId,
    required Map<String, String> base64UrlFields,
  }) {
    if (rpId.isEmpty) {
      throw PasskeyException(
        errorType: PasskeyErrorType.invalidParameters,
        message: 'rpId must not be empty',
        details: 'rpId',
      );
    }
    final pattern = RegExp(r'^[A-Za-z0-9_-]+={0,2}$');
    for (final entry in base64UrlFields.entries) {
      var valid = pattern.hasMatch(entry.value);
      if (valid) {
        try {
          base64Url.decode(base64Url.normalize(entry.value));
        } on FormatException {
          valid = false;
        }
      }
      if (!valid) {
        throw PasskeyException(
          errorType: PasskeyErrorType.invalidFormat,
          message: '${entry.key} must be base64url',
          details: entry.key,
        );
      }
    }
  }

  /// Helper method to create registration options
  ///
  /// [hints] are WebAuthn hints such as `'security-key'`, `'client-device'`
  /// and `'hybrid'`. Omitted when null.
  ///
  /// [userId] must be the base64url encoding of the user handle bytes (WebAuthn `user.id`); it is decoded to bytes on every platform.
  /// Recommended KEK Derivation Flow:
  /// 1. Register a new passkey with [enablePrf] = true.
  /// 2. Check the [CreatePasskeyResponseData.clientExtensionResults] `prf.enabled` flag to verify PRF support.
  /// 3. Upon future authentications, construct a salt and pass it via PRF extension inputs.
  /// 4. Extract the derived base64 array as a symmetric Key Encryption Key (KEK) via [AuthPasskeyExtensionResult].
  static RegisterGenerateOptionData createRegistrationOptions({
    required String challenge,
    required String rpName,
    required String rpId,
    required String userId,
    required String username,
    String displayName = '',
    bool enablePrf = false,
    Map<String, String?>? prfEval,
    bool enableLargeBlob = false,
    int timeout = 60000,
    String attestation = 'none',
    List<RegisterGenerateOptionExcludeCredential> excludeCredentials = const [],
    String authenticatorAttachment = 'platform',
    String residentKey = 'preferred',
    bool requireResidentKey = false,
    String userVerification = 'required',
    List<String>? hints,
  }) {
    return RegisterGenerateOptionData(
      challenge: challenge,
      rp: RegisterGenerateOptionRp(name: rpName, id: rpId),
      user: RegisterGenerateOptionUser(
        id: userId,
        name: username,
        displayName: displayName.isEmpty ? username : displayName,
      ),
      pubKeyCredParams: [
        RegisterGenerateOptionPublicKeyParams(
          alg: -7,
          type: 'public-key',
        ), // ES256
        RegisterGenerateOptionPublicKeyParams(
          alg: -257,
          type: 'public-key',
        ), // RS256
      ],
      timeout: timeout,
      attestation: attestation,
      excludeCredentials: excludeCredentials,
      authenticatorSelection: RegisterGenerateOptionAuthenticatorSelection(
        residentKey: residentKey,
        userVerification: userVerification,
        requireResidentKey: requireResidentKey,
        authenticatorAttachment: authenticatorAttachment,
      ),
      extensions: RegisterGenerateOptionExtension(
        credProps: true,
        prf: enablePrf ? PrfExtensionInput(eval: prfEval) : null,
        largeBlob: enableLargeBlob
            ? LargeBlobExtensionRegistrationInput(support: 'preferred')
            : null,
      ),
      hints: hints,
    );
  }

  /// Helper method to create authentication options
  ///
  /// [allowedCredentialIds] is a shortcut that replaces [allowCredentials]. It
  /// sends no transport hints, so the platform may try any authenticator. To
  /// narrow the choice, pass [allowCredentials] with `transports`. On iOS and
  /// macOS a security key is offered only with [hints] or a `usb`, `nfc` or
  /// `ble` transport.
  ///
  /// [hints] are WebAuthn hints such as `'security-key'`, `'client-device'`
  /// and `'hybrid'`. Omitted when null.
  static AuthGenerateOptionResponseData createAuthenticationOptions({
    required String challenge,
    required String rpId,
    List<AuthGenerateOptionAllowCredential> allowCredentials = const [],
    List<String>? allowedCredentialIds,
    int timeout = 60000,
    String userVerification = 'required',
    Map<String, String?>? prfEval,
    bool? largeBlobRead,
    Uint8List? largeBlobWrite,
    bool? preferImmediatelyAvailableCredentials,
    List<String>? hints,
  }) {
    // Convert allowedCredentialIds to allowCredentials if provided
    final credentials =
        allowedCredentialIds
            ?.map(
              (id) =>
                  AuthGenerateOptionAllowCredential(id: id, type: 'public-key'),
            )
            .toList() ??
        allowCredentials;

    // Build PRF extension if requested
    PrfExtensionInput? prfInput;
    if (prfEval != null) {
      prfInput = PrfExtensionInput(eval: prfEval);
    }

    // Build largeBlob extension if requested
    LargeBlobExtensionAuthInput? largeBlobInput;
    if (largeBlobRead == true) {
      largeBlobInput = LargeBlobExtensionAuthInput(read: true);
    } else if (largeBlobWrite != null) {
      largeBlobInput = LargeBlobExtensionAuthInput(write: largeBlobWrite);
    }

    final hasExtensions = prfInput != null || largeBlobInput != null;

    return AuthGenerateOptionResponseData(
      rpId: rpId,
      challenge: challenge,
      allowCredentials: credentials,
      timeout: timeout,
      userVerification: userVerification,
      extensions: hasExtensions
          ? AuthGenerateOptionExtension(
              prf: prfInput,
              largeBlob: largeBlobInput,
            )
          : null,
      preferImmediatelyAvailableCredentials:
          preferImmediatelyAvailableCredentials,
      hints: hints,
    );
  }

  /// Creates [RegisterGenerateOptionData] from JSON
  ///
  /// This is useful when receiving registration options from your server.
  /// The JSON should match the WebAuthn PublicKeyCredentialCreationOptions format.
  ///
  /// Example:
  /// ```dart
  /// final json = {
  ///   "challenge": "base64url-challenge",
  ///   "rp": {"name": "My App", "id": "example.com"},
  ///   "user": {"id": "dXNlci0xMjM", "name": "user@example.com", "displayName": "John Doe"},
  ///   "pubKeyCredParams": [{"alg": -7, "type": "public-key"}],
  ///   "timeout": 60000,
  ///   "attestation": "none"
  /// };
  /// final options = FlutterPasskeyService.createRegistrationOptionsFromJson(json);
  /// ```
  static RegisterGenerateOptionData createRegistrationOptionsFromJson(
    Map<String, dynamic> json,
  ) {
    return RegisterGenerateOptionData(
      challenge: json['challenge'] as String,
      rp: RegisterGenerateOptionRp(
        name: json['rp']['name'] as String,
        id: json['rp']['id'] as String,
      ),
      user: RegisterGenerateOptionUser(
        id: json['user']['id'] as String,
        name: json['user']['name'] as String,
        displayName: json['user']['displayName'] as String? ?? '',
      ),
      pubKeyCredParams:
          (json['pubKeyCredParams'] as List<dynamic>?)
              ?.map(
                (param) => RegisterGenerateOptionPublicKeyParams(
                  alg: param['alg'] as int,
                  type: param['type'] as String,
                ),
              )
              .toList() ??
          [
            RegisterGenerateOptionPublicKeyParams(
              alg: -7,
              type: 'public-key',
            ), // ES256
            RegisterGenerateOptionPublicKeyParams(
              alg: -257,
              type: 'public-key',
            ), // RS256
          ],
      timeout: json['timeout'] as int?,
      attestation: json['attestation'] as String? ?? 'none',
      excludeCredentials:
          (json['excludeCredentials'] as List<dynamic>?)
              ?.map(
                (cred) => RegisterGenerateOptionExcludeCredential(
                  id: cred['id'] as String,
                  type: cred['type'] as String? ?? 'public-key',
                  transports: (cred['transports'] as List<dynamic>?)
                      ?.cast<String>(),
                ),
              )
              .toList() ??
          [],
      authenticatorSelection: _parseAuthenticatorSelection(
        json['authenticatorSelection'] as Map<String, dynamic>?,
      ),
      extensions: RegisterGenerateOptionExtension(
        credProps: json['extensions']?['credProps'] as bool? ?? true,
        prf: _parsePrfExtensionInput(json['extensions']?['prf']),
        largeBlob: _parseLargeBlobRegistrationInput(
          json['extensions']?['largeBlob'],
        ),
      ),
      hints: (json['hints'] as List<dynamic>?)?.cast<String>(),
      attestationFormats: (json['attestationFormats'] as List<dynamic>?)
          ?.cast<String>(),
    );
  }

  /// Creates [AuthGenerateOptionResponseData] from JSON
  ///
  /// This is useful when receiving authentication options from your server.
  /// The JSON should match the WebAuthn PublicKeyCredentialRequestOptions format.
  ///
  /// Example:
  /// ```dart
  /// final json = {
  ///   "challenge": "base64url-challenge",
  ///   "rpId": "example.com",
  ///   "allowCredentials": [
  ///     {"id": "credential-id", "type": "public-key", "transports": ["internal"]}
  ///   ],
  ///   "timeout": 60000,
  ///   "userVerification": "required"
  /// };
  /// final options = FlutterPasskeyService.createAuthenticationOptionsFromJson(json);
  /// ```
  static AuthGenerateOptionResponseData createAuthenticationOptionsFromJson(
    Map<String, dynamic> json,
  ) {
    return AuthGenerateOptionResponseData(
      rpId: json['rpId'] as String,
      challenge: json['challenge'] as String,
      allowCredentials:
          (json['allowCredentials'] as List<dynamic>?)
              ?.map(
                (cred) => AuthGenerateOptionAllowCredential(
                  id: cred['id'] as String,
                  type: cred['type'] as String? ?? 'public-key',
                  transports: (cred['transports'] as List<dynamic>?)
                      ?.cast<String>(),
                ),
              )
              .toList() ??
          [],
      timeout: json['timeout'] as int?,
      userVerification: json['userVerification'] as String?,
      hints: (json['hints'] as List<dynamic>?)?.cast<String>(),
      extensions: json['extensions'] != null
          ? AuthGenerateOptionExtension(
              appid: json['extensions']['appid'] as String?,
              prf: _parsePrfExtensionInput(json['extensions']['prf']),
              largeBlob: _parseLargeBlobAuthInput(
                json['extensions']['largeBlob'],
              ),
            )
          : null,
      preferImmediatelyAvailableCredentials:
          json['preferImmediatelyAvailableCredentials'] as bool?,
    );
  }

  /// Creates [RegisterGenerateOptionData] from JSON string
  ///
  /// Convenience method that parses JSON string and calls [createRegistrationOptionsFromJson]
  static RegisterGenerateOptionData createRegistrationOptionsFromJsonString(
    String jsonString,
  ) {
    final json = jsonDecode(jsonString) as Map<String, dynamic>;
    return createRegistrationOptionsFromJson(json);
  }

  /// Creates [AuthGenerateOptionResponseData] from JSON string
  ///
  /// Convenience method that parses JSON string and calls [createAuthenticationOptionsFromJson]
  static AuthGenerateOptionResponseData
  createAuthenticationOptionsFromJsonString(String jsonString) {
    final json = jsonDecode(jsonString) as Map<String, dynamic>;
    return createAuthenticationOptionsFromJson(json);
  }

  /// Returns null when the server sent no authenticatorSelection; otherwise passes
  /// through exactly the fields present (no injected defaults).
  static RegisterGenerateOptionAuthenticatorSelection?
  _parseAuthenticatorSelection(Map<String, dynamic>? json) {
    if (json == null) return null;
    return RegisterGenerateOptionAuthenticatorSelection(
      residentKey: json['residentKey'] as String?,
      userVerification: json['userVerification'] as String?,
      requireResidentKey: json['requireResidentKey'] as bool?,
      authenticatorAttachment: json['authenticatorAttachment'] as String?,
    );
  }

  /// Helper method to parse PRF extension input from JSON
  static PrfExtensionInput? _parsePrfExtensionInput(dynamic prfJson) {
    if (prfJson == null) return null;
    if (prfJson is Map) {
      final evalJson = prfJson['eval'] as Map?;
      if (evalJson != null) {
        return PrfExtensionInput(
          eval: evalJson.map(
            (key, value) => MapEntry(key.toString(), value?.toString()),
          ),
        );
      }
      return PrfExtensionInput(); // Empty PRF for credential creation enablement tests
    }
    return null;
  }

  /// Helper method to parse largeBlob registration input from JSON
  static LargeBlobExtensionRegistrationInput? _parseLargeBlobRegistrationInput(
    dynamic json,
  ) {
    if (json == null) return null;
    if (json is Map) {
      return LargeBlobExtensionRegistrationInput(
        support: json['support'] as String? ?? 'preferred',
      );
    }
    return null;
  }

  /// Helper method to parse largeBlob auth input from JSON
  static LargeBlobExtensionAuthInput? _parseLargeBlobAuthInput(dynamic json) {
    if (json == null) return null;
    if (json is Map) {
      if (json['read'] == true && json['write'] != null) {
        throw ArgumentError('largeBlob read and write are mutually exclusive');
      }
      return LargeBlobExtensionAuthInput(
        read: json['read'] as bool?,
        write: json['write'] is String
            ? base64Url.decode(base64Url.normalize(json['write'] as String))
            : json['write'] as Uint8List?,
      );
    }
    return null;
  }
}

/// Extension methods for convenient JSON serialization
extension RegisterGenerateOptionDataExtension on RegisterGenerateOptionData {
  /// Converts [RegisterGenerateOptionData] to JSON Map
  ///
  /// Useful for debugging or sending to server for verification
  Map<String, dynamic> toJson() {
    return {
      'challenge': challenge,
      'rp': {'name': rp.name, 'id': rp.id},
      'user': {
        'id': user.id,
        'name': user.name,
        'displayName': user.displayName,
      },
      'pubKeyCredParams': pubKeyCredParams
          .map((param) => {'alg': param.alg, 'type': param.type})
          .toList(),
      if (timeout != null) 'timeout': timeout,
      'attestation': attestation,
      'excludeCredentials': excludeCredentials
          .map(
            (cred) => {
              'id': cred.id,
              'type': cred.type,
              if (cred.transports != null) 'transports': cred.transports,
            },
          )
          .toList(),
      if (authenticatorSelection != null)
        'authenticatorSelection': {
          if (authenticatorSelection!.residentKey != null)
            'residentKey': authenticatorSelection!.residentKey,
          if (authenticatorSelection!.userVerification != null)
            'userVerification': authenticatorSelection!.userVerification,
          if (authenticatorSelection!.requireResidentKey != null)
            'requireResidentKey': authenticatorSelection!.requireResidentKey,
          if (authenticatorSelection!.authenticatorAttachment != null)
            'authenticatorAttachment':
                authenticatorSelection!.authenticatorAttachment,
        },
      'extensions': {
        'credProps': extensions.credProps,
        if (extensions.prf != null && extensions.prf!.eval != null)
          'prf': {'eval': extensions.prf!.eval},
        if (extensions.prf != null && extensions.prf!.eval == null)
          'prf': {}, // Enable PRF on creation
        if (extensions.largeBlob != null)
          'largeBlob': {
            if (extensions.largeBlob!.support != null)
              'support': extensions.largeBlob!.support,
          },
      },
      if (hints != null) 'hints': hints,
      if (attestationFormats != null) 'attestationFormats': attestationFormats,
    };
  }

  /// Converts [RegisterGenerateOptionData] to JSON string
  String toJsonString() => jsonEncode(toJson());
}

/// Extension methods for convenient JSON serialization
extension AuthGenerateOptionResponseDataExtension
    on AuthGenerateOptionResponseData {
  /// Converts [AuthGenerateOptionResponseData] to JSON Map
  ///
  /// Useful for debugging or sending to server for verification
  Map<String, dynamic> toJson() {
    return {
      'rpId': rpId,
      'challenge': challenge,
      'allowCredentials': allowCredentials
          .map(
            (cred) => {
              'id': cred.id,
              'type': cred.type,
              if (cred.transports != null) 'transports': cred.transports,
            },
          )
          .toList(),
      if (timeout != null) 'timeout': timeout,
      if (userVerification != null) 'userVerification': userVerification,
      if (hints != null) 'hints': hints,
      if (extensions != null)
        'extensions': {
          if (extensions!.appid != null) 'appid': extensions!.appid,
          if (extensions!.prf != null && extensions!.prf!.eval != null)
            'prf': {'eval': extensions!.prf!.eval},
          if (extensions!.prf != null && extensions!.prf!.eval == null)
            'prf': {},
          if (extensions!.largeBlob != null)
            'largeBlob': {
              if (extensions!.largeBlob!.read != null)
                'read': extensions!.largeBlob!.read,
              if (extensions!.largeBlob!.write != null)
                'write': base64Url.encode(extensions!.largeBlob!.write!),
            },
        },
      if (preferImmediatelyAvailableCredentials != null)
        'preferImmediatelyAvailableCredentials':
            preferImmediatelyAvailableCredentials,
    };
  }

  /// Converts [AuthGenerateOptionResponseData] to JSON string
  String toJsonString() => jsonEncode(toJson());
}
