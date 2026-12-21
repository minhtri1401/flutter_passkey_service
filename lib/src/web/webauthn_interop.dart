import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../pigeons/messages.g.dart';
import 'webauthn_codec.dart';

// Hand-written `dart:js_interop` glue for the WebAuthn browser API. The
// `package:web` bindings lack parse*OptionsFromJSON, toJSON, getClientCapabilities
// and signal*, so those are reached through `dart:js_interop_unsafe`.

const _parseCreation = 'parseCreationOptionsFromJSON';
const _parseRequest = 'parseRequestOptionsFromJSON';

JSObject? _publicKeyCredentialCtor() {
  try {
    final pkc = globalContext['PublicKeyCredential'];
    if (pkc.isDefinedAndNotNull && pkc.isA<JSObject>()) return pkc as JSObject;
  } catch (_) {}
  return null;
}

/// Whether `PublicKeyCredential` exists. Synchronous; never throws.
bool isPublicKeyCredentialAvailable() => _publicKeyCredentialCtor() != null;

/// Whether the static JSON option parsers exist. Synchronous; never throws.
bool hasJsonOptionParsers() {
  try {
    final pkc = _publicKeyCredentialCtor();
    return pkc != null && pkc.has(_parseCreation) && pkc.has(_parseRequest);
  } catch (_) {
    return false;
  }
}

/// Recursively converts Dart values to JS: [Uint8List] becomes `Uint8Array`,
/// [Map] a plain object (null values omitted), [List] an array.
JSAny? dartToJs(Object? value) {
  if (value == null) return null;
  if (value is Uint8List) return value.toJS;
  if (value is String) return value.toJS;
  if (value is bool) return value.toJS;
  if (value is num) return value.toJS;
  if (value is Map) {
    final obj = JSObject();
    value.forEach((k, v) {
      if (v == null) return;
      obj.setProperty(k.toString().toJS, dartToJs(v));
    });
    return obj;
  }
  if (value is Iterable) {
    return <JSAny?>[for (final e in value) dartToJs(e)].toJS;
  }
  throw ArgumentError('Cannot convert ${value.runtimeType} to JS');
}

String _b64u(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');

Uint8List? _bytesOf(JSAny? v) {
  if (!v.isDefinedAndNotNull) return null;
  if (v.isA<JSArrayBuffer>()) return (v as JSArrayBuffer).toDart.asUint8List();
  if (v.isA<JSUint8Array>()) return (v as JSUint8Array).toDart;
  if (v.isA<JSDataView>()) {
    final dv = v as JSDataView;
    return dv.toDart.buffer.asUint8List(
      dv.toDart.offsetInBytes,
      dv.toDart.lengthInBytes,
    );
  }
  return null;
}

/// Converts a JS value to Dart, turning binary data into unpadded base64url
/// strings and objects into `Map<String, Object?>`.
Object? jsToJsonValue(JSAny? v) {
  if (!v.isDefinedAndNotNull) return null;
  final bytes = _bytesOf(v);
  if (bytes != null) return _b64u(bytes);
  if (v.isA<JSArray>()) {
    return [for (final e in (v as JSArray).toDart) jsToJsonValue(e)];
  }
  if (v.isA<JSObject>() && v.typeofEquals('object')) {
    final obj = v as JSObject;
    final keys = (globalContext['Object'] as JSObject)
        .callMethod<JSArray<JSString>>('keys'.toJS, obj);
    return <String, Object?>{
      for (final k in keys.toDart) k.toDart: jsToJsonValue(obj[k.toDart]),
    };
  }
  return v.dartify();
}

Map<String, Object?> _asStringMap(Object? v) {
  if (v is Map) {
    return <String, Object?>{
      for (final e in v.entries) e.key.toString(): _asNested(e.value),
    };
  }
  throw PasskeyException(
    errorType: PasskeyErrorType.invalidResponse,
    message: 'Credential JSON is not an object',
    details: '',
  );
}

Object? _asNested(Object? v) {
  if (v is Map) return _asStringMap(v);
  if (v is List) return [for (final e in v) _asNested(e)];
  return v;
}

bool _hasFunction(JSObject obj, String name) {
  try {
    return obj.has(name) && obj[name].typeofEquals('function');
  } catch (_) {
    return false;
  }
}

JSAny? _call(JSObject obj, String name) =>
    _hasFunction(obj, name) ? obj.callMethod<JSAny?>(name.toJS) : null;

/// Builds the `PublicKeyCredential.toJSON()` shaped map from a credential
/// instance. Uses the instance's own `toJSON` when present; otherwise builds
/// the same shape by hand (some password-manager extensions return plain
/// objects without it).
Map<String, Object?> credentialToJson(JSObject credential) {
  if (_hasFunction(credential, 'toJSON')) {
    return _asStringMap(credential.callMethod<JSAny?>('toJSON'.toJS).dartify());
  }
  final out = <String, Object?>{};
  for (final k in ['id', 'type', 'authenticatorAttachment']) {
    final v = credential[k];
    if (v.isDefinedAndNotNull && v.isA<JSString>()) {
      out[k] = (v as JSString).toDart;
    }
  }
  final rawId = _bytesOf(credential['rawId']);
  if (rawId != null) out['rawId'] = _b64u(rawId);

  final resp = credential['response'];
  if (resp.isDefinedAndNotNull && resp.isA<JSObject>()) {
    final r = resp as JSObject;
    final rj = <String, Object?>{};
    for (final k in [
      'clientDataJSON',
      'attestationObject',
      'authenticatorData',
      'signature',
      'userHandle',
    ]) {
      final b = _bytesOf(r[k]);
      if (b != null) rj[k] = _b64u(b);
    }
    final transports = _call(r, 'getTransports');
    if (transports.isDefinedAndNotNull && transports.isA<JSArray>()) {
      rj['transports'] = [
        for (final t in (transports as JSArray).toDart)
          if (t.isA<JSString>()) (t as JSString).toDart,
      ];
    }
    final pk = _bytesOf(_call(r, 'getPublicKey'));
    if (pk != null) rj['publicKey'] = _b64u(pk);
    final alg = _call(r, 'getPublicKeyAlgorithm');
    if (alg.isDefinedAndNotNull && alg.isA<JSNumber>()) {
      rj['publicKeyAlgorithm'] = (alg as JSNumber).toDartInt;
    }
    final ad = r['authenticatorData'].isDefinedAndNotNull
        ? null
        : _bytesOf(_call(r, 'getAuthenticatorData'));
    if (ad != null) rj['authenticatorData'] = _b64u(ad);
    out['response'] = rj;
  }
  final ext = _call(credential, 'getClientExtensionResults');
  out['clientExtensionResults'] = ext.isDefinedAndNotNull
      ? (jsToJsonValue(ext) ?? <String, Object?>{})
      : <String, Object?>{};
  return out;
}

/// Maps any thrown value to a [PasskeyException].
PasskeyException toPasskeyException(Object error, WebAuthnOp op) {
  if (error is PasskeyException) return error;
  try {
    // jsify passes JS values through unchanged on dart2js and dart2wasm and
    // throws for Dart objects.
    final js = error.jsify();
    if (js.isDefinedAndNotNull && js.isA<JSObject>()) {
      final obj = js as JSObject;
      final name = obj['name'];
      if (name.isDefinedAndNotNull && name.isA<JSString>()) {
        final msg = obj['message'];
        return WebAuthnCodec.mapDomException(
          (name as JSString).toDart,
          msg.isDefinedAndNotNull && msg.isA<JSString>()
              ? (msg as JSString).toDart
              : '',
          op: op,
        );
      }
    }
  } catch (_) {}
  return PasskeyException(
    errorType: PasskeyErrorType.unknownError,
    message: error.toString(),
    details: '',
  );
}

PasskeyException _unsupported() => PasskeyException(
  errorType: PasskeyErrorType.platformNotSupported,
  message: 'WebAuthn is not available in this browser or context',
  details: '',
);

JSObject _parsedOrBuilt({
  required Map<String, Object?> json,
  required Map<String, Object?> Function(Map<String, Object?>) decode,
  required String parser,
}) {
  final pkc = _publicKeyCredentialCtor();
  if (pkc != null && pkc.has(parser)) {
    return pkc.callMethod<JSObject>(parser.toJS, json.jsify());
  }
  return dartToJs(decode(json)) as JSObject;
}

Future<JSObject?> _invoke({
  required bool create,
  required JSObject publicKey,
  web.AbortSignal? signal,
  String? mediation,
}) async {
  final credentials = web.window.navigator.credentials;
  // No await before this call: Safari drops the user activation otherwise.
  if (create) {
    final o = web.CredentialCreationOptions(
      publicKey: publicKey as web.PublicKeyCredentialCreationOptions,
    );
    if (signal != null) o.signal = signal;
    if (mediation != null) o.mediation = mediation;
    return (await credentials.create(o).toDart) as JSObject?;
  }
  final o = web.CredentialRequestOptions(
    publicKey: publicKey as web.PublicKeyCredentialRequestOptions,
  );
  if (signal != null) o.signal = signal;
  if (mediation != null) o.mediation = mediation;
  return (await credentials.get(o).toDart) as JSObject?;
}

PasskeyException _nullCredential() => PasskeyException(
  errorType: PasskeyErrorType.invalidResponse,
  message: 'The browser returned no credential',
  details: '',
);

/// Runs `navigator.credentials.create` for [options].
///
/// [op] selects the error mapping (use [WebAuthnOp.conditionalCreate] with
/// `mediation: 'conditional'`).
Future<CreatePasskeyResponseData> createCredential(
  RegisterGenerateOptionData options, {
  web.AbortSignal? signal,
  String? mediation,
  WebAuthnOp op = WebAuthnOp.create,
}) {
  if (!isPublicKeyCredentialAvailable()) {
    return Future.error(_unsupported());
  }
  final Future<JSObject?> pending;
  try {
    final pk = _parsedOrBuilt(
      json: WebAuthnCodec.creationOptionsToJson(options),
      decode: WebAuthnCodec.decodeCreationOptions,
      parser: _parseCreation,
    );
    pending = _invoke(
      create: true,
      publicKey: pk,
      signal: signal,
      mediation: mediation,
    );
  } catch (e) {
    return Future.error(toPasskeyException(e, op));
  }
  return _finish(
    pending,
    op,
    (cred) => WebAuthnCodec.parseRegistrationResponse(
      credentialToJson(cred),
      username: options.user.name,
    ),
  );
}

/// Runs `navigator.credentials.get` for [request].
Future<GetPasskeyAuthenticationResponseData> getCredential(
  AuthGenerateOptionResponseData request, {
  web.AbortSignal? signal,
  String? mediation,
}) {
  if (!isPublicKeyCredentialAvailable()) {
    return Future.error(_unsupported());
  }
  final Future<JSObject?> pending;
  try {
    final pk = _parsedOrBuilt(
      json: WebAuthnCodec.requestOptionsToJson(request),
      decode: WebAuthnCodec.decodeRequestOptions,
      parser: _parseRequest,
    );
    pending = _invoke(
      create: false,
      publicKey: pk,
      signal: signal,
      mediation: mediation,
    );
  } catch (e) {
    return Future.error(toPasskeyException(e, WebAuthnOp.get));
  }
  return _finish(
    pending,
    WebAuthnOp.get,
    (cred) => WebAuthnCodec.parseAuthenticationResponse(credentialToJson(cred)),
  );
}

Future<T> _finish<T>(
  Future<JSObject?> pending,
  WebAuthnOp op,
  T Function(JSObject credential) parse,
) async {
  try {
    final cred = await pending;
    if (cred == null) throw _nullCredential();
    return parse(cred);
  } catch (e) {
    throw toPasskeyException(e, op);
  }
}

/// Calls the static `PublicKeyCredential.<method>(args)` Signal API function
/// and awaits its promise. Signals are not modal: no UI, no user activation.
///
/// Throws [PasskeyErrorType.platformNotSupported] when the browser lacks
/// `PublicKeyCredential` or [method].
Future<void> callSignal(String method, Map<String, Object?> args) async {
  final pkc = _publicKeyCredentialCtor();
  if (pkc == null || !_hasFunction(pkc, method)) {
    throw PasskeyException(
      errorType: PasskeyErrorType.platformNotSupported,
      message: '$method is not supported by this browser',
      details: method,
    );
  }
  try {
    await pkc.callMethod<JSPromise<JSAny?>>(method.toJS, args.jsify()).toDart;
  } catch (e) {
    throw toPasskeyException(e, WebAuthnOp.signal);
  }
}

bool? _bool(JSAny? v) => v.isDefinedAndNotNull && v.isA<JSBoolean>()
    ? (v as JSBoolean).toDart
    : null;

Future<bool?> _boolPromise(JSObject pkc, String name) async {
  if (!_hasFunction(pkc, name)) return null;
  try {
    final r = await pkc.callMethod<JSPromise<JSAny?>>(name.toJS).toDart;
    return _bool(r);
  } catch (_) {
    return null;
  }
}

/// Reads the browser's WebAuthn client capabilities. Never shows UI and never
/// throws.
///
/// `null` means unknown, `false` definitely unsupported, `true` supported.
/// Password keys are always `false` (no password support on web).
Future<ClientCapabilities> readClientCapabilities() async {
  final pkc = _publicKeyCredentialCtor();
  if (pkc == null) {
    return ClientCapabilities(
      passkeyPlatformAuthenticator: false,
      securityKey: false,
      hybridTransport: false,
      conditionalCreate: false,
      conditionalGet: false,
      prf: false,
      largeBlob: false,
      signalUnknownCredential: false,
      signalAllAcceptedCredentials: false,
      signalCurrentUserDetails: false,
      passwordSignIn: false,
      passwordSave: false,
    );
  }
  if (_hasFunction(pkc, 'getClientCapabilities')) {
    try {
      final raw = await pkc
          .callMethod<JSPromise<JSAny?>>('getClientCapabilities'.toJS)
          .toDart;
      if (raw.isDefinedAndNotNull && raw.isA<JSObject>()) {
        final c = raw as JSObject;
        bool? k(String key) => _bool(c[key]);
        return ClientCapabilities(
          passkeyPlatformAuthenticator: k('passkeyPlatformAuthenticator'),
          securityKey: null,
          hybridTransport: k('hybridTransport'),
          conditionalCreate: k('conditionalCreate'),
          conditionalGet: k('conditionalGet'),
          prf: k('extension:prf'),
          largeBlob: k('extension:largeBlob'),
          signalUnknownCredential: k('signalUnknownCredential'),
          signalAllAcceptedCredentials: k('signalAllAcceptedCredentials'),
          signalCurrentUserDetails: k('signalCurrentUserDetails'),
          passwordSignIn: false,
          passwordSave: false,
        );
      }
    } catch (_) {
      // Fall through to the legacy probes.
    }
  }
  bool has(String name) {
    try {
      return pkc.has(name);
    } catch (_) {
      return false;
    }
  }

  return ClientCapabilities(
    passkeyPlatformAuthenticator: await _boolPromise(
      pkc,
      'isUserVerifyingPlatformAuthenticatorAvailable',
    ),
    conditionalGet: await _boolPromise(pkc, 'isConditionalMediationAvailable'),
    signalUnknownCredential: has('signalUnknownCredential'),
    signalAllAcceptedCredentials: has('signalAllAcceptedCredentials'),
    signalCurrentUserDetails: has('signalCurrentUserDetails'),
    passwordSignIn: false,
    passwordSave: false,
  );
}
