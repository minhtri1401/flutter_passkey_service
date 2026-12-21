import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'flutter_passkey_service_platform_interface.dart';
import 'pigeons/messages.g.dart';
import 'src/web/webauthn_interop.dart' as interop;

/// Flutter Web implementation of [FlutterPasskeyServicePlatform].
///
/// Registered automatically through the pubspec web registrant; it is not
/// exported from the public library so mobile builds never import it.
class FlutterPasskeyServiceWeb extends FlutterPasskeyServicePlatform {
  /// Creates the web implementation.
  FlutterPasskeyServiceWeb();

  /// Registers this class as the default platform instance.
  static void registerWith(Registrar registrar) {
    FlutterPasskeyServicePlatform.instance = FlutterPasskeyServiceWeb();
  }

  @override
  Future<String?> getPlatformVersion() async => web.window.navigator.userAgent;

  Future<T> _notImplemented<T>(String method) => Future<T>.error(
    PasskeyException(
      errorType: PasskeyErrorType.platformNotSupported,
      message: '$method is not implemented on web yet',
      details: '',
    ),
  );

  /// Creates a passkey through `navigator.credentials.create`.
  ///
  /// `preferImmediatelyAvailableCredentials` has no web equivalent and is
  /// ignored.
  @override
  Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) => interop.createCredential(options);

  /// Authenticates through `navigator.credentials.get`.
  ///
  /// `preferImmediatelyAvailableCredentials` has no web equivalent and is
  /// ignored.
  @override
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) => interop.getCredential(request);

  @override
  Future<ClientCapabilities> getClientCapabilities() =>
      _notImplemented('getClientCapabilities');

  @override
  Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) => _notImplemented('registerConditionally');
}
