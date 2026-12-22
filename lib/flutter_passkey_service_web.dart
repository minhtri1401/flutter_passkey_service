import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'flutter_passkey_service_platform_interface.dart';
import 'pigeons/messages.g.dart';
import 'src/web/webauthn_codec.dart' show WebAuthnOp;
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

  // Pending background (conditional) create request, if any.
  web.AbortController? _pendingConditional;

  // Bumped by every modal call and every registerConditionally so a
  // conditional request that was waiting on the capability probe can tell it
  // has been superseded.
  int _epoch = 0;

  void _abortPendingConditional() {
    _epoch++;
    final c = _pendingConditional;
    _pendingConditional = null;
    // No custom reason: it would replace the AbortError DOMException.
    c?.abort();
  }

  // Signals are not modal, so they neither abort a pending conditional
  // request nor bump `_epoch`.
  @override
  Future<void> signalUnknownCredential({
    required String rpId,
    required String credentialId,
  }) => interop.callSignal('signalUnknownCredential', {
    'rpId': rpId,
    'credentialId': credentialId,
  });

  @override
  Future<void> signalAllAcceptedCredentials({
    required String rpId,
    required String userId,
    required List<String> allAcceptedCredentialIds,
  }) => interop.callSignal('signalAllAcceptedCredentials', {
    'rpId': rpId,
    'userId': userId,
    'allAcceptedCredentialIds': allAcceptedCredentialIds,
  });

  @override
  Future<void> signalCurrentUserDetails({
    required String rpId,
    required String userId,
    required String name,
    required String displayName,
  }) => interop.callSignal('signalCurrentUserDetails', {
    'rpId': rpId,
    'userId': userId,
    'name': name,
    'displayName': displayName,
  });

  /// Signs in with a passkey only. Passwords are not supported on web, so
  /// [password] is ignored and a null [passkey] throws `platformNotSupported`.
  ///
  /// Runs the same path as [authenticate], so a pending conditional create is
  /// aborted and errors are mapped identically.
  @override
  Future<SignInResponse> signIn({
    AuthGenerateOptionResponseData? passkey,
    required bool password,
  }) async {
    if (passkey == null) {
      throw PasskeyException(
        errorType: PasskeyErrorType.platformNotSupported,
        message: 'Password sign-in is not supported on web; use a passkey',
        details: '',
      );
    }
    final result = await authenticate(passkey);
    return SignInResponse(passkey: result);
  }

  /// Saving passwords is not supported on web; always throws
  /// `platformNotSupported`.
  @override
  Future<void> savePassword(SavePasswordRequest request) async {
    throw PasskeyException(
      errorType: PasskeyErrorType.platformNotSupported,
      message: 'Saving passwords is not supported on web',
      details: '',
    );
  }

  /// Creates a passkey through `navigator.credentials.create`.
  ///
  /// Aborts a pending [registerConditionally] request first.
  /// `preferImmediatelyAvailableCredentials` has no web equivalent and is
  /// ignored.
  @override
  Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) {
    // Synchronous and first: no await before create (Safari user activation).
    _abortPendingConditional();
    return interop.createCredential(options);
  }

  /// Authenticates through `navigator.credentials.get`.
  ///
  /// Aborts a pending [registerConditionally] request first.
  /// `preferImmediatelyAvailableCredentials` has no web equivalent and is
  /// ignored.
  @override
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) {
    _abortPendingConditional();
    return interop.getCredential(request);
  }

  @override
  Future<ClientCapabilities> getClientCapabilities() =>
      interop.readClientCapabilities();

  /// Silently creates a passkey (`mediation: 'conditional'`), without UI.
  ///
  /// Throws `platformNotSupported` when the browser does not report
  /// `conditionalCreate`, because older browsers ignore `mediation` and would
  /// show a modal prompt. A later [register], [authenticate] or
  /// [registerConditionally] aborts this request, which then fails with
  /// `conditionalCreateNotPerformed`.
  @override
  Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) async {
    _abortPendingConditional();
    final epoch = _epoch;
    final caps = await getClientCapabilities();
    if (caps.conditionalCreate != true) {
      throw PasskeyException(
        errorType: PasskeyErrorType.platformNotSupported,
        message: 'Conditional create is not supported by this browser',
        details: '',
      );
    }
    if (epoch != _epoch) {
      throw PasskeyException(
        errorType: PasskeyErrorType.conditionalCreateNotPerformed,
        message: 'Superseded by a newer request',
        details: 'AbortError',
      );
    }
    final controller = web.AbortController();
    _pendingConditional = controller;
    try {
      return await interop.createCredential(
        options,
        signal: controller.signal,
        mediation: 'conditional',
        op: WebAuthnOp.conditionalCreate,
      );
    } finally {
      if (identical(_pendingConditional, controller)) {
        _pendingConditional = null;
      }
    }
  }
}
