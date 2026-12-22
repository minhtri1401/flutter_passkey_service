// ignore: depend_on_referenced_packages
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/pigeons/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/com/example/flutter_passkey_service/Messages.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.example.flutter_passkey_service',
    ),
    swiftOut:
        'darwin/flutter_passkey_service/Sources/flutter_passkey_service/Messages.swift',
    dartPackageName: 'flutter_passkey_service',
  ),
)
/// Represents a standardized passkey exception that can be thrown across platforms
class PasskeyException {
  PasskeyException({
    required this.errorType,
    required this.message,
    required this.details,
  });

  /// Error type identifying the specific type of error
  PasskeyErrorType errorType;

  /// Error message describing what went wrong
  String message;

  /// Optional additional details about the error
  String details;
}

/// Predefined error types for consistent error handling across platforms
enum PasskeyErrorType {
  // Input validation errors
  /// A parameter is missing or not accepted.
  invalidParameters,

  /// A required field is missing. Reserved, not raised.
  missingRequiredField,

  /// A value could not be decoded or has the wrong format.
  invalidFormat,

  /// The challenge is not valid base64url.
  decodingChallenge,

  // User interaction errors
  /// The user dismissed or cancelled the request.
  userCancelled,

  /// The request timed out waiting for the user.
  userTimeout,

  /// The user opted out of passkeys in the provider.
  userOptedOut,

  // Permission and security errors
  /// The app lacks a permission the request needs.
  insufficientPermissions,

  /// The request was rejected for security reasons, such as a wrong `rpId`.
  securityViolation,

  /// The provider did not allow the request.
  notAllowed,

  /// The app is not associated with the `rpId` domain.
  domainNotAssociated,

  // Credential and authentication errors
  /// There is no passkey or password to sign in with.
  noCredentialsAvailable,

  /// The credential was not found.
  credentialNotFound,

  /// The credential is not valid. Reserved, not raised.
  invalidCredential,

  /// The credential already exists. Reserved, not raised; see [excludeCredentialsMatch].
  credentialAlreadyExists,

  /// The platform returned an incomplete or unreadable response.
  invalidResponse,

  /// The request was not handled or could not be shown.
  notHandled,

  /// The authorization request failed.
  failed,

  // Platform and system errors
  /// This platform or OS version does not have the feature.
  platformNotSupported,

  /// This request was rejected, for example while another one is in progress.
  operationNotSupported,

  /// A system condition stopped the request.
  systemError,

  /// A network failure stopped the request.
  networkError,

  // DOM and WebAuthn specific errors
  /// Another WebAuthn DOM error on Android.
  domError,

  /// Another WebAuthn error on web.
  webauthnError,

  /// Attestation failed. Reserved, not raised.
  attestationError,

  /// A credential in `excludeCredentials` already exists.
  excludeCredentialsMatch,

  // iOS specific errors
  /// iOS and macOS returned a credential type that was not requested.
  unexpectedAuthorizationResponse,

  /// An unclassified system error on iOS or macOS.
  wkErrorDomain,

  // Unknown and unexpected errors
  /// The platform reported an unknown error.
  unknownError,

  /// An unexpected exception on Android.
  unexpectedError,

  // Conditional (opportunistic) create
  /// A conditional (opportunistic) create finished without creating a passkey
  /// and without showing any UI. Callers should ignore it.
  ///
  /// Must stay the last case: Pigeon encodes enums by index.
  conditionalCreateNotPerformed,
}

/// Client capabilities, mirroring WebAuthn `getClientCapabilities()`.
///
/// `null` means unknown, the same as a missing key in WebAuthn
/// `getClientCapabilities()`.
class ClientCapabilities {
  ClientCapabilities({
    this.passkeyPlatformAuthenticator,
    this.securityKey,
    this.hybridTransport,
    this.conditionalCreate,
    this.conditionalGet,
    this.prf,
    this.largeBlob,
    this.signalUnknownCredential,
    this.signalAllAcceptedCredentials,
    this.signalCurrentUserDetails,
    this.passwordSignIn,
    this.passwordSave,
  });

  /// Platform authenticator (passkey) is available
  bool? passkeyPlatformAuthenticator;

  /// Roaming security keys are supported
  bool? securityKey;

  /// Hybrid (cross-device) transport is supported
  bool? hybridTransport;

  /// Conditional (opportunistic) create is supported
  bool? conditionalCreate;

  /// Conditional get (autofill) is supported
  bool? conditionalGet;

  /// PRF extension is supported
  bool? prf;

  /// LargeBlob extension is supported
  bool? largeBlob;

  /// Signal API for unknown credentials is supported
  bool? signalUnknownCredential;

  /// Signal API for all accepted credentials is supported
  bool? signalAllAcceptedCredentials;

  /// Signal API for current user details is supported
  bool? signalCurrentUserDetails;

  /// Password sign-in is supported
  bool? passwordSignIn;

  /// Password saving is supported
  bool? passwordSave;
}

/// Represents the response data for authentication generation options
class AuthGenerateOptionResponseData {
  AuthGenerateOptionResponseData({
    required this.rpId,
    required this.challenge,
    required this.allowCredentials,
    this.timeout,
    this.userVerification,
    this.hints,
    this.extensions,
    this.preferImmediatelyAvailableCredentials,
  });

  /// The relying party identifier
  String rpId;

  /// The challenge string
  String challenge;

  /// List of allowed credentials
  List<AuthGenerateOptionAllowCredential> allowCredentials;

  /// Timeout value in milliseconds (null = platform default)
  int? timeout;

  /// User verification requirement: "required", "preferred", "discouraged" (null = platform default)
  String? userVerification;

  /// Hints for the authenticator
  List<String?>? hints;

  /// Extensions for authentication
  AuthGenerateOptionExtension? extensions;

  /// Prefer credentials immediately available on-device (no QR/remote prompts)
  bool? preferImmediatelyAvailableCredentials;
}

/// Represents extensions for authentication options
class AuthGenerateOptionExtension {
  AuthGenerateOptionExtension({this.appid, this.prf, this.largeBlob});

  /// AppID extension input: the FIDO U2F AppID URL (a string, per WebAuthn).
  String? appid;

  /// PRF extension input parameters
  PrfExtensionInput? prf;

  /// LargeBlob extension input for authentication
  LargeBlobExtensionAuthInput? largeBlob;
}

/// Represents an allowed credential for authentication
class AuthGenerateOptionAllowCredential {
  AuthGenerateOptionAllowCredential({
    required this.id,
    required this.type,
    this.transports,
  });

  /// The credential identifier
  String id;

  /// The credential type
  String type;

  /// List of transport methods (null = unspecified)
  List<String>? transports;
}

/// Represents the response data for authentication verification
class AuthVerifyResponse {
  AuthVerifyResponse({
    this.verified = false,
    this.accessToken = '',
    this.user,
    required this.refreshToken,
  });

  /// Whether the authentication was verified
  bool verified;

  /// Access token for authenticated session
  String accessToken;

  /// User information (optional)
  User? user;

  /// Refresh token for session renewal
  String refreshToken;
}

/// Represents user information
class User {
  User({this.id = '', this.username = '', this.phone, this.email});

  /// User identifier
  String id;

  /// Username
  String username;

  /// Phone number (optional)
  String? phone;

  /// Email address (optional)
  String? email;
}

/// Represents the response data for creating a passkey
class CreatePasskeyResponseData {
  CreatePasskeyResponseData({
    required this.rawId,
    this.authenticatorAttachment,
    required this.type,
    required this.id,
    required this.response,
    required this.clientExtensionResults,
    this.username = 'username',
  });

  /// Raw identifier
  String rawId;

  /// Authenticator attachment type
  String? authenticatorAttachment;

  /// Type of credential
  String type;

  /// Credential identifier
  String id;

  /// Response data from passkey creation
  CreatePasskeyResponse response;

  /// Client extension results
  CreatePasskeyExtension clientExtensionResults;

  /// Username associated with the passkey
  String username;
}

/// Represents the response from passkey creation
class CreatePasskeyResponse {
  CreatePasskeyResponse({
    required this.clientDataJSON,
    required this.attestationObject,
    this.transports,
    this.authenticatorData,
    this.publicKeyAlgorithm,
    this.publicKey,
  });

  /// Client data JSON
  String clientDataJSON;

  /// Attestation object
  String attestationObject;

  /// List of transport methods
  List<String?>? transports;

  /// Authenticator data
  String? authenticatorData;

  /// Public key algorithm identifier
  int? publicKeyAlgorithm;

  /// Public key
  String? publicKey;
}

/// Represents client extension results for passkey creation
class CreatePasskeyExtension {
  CreatePasskeyExtension({this.credProps, this.prf, this.largeBlob});

  /// Credential properties extension (optional)
  CreatePasskeyExtensionProps? credProps;

  /// PRF extension (optional)
  PrfExtensionOutput? prf;

  /// LargeBlob extension output for registration
  LargeBlobExtensionRegistrationOutput? largeBlob;
}

/// Represents credential properties extension
class CreatePasskeyExtensionProps {
  CreatePasskeyExtensionProps({required this.rk});

  /// Resident key flag
  bool rk;
}

/// Represents the response data for passkey authentication
class GetPasskeyAuthenticationResponseData {
  GetPasskeyAuthenticationResponseData({
    this.authenticatorAttachment,
    required this.id,
    required this.rawId,
    required this.response,
    required this.type,
    this.clientExtensionResults,
    this.username = 'username',
  });

  /// Authenticator attachment type
  String? authenticatorAttachment;

  /// Credential identifier
  String id;

  /// Raw identifier
  String rawId;

  /// Authentication response data
  GetPasskeyAuthenticationResponse response;

  /// Type of credential
  String type;

  /// Client extension results
  AuthPasskeyExtensionResult? clientExtensionResults;

  /// Username associated with the passkey
  String username;
}

/// Represents client extension results for passkey authentication
class AuthPasskeyExtensionResult {
  AuthPasskeyExtensionResult({this.appid, this.prf, this.largeBlob});

  /// AppID extension result
  bool? appid;

  /// PRF extension output results
  PrfExtensionOutput? prf;

  /// LargeBlob extension output for authentication
  LargeBlobExtensionAuthOutput? largeBlob;
}

/// Represents the authentication response from passkey
class GetPasskeyAuthenticationResponse {
  GetPasskeyAuthenticationResponse({
    required this.clientDataJSON,
    required this.authenticatorData,
    required this.signature,
    this.userHandle,
  });

  /// Client data JSON
  String clientDataJSON;

  /// Authenticator data
  String authenticatorData;

  /// Digital signature
  String signature;

  /// User handle (optional)
  String? userHandle;
}

/// A username/password pair returned by the credential manager.
class PasswordCredentialData {
  PasswordCredentialData({required this.username, required this.password});

  /// Account username
  String username;

  /// Account password
  String password;
}

/// Result of a combined sign-in request. Flat on purpose: exactly one of
/// [passkey] or [password] is non-null on success.
class SignInResponse {
  SignInResponse({this.passkey, this.password});

  /// Set when the user picked a passkey
  GetPasskeyAuthenticationResponseData? passkey;

  /// Set when the user picked a saved password
  PasswordCredentialData? password;
}

/// Request to save a password credential.
class SavePasswordRequest {
  SavePasswordRequest({
    required this.username,
    required this.password,
    required this.domain,
    this.title,
  });

  /// Account username
  String username;

  /// Account password
  String password;

  /// Domain the credential belongs to
  String domain;

  /// Optional display title for the credential
  String? title;
}

/// Represents the data for generating registration options
class RegisterGenerateOptionData {
  RegisterGenerateOptionData({
    required this.challenge,
    required this.rp,
    required this.user,
    required this.pubKeyCredParams,
    this.timeout,
    required this.attestation,
    required this.excludeCredentials,
    this.authenticatorSelection,
    required this.extensions,
    this.hints,
    this.attestationFormats,
  });

  /// Challenge string
  String challenge;

  /// Relying party information
  RegisterGenerateOptionRp rp;

  /// User information
  RegisterGenerateOptionUser user;

  /// Public key credential parameters
  List<RegisterGenerateOptionPublicKeyParams> pubKeyCredParams;

  /// Timeout value in milliseconds (null = platform default)
  int? timeout;

  /// Attestation preference
  String attestation;

  /// Credentials to exclude from registration
  List<RegisterGenerateOptionExcludeCredential> excludeCredentials;

  /// Authenticator selection criteria (null = platform defaults)
  RegisterGenerateOptionAuthenticatorSelection? authenticatorSelection;

  /// Extensions for registration
  RegisterGenerateOptionExtension extensions;

  /// Hints for the authenticator
  List<String?>? hints;

  /// Attestation formats
  List<String?>? attestationFormats;
}

/// Represents a credential to exclude from registration
class RegisterGenerateOptionExcludeCredential {
  RegisterGenerateOptionExcludeCredential({
    required this.id,
    required this.type,
    this.transports,
  });

  /// Credential identifier
  String id;

  /// Credential type
  String type;

  /// List of transport methods (null = unspecified)
  List<String>? transports;
}

/// Represents relying party information for registration
class RegisterGenerateOptionRp {
  RegisterGenerateOptionRp({required this.name, required this.id});

  /// Relying party name
  String name;

  /// Relying party identifier
  String id;
}

/// Represents user information for registration
class RegisterGenerateOptionUser {
  RegisterGenerateOptionUser({
    required this.id,
    required this.name,
    this.displayName = '',
  });

  /// User identifier
  String id;

  /// User name
  String name;

  /// Display name (defaults to empty string)
  String displayName;
}

/// Represents public key credential parameters
class RegisterGenerateOptionPublicKeyParams {
  RegisterGenerateOptionPublicKeyParams({
    required this.alg,
    required this.type,
  });

  /// Algorithm identifier
  int alg;

  /// Credential type
  String type;
}

/// Represents authenticator selection criteria
class RegisterGenerateOptionAuthenticatorSelection {
  RegisterGenerateOptionAuthenticatorSelection({
    this.residentKey,
    this.userVerification,
    this.requireResidentKey,
    this.authenticatorAttachment,
  });

  /// Resident key requirement: "required", "preferred", "discouraged"
  String? residentKey;

  /// User verification requirement: "required", "preferred", "discouraged"
  String? userVerification;

  /// Whether resident key is required (WebAuthn L1 compatibility)
  bool? requireResidentKey;

  /// Authenticator attachment preference: "platform" or "cross-platform"
  String? authenticatorAttachment;
}

/// Represents extensions for registration
class RegisterGenerateOptionExtension {
  RegisterGenerateOptionExtension({
    required this.credProps,
    this.prf,
    this.largeBlob,
  });

  /// Credential properties extension
  bool credProps;

  /// PRF extension input parameters
  PrfExtensionInput? prf;

  /// LargeBlob extension input for registration
  LargeBlobExtensionRegistrationInput? largeBlob;
}

/// Represents the response data for registration verification
class RegisterVerifyResponse {
  RegisterVerifyResponse({
    required this.verified,
    this.accessToken = '',
    required this.user,
    required this.refreshToken,
  });

  /// Whether the registration was verified
  bool verified;

  /// Access token for authenticated session
  String accessToken;

  /// User information
  User user;

  /// Refresh token for session renewal
  String refreshToken;
}

/// Host API for passkey operations from Flutter to native platforms
@HostApi()
abstract class PasskeyHostApi {
  /// Registers a new passkey credential
  @async
  CreatePasskeyResponseData register(RegisterGenerateOptionData options);

  /// Authenticates with an existing passkey
  @async
  GetPasskeyAuthenticationResponseData authenticate(
    AuthGenerateOptionResponseData request,
  );

  /// Returns the client capabilities (synchronous)
  ClientCapabilities getClientCapabilities();

  /// Registers a passkey conditionally (opportunistic create, no UI)
  @async
  CreatePasskeyResponseData registerConditionally(
    RegisterGenerateOptionData options,
  );

  /// Tells the credential manager that [credentialId] is unknown to the relying
  /// party (Signal API). Fire-and-forget hint: success only means the request
  /// was well-formed. Ids are base64url.
  @async
  void signalUnknownCredential(String rpId, String credentialId);

  /// Tells the credential manager which credentials the relying party still
  /// accepts for [userId] (Signal API). Fire-and-forget hint: success only
  /// means the request was well-formed. Ids are base64url.
  @async
  void signalAllAcceptedCredentials(
    String rpId,
    String userId,
    List<String> allAcceptedCredentialIds,
  );

  /// Tells the credential manager the current name and display name of
  /// [userId] (Signal API). Fire-and-forget hint: success only means the
  /// request was well-formed. Ids are base64url.
  @async
  void signalCurrentUserDetails(
    String rpId,
    String userId,
    String name,
    String displayName,
  );

  /// Shows the credential picker for a passkey and/or a saved password. Pass
  /// [passkey] options to offer passkeys, and [password] true to offer saved
  /// passwords. Exactly one of the response fields is set on success.
  @async
  SignInResponse signIn(AuthGenerateOptionResponseData? passkey, bool password);

  /// Saves a password credential to the platform credential manager.
  @async
  void savePassword(SavePasswordRequest request);
}

/// WebAuthn PRF Extension Input payload
/// The WebAuthn specification stipulates eval dictionaries contain `first` (and optionally `second`)
/// salt strings. The underlying platform APIs (like Android Credential Manager) expect these Strings
/// to be Base64URL-encoded representations of a 32-byte ArrayBuffer.
class PrfExtensionInput {
  PrfExtensionInput({this.eval});

  /// The dictionary structure containing salts ('first' and optionally 'second')
  Map<String?, String?>? eval;
}

/// Represents PRF extension output results
class PrfExtensionOutput {
  PrfExtensionOutput({this.enabled, this.results});

  /// Whether PRF is enabled for this credential
  bool? enabled;

  /// The dictionary structure containing derived salts ('first' and optionally 'second')
  Map<String?, String?>? results;
}

/// LargeBlob extension input for registration
/// Indicates whether the authenticator should support largeBlob storage
class LargeBlobExtensionRegistrationInput {
  LargeBlobExtensionRegistrationInput({this.support});

  /// Support preference: "preferred" or "required"
  String? support;
}

/// LargeBlob extension output for registration
/// Indicates whether the authenticator supports largeBlob storage
class LargeBlobExtensionRegistrationOutput {
  LargeBlobExtensionRegistrationOutput({this.supported});

  /// Whether the authenticator supports largeBlob
  bool? supported;
}

/// LargeBlob extension input for authentication
/// Supports reading or writing blob data (mutually exclusive per WebAuthn spec)
class LargeBlobExtensionAuthInput {
  LargeBlobExtensionAuthInput({this.read, this.write});

  /// Set to true to read the stored blob
  bool? read;

  /// Data to write to the blob
  Uint8List? write;
}

/// LargeBlob extension output for authentication
/// Contains the read blob data or write success status
class LargeBlobExtensionAuthOutput {
  LargeBlobExtensionAuthOutput({this.blob, this.written});

  /// The retrieved blob data (when read was requested)
  Uint8List? blob;

  /// Whether the write operation succeeded (when write was requested)
  bool? written;
}
