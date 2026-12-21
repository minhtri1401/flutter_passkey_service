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
  ) async {
    try {
      return await _hostApi.register(options);
    } catch (e) {
      if (e is PlatformException && e.details is PasskeyException) {
        throw e.details as PasskeyException;
      }
      rethrow;
    }
  }

  @override
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) async {
    try {
      return await _hostApi.authenticate(request);
    } catch (e) {
      if (e is PlatformException && e.details is PasskeyException) {
        throw e.details as PasskeyException;
      }
      rethrow;
    }
  }
}
