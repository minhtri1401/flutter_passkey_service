import 'dart:convert';
import 'dart:typed_data';

import '../../pigeons/messages.g.dart';

/// Which WebAuthn call produced a DOMException (affects error mapping).
enum WebAuthnOp { create, get, conditionalCreate, signal }

/// Pure-Dart WebAuthn JSON codec (no JS interop, runs on the Dart VM).
///
/// Option JSON follows WebAuthn L3 `PublicKeyCredentialCreationOptionsJSON` /
/// `PublicKeyCredentialRequestOptionsJSON`; responses follow
/// `PublicKeyCredential.toJSON()`. All binary values are unpadded base64url.
///
/// Differences from the `toJson()` extensions in `flutter_passkey_service.dart`
/// (those stay unchanged for server use):
/// * binary strings (`challenge`, ids, prf eval values, largeBlob `write`) are
///   normalised to unpadded base64url (`+`/`/` converted, `=` stripped);
/// * null entries in `hints` and null/absent prf `eval` values are dropped,
///   because the browser parser throws on null `BufferSource` values;
/// * `largeBlob` emits `read: true` or else `write` only (like the Android
///   codec), since browsers reject both keys together;
/// * `largeBlob.support` defaults to `'preferred'` (like Android);
/// * `preferImmediatelyAvailableCredentials` is not emitted;
/// * `prf` with no usable eval entries is `{}` (no `eval`).
final class WebAuthnCodec {
  const WebAuthnCodec._();

  // ------------------------------------------------------------- options

  static Map<String, Object?> creationOptionsToJson(
    RegisterGenerateOptionData o,
  ) {
    final sel = o.authenticatorSelection;
    final prf = o.extensions.prf;
    final lb = o.extensions.largeBlob;
    final hints = _strings(o.hints);
    final formats = _strings(o.attestationFormats);
    return {
      'challenge': _unpad(o.challenge),
      'rp': {'name': o.rp.name, 'id': o.rp.id},
      'user': {
        'id': _unpad(o.user.id),
        'name': o.user.name,
        'displayName': o.user.displayName,
      },
      'pubKeyCredParams': [
        for (final p in o.pubKeyCredParams) {'alg': p.alg, 'type': p.type},
      ],
      if (o.timeout != null) 'timeout': o.timeout,
      'attestation': o.attestation,
      'excludeCredentials': [
        for (final c in o.excludeCredentials)
          _descriptor(c.id, c.type, c.transports),
      ],
      if (sel != null)
        'authenticatorSelection': {
          if (sel.residentKey != null) 'residentKey': sel.residentKey,
          if (sel.userVerification != null)
            'userVerification': sel.userVerification,
          if (sel.requireResidentKey != null)
            'requireResidentKey': sel.requireResidentKey,
          if (sel.authenticatorAttachment != null)
            'authenticatorAttachment': sel.authenticatorAttachment,
        },
      'extensions': {
        'credProps': o.extensions.credProps,
        if (prf != null) 'prf': _prf(prf),
        if (lb != null) 'largeBlob': {'support': lb.support ?? 'preferred'},
      },
      if (hints != null) 'hints': hints,
      if (formats != null) 'attestationFormats': formats,
    };
  }

  static Map<String, Object?> requestOptionsToJson(
    AuthGenerateOptionResponseData o,
  ) {
    final ext = o.extensions;
    final hints = _strings(o.hints);
    return {
      'rpId': o.rpId,
      'challenge': _unpad(o.challenge),
      'allowCredentials': [
        for (final c in o.allowCredentials)
          _descriptor(c.id, c.type, c.transports),
      ],
      if (o.timeout != null) 'timeout': o.timeout,
      if (o.userVerification != null) 'userVerification': o.userVerification,
      if (hints != null) 'hints': hints,
      if (ext != null)
        'extensions': {
          if (ext.appid != null) 'appid': ext.appid,
          if (ext.prf != null) 'prf': _prf(ext.prf!),
          if (ext.largeBlob != null)
            'largeBlob': {
              // Browsers reject a request with both keys present.
              if (ext.largeBlob!.read == true)
                'read': true
              else if (ext.largeBlob!.write != null)
                'write': _unpad(base64Url.encode(ext.largeBlob!.write!)),
            },
        },
      // preferImmediatelyAvailableCredentials is not a WebAuthn field; the web
      // implementation does not map it.
    };
  }

  static Map<String, Object?> _descriptor(
    String id,
    String type,
    List<String>? transports,
  ) => {
    'id': _unpad(id),
    'type': type,
    if (transports != null) 'transports': transports,
  };

  static Map<String, Object?> _prf(PrfExtensionInput prf) {
    final eval = prf.eval;
    final entries = <String, Object?>{
      if (eval != null)
        for (final e in eval.entries)
          if (e.key != null && e.value != null) e.key!: _unpad(e.value!),
    };
    // `eval` without `first` makes the browser throw, so omit it.
    return entries['first'] == null ? <String, Object?>{} : {'eval': entries};
  }

  static List<String>? _strings(List<String?>? values) => values == null
      ? null
      : [
          for (final v in values)
            if (v != null) v,
        ];

  static String _unpad(String s) =>
      s.replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');

  // ------------------------------------------------- fallback decoding

  /// Deep copy of creation options JSON where binary fields are [Uint8List].
  static Map<String, Object?> decodeCreationOptions(Map<String, Object?> json) {
    final out = _deepCopyMap(json);
    _decodeKey(out, 'challenge');
    _decodeKey(_map(out['user']), 'id');
    _decodeList(out['excludeCredentials'], 'id');
    _decodePrf(_map(_map(out['extensions'])?['prf']));
    return out;
  }

  /// Deep copy of request options JSON where binary fields are [Uint8List].
  static Map<String, Object?> decodeRequestOptions(Map<String, Object?> json) {
    final out = _deepCopyMap(json);
    _decodeKey(out, 'challenge');
    _decodeList(out['allowCredentials'], 'id');
    final ext = _map(out['extensions']);
    _decodePrf(_map(ext?['prf']));
    _decodeKey(_map(ext?['largeBlob']), 'write');
    return out;
  }

  static void _decodePrf(Map<String, Object?>? prf) {
    if (prf == null) return;
    _decodeEval(_map(prf['eval']));
    final byCred = _map(prf['evalByCredential']);
    if (byCred != null) {
      for (final v in byCred.values) {
        _decodeEval(_map(v));
      }
    }
  }

  static void _decodeEval(Map<String, Object?>? eval) {
    _decodeKey(eval, 'first');
    _decodeKey(eval, 'second');
  }

  static void _decodeList(Object? list, String key) {
    if (list is! List) return;
    for (final item in list) {
      _decodeKey(_map(item), key);
    }
  }

  static void _decodeKey(Map<String, Object?>? m, String key) {
    final v = m?[key];
    if (m == null || v == null || v is Uint8List) return;
    if (v is! String) {
      throw PasskeyException(
        errorType: PasskeyErrorType.invalidFormat,
        message: "Expected a base64url string for '$key'",
        details: '${v.runtimeType}',
      );
    }
    m[key] = _decodeB64(v, key);
  }

  static Uint8List _decodeB64(String s, String field) {
    try {
      return base64Url.decode(base64Url.normalize(_unpad(s)));
    } on FormatException catch (e) {
      throw PasskeyException(
        errorType: PasskeyErrorType.invalidFormat,
        message: "Invalid base64url in '$field'",
        details: e.message,
      );
    }
  }

  static Map<String, Object?>? _map(Object? v) =>
      v is Map<String, Object?> ? v : null;

  static Map<String, Object?> _deepCopyMap(Map<Object?, Object?> m) => {
    for (final e in m.entries) e.key.toString(): _deepCopy(e.value),
  };

  static Object? _deepCopy(Object? v) {
    if (v is Map) return _deepCopyMap(v);
    if (v is List) return [for (final e in v) _deepCopy(e)];
    return v;
  }

  // ------------------------------------------------ response parsing

  /// Parses `PublicKeyCredential.toJSON()` of a create() call.
  ///
  /// [username] defaults to the Pigeon default (`'username'`); pass the
  /// options' `user.name` to mirror the native plugins.
  static CreatePasskeyResponseData parseRegistrationResponse(
    Map<String, Object?> json, {
    String? username,
  }) {
    final response = _requiredObject(json, 'response');
    final ext = _map(json['clientExtensionResults']);
    final lbJson = _map(ext?['largeBlob']);
    final prfJson = _map(ext?['prf']);
    final credProps = _map(ext?['credProps']);
    final transports = response['transports'];
    final alg = response['publicKeyAlgorithm'];
    return CreatePasskeyResponseData(
      rawId: _requiredString(json, 'rawId'),
      authenticatorAttachment: _optString(json, 'authenticatorAttachment'),
      type: _requiredString(json, 'type'),
      id: _requiredString(json, 'id'),
      response: CreatePasskeyResponse(
        clientDataJSON: _requiredString(response, 'clientDataJSON'),
        attestationObject: _requiredString(response, 'attestationObject'),
        transports: transports is List
            ? [
                for (final t in transports)
                  if (t is String) t,
              ]
            : null,
        authenticatorData: _optString(response, 'authenticatorData'),
        publicKeyAlgorithm: alg is num ? alg.toInt() : null,
        publicKey: _optString(response, 'publicKey'),
      ),
      clientExtensionResults: CreatePasskeyExtension(
        credProps: credProps == null
            ? null
            : CreatePasskeyExtensionProps(rk: credProps['rk'] == true),
        prf: prfJson == null ? null : _prfOutput(prfJson),
        largeBlob: lbJson == null
            ? null
            : LargeBlobExtensionRegistrationOutput(
                supported: _optBool(lbJson, 'supported'),
              ),
      ),
      username: username ?? 'username',
    );
  }

  /// Parses `PublicKeyCredential.toJSON()` of a get() call.
  static GetPasskeyAuthenticationResponseData parseAuthenticationResponse(
    Map<String, Object?> json, {
    String username = '',
  }) {
    final response = _requiredObject(json, 'response');
    final ext = _map(json['clientExtensionResults']);
    final lbJson = _map(ext?['largeBlob']);
    final prfJson = _map(ext?['prf']);
    final blob = _optString(lbJson ?? const {}, 'blob');
    Uint8List? blobBytes;
    if (blob != null) {
      try {
        blobBytes = base64Url.decode(base64Url.normalize(_unpad(blob)));
      } on FormatException {
        blobBytes = null;
      }
    }
    return GetPasskeyAuthenticationResponseData(
      authenticatorAttachment: _optString(json, 'authenticatorAttachment'),
      id: _requiredString(json, 'id'),
      rawId: _requiredString(json, 'rawId'),
      response: GetPasskeyAuthenticationResponse(
        clientDataJSON: _requiredString(response, 'clientDataJSON'),
        authenticatorData: _requiredString(response, 'authenticatorData'),
        signature: _requiredString(response, 'signature'),
        userHandle: _optString(response, 'userHandle'),
      ),
      type: _requiredString(json, 'type'),
      clientExtensionResults: ext == null
          ? null
          : AuthPasskeyExtensionResult(
              appid: _optBool(ext, 'appid'),
              prf: prfJson == null ? null : _prfOutput(prfJson),
              largeBlob: lbJson == null
                  ? null
                  : LargeBlobExtensionAuthOutput(
                      blob: blobBytes,
                      written: _optBool(lbJson, 'written'),
                    ),
            ),
      username: username,
    );
  }

  static PrfExtensionOutput _prfOutput(Map<String, Object?> prf) {
    final results = _map(prf['results']);
    final mapped = <String?, String?>{
      if (results != null)
        for (final e in results.entries)
          if (e.value is String) e.key: e.value as String,
    };
    return PrfExtensionOutput(
      enabled: _optBool(prf, 'enabled'),
      results: mapped.isEmpty ? null : mapped,
    );
  }

  static String? _optString(Map<String, Object?> m, String key) {
    final v = m[key];
    return v is String ? v : null;
  }

  static bool? _optBool(Map<String, Object?> m, String key) {
    final v = m[key];
    return v is bool ? v : null;
  }

  static String _requiredString(Map<String, Object?> m, String key) =>
      _optString(m, key) ?? (throw _missing(key));

  static Map<String, Object?> _requiredObject(
    Map<String, Object?> m,
    String key,
  ) => _map(m[key]) ?? (throw _missing(key));

  static PasskeyException _missing(String field) => PasskeyException(
    errorType: PasskeyErrorType.invalidResponse,
    message: 'Missing $field in credential response',
    details: "The browser returned JSON without the required field '$field'",
  );

  // ------------------------------------------------------- errors

  /// Maps a DOMException [name] to a [PasskeyException]; [message] is kept
  /// verbatim and [name] goes into `details`.
  static PasskeyException mapDomException(
    String name,
    String message, {
    required WebAuthnOp op,
  }) {
    if (op == WebAuthnOp.signal) {
      // Signals are fire-and-forget hints: no user prompt, so NotAllowedError
      // and AbortError carry no cancellation meaning.
      final signalType = switch (name) {
        'SecurityError' => PasskeyErrorType.securityViolation,
        'NotSupportedError' => PasskeyErrorType.operationNotSupported,
        'TypeError' => PasskeyErrorType.invalidParameters,
        _ => PasskeyErrorType.webauthnError,
      };
      return PasskeyException(
        errorType: signalType,
        message: message,
        details: name,
      );
    }
    final conditional = op == WebAuthnOp.conditionalCreate;
    final PasskeyErrorType type;
    switch (name) {
      case 'NotAllowedError':
      case 'AbortError':
        type = conditional
            ? PasskeyErrorType.conditionalCreateNotPerformed
            : PasskeyErrorType.userCancelled;
      case 'InvalidStateError':
        type = op == WebAuthnOp.get
            ? PasskeyErrorType.webauthnError
            : PasskeyErrorType.excludeCredentialsMatch;
      case 'SecurityError':
        type = PasskeyErrorType.securityViolation;
      case 'NotSupportedError':
        type = PasskeyErrorType.operationNotSupported;
      case 'TypeError':
      case 'EncodingError':
        type = PasskeyErrorType.invalidParameters;
      default:
        type = PasskeyErrorType.webauthnError;
    }
    return PasskeyException(errorType: type, message: message, details: name);
  }
}
