import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'flutter_passkey_service_platform_interface.dart';
import 'pigeons/messages.g.dart';

/// An implementation of [FlutterPasskeyServicePlatform] that uses method channels.
class MethodChannelFlutterPasskeyService extends FlutterPasskeyServicePlatform {
  /// Creates the method-channel implementation. [hostApi] can be injected
  /// for tests; it defaults to a real [PasskeyHostApi].
  MethodChannelFlutterPasskeyService({
    @visibleForTesting PasskeyHostApi? hostApi,
  }) : _hostApi = hostApi ?? PasskeyHostApi();

  final PasskeyHostApi _hostApi;

  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('flutter_passkey_service');

  @override
  Future<String?> getPlatformVersion() async {
    final version = await methodChannel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version;
  }

  @override
  Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) => _unwrapPasskeyException(() => _hostApi.register(options));

  @override
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) => _unwrapPasskeyException(() => _hostApi.authenticate(request));

  @override
  Future<ClientCapabilities> getClientCapabilities() =>
      _unwrapPasskeyException(() => _hostApi.getClientCapabilities());

  @override
  Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) => _unwrapPasskeyException(() => _hostApi.registerConditionally(options));

  @override
  Future<void> signalUnknownCredential({
    required String rpId,
    required String credentialId,
  }) => _unwrapPasskeyException(
    () => _hostApi.signalUnknownCredential(rpId, credentialId),
  );

  @override
  Future<void> signalAllAcceptedCredentials({
    required String rpId,
    required String userId,
    required List<String> allAcceptedCredentialIds,
  }) => _unwrapPasskeyException(
    () => _hostApi.signalAllAcceptedCredentials(
      rpId,
      userId,
      allAcceptedCredentialIds,
    ),
  );

  @override
  Future<void> signalCurrentUserDetails({
    required String rpId,
    required String userId,
    required String name,
    required String displayName,
  }) => _unwrapPasskeyException(
    () => _hostApi.signalCurrentUserDetails(rpId, userId, name, displayName),
  );

  @override
  Future<SignInResponse> signIn({
    AuthGenerateOptionResponseData? passkey,
    required bool password,
  }) => _unwrapPasskeyException(() => _hostApi.signIn(passkey, password));

  @override
  Future<void> savePassword(SavePasswordRequest request) =>
      _unwrapPasskeyException(() => _hostApi.savePassword(request));

  /// Runs [call] and converts a `PlatformException` whose details carry a
  /// [PasskeyException] into that exception. Other errors pass through.
  Future<T> _unwrapPasskeyException<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (e) {
      if (e is PlatformException && e.details is PasskeyException) {
        throw e.details as PasskeyException;
      }
      rethrow;
    }
  }
}
