import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'flutter_passkey_service_method_channel.dart';
import 'pigeons/messages.g.dart';

/// The interface each platform implementation of the plugin extends.
abstract class FlutterPasskeyServicePlatform extends PlatformInterface {
  /// Constructs a FlutterPasskeyServicePlatform.
  FlutterPasskeyServicePlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterPasskeyServicePlatform _instance =
      MethodChannelFlutterPasskeyService();

  /// The default instance of [FlutterPasskeyServicePlatform] to use.
  ///
  /// Defaults to [MethodChannelFlutterPasskeyService].
  static FlutterPasskeyServicePlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [FlutterPasskeyServicePlatform] when
  /// they register themselves.
  static set instance(FlutterPasskeyServicePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Returns a string that describes the platform version.
  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }

  /// Registers a new passkey.
  Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) {
    throw UnimplementedError('register() has not been implemented.');
  }

  /// Authenticates with an existing passkey.
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) {
    throw UnimplementedError('authenticate() has not been implemented.');
  }

  /// Reports client-side passkey capabilities (best effort, no UI).
  Future<ClientCapabilities> getClientCapabilities() {
    throw UnimplementedError(
      'getClientCapabilities() has not been implemented.',
    );
  }

  /// Opportunistically creates a passkey without UI (conditional create).
  Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) {
    throw UnimplementedError(
      'registerConditionally() has not been implemented.',
    );
  }

  /// Signals that [credentialId] is unknown to the relying party [rpId], so
  /// the credential manager can hide it. Fire-and-forget hint: success only
  /// means the request was well-formed. Ids are base64url.
  Future<void> signalUnknownCredential({
    required String rpId,
    required String credentialId,
  }) {
    throw UnimplementedError(
      'signalUnknownCredential() has not been implemented.',
    );
  }

  /// Signals the full list of credentials the relying party [rpId] still
  /// accepts for [userId]. Fire-and-forget hint: success only means the
  /// request was well-formed. Ids are base64url.
  Future<void> signalAllAcceptedCredentials({
    required String rpId,
    required String userId,
    required List<String> allAcceptedCredentialIds,
  }) {
    throw UnimplementedError(
      'signalAllAcceptedCredentials() has not been implemented.',
    );
  }

  /// Signals the current [name] and [displayName] of [userId] at the relying
  /// party [rpId]. Fire-and-forget hint: success only means the request was
  /// well-formed. Ids are base64url.
  Future<void> signalCurrentUserDetails({
    required String rpId,
    required String userId,
    required String name,
    required String displayName,
  }) {
    throw UnimplementedError(
      'signalCurrentUserDetails() has not been implemented.',
    );
  }

  /// Shows the credential picker for a passkey ([passkey] options) and/or a
  /// saved password ([password] true). Exactly one field of the response is
  /// set on success.
  Future<SignInResponse> signIn({
    AuthGenerateOptionResponseData? passkey,
    required bool password,
  }) {
    throw UnimplementedError('signIn() has not been implemented.');
  }

  /// Saves a password credential to the platform credential manager.
  Future<void> savePassword(SavePasswordRequest request) {
    throw UnimplementedError('savePassword() has not been implemented.');
  }
}
