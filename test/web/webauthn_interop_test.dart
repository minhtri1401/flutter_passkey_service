@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_passkey_service/src/web/webauthn_codec.dart';
import 'package:flutter_passkey_service/src/web/webauthn_interop.dart';
import 'package:flutter_test/flutter_test.dart';

JSArrayBuffer _buf(List<int> b) => Uint8List.fromList(b).buffer.toJS;

JSObject _obj(Map<String, JSAny?> props) {
  final o = JSObject();
  props.forEach((k, v) => o.setProperty(k.toJS, v));
  return o;
}

void main() {
  group('feature detection', () {
    late JSAny? original;
    setUp(() => original = globalContext['PublicKeyCredential']);
    tearDown(() => globalContext['PublicKeyCredential'] = original);

    test('false when parse statics are missing', () {
      globalContext['PublicKeyCredential'] = JSObject();
      expect(isPublicKeyCredentialAvailable(), isTrue);
      expect(hasJsonOptionParsers(), isFalse);
    });

    test('false when only one parse static exists', () {
      globalContext['PublicKeyCredential'] = _obj({
        'parseCreationOptionsFromJSON': (() => null).toJS,
      });
      expect(hasJsonOptionParsers(), isFalse);
    });

    test('false and no throw when PublicKeyCredential is missing', () {
      globalContext['PublicKeyCredential'] = null;
      expect(isPublicKeyCredentialAvailable(), isFalse);
      expect(hasJsonOptionParsers(), isFalse);
    });
  });

  test('dartToJs converts Uint8List to Uint8Array and nests', () {
    final js =
        dartToJs({
              'challenge': Uint8List.fromList([1, 2, 3]),
              'user': {
                'id': Uint8List.fromList([9]),
                'name': 'n',
                'skip': null,
              },
              'list': [
                Uint8List.fromList([7, 8]),
                1,
                true,
              ],
            })
            as JSObject;
    final challenge = js['challenge'];
    expect(challenge.isA<JSUint8Array>(), isTrue);
    expect((challenge as JSUint8Array).toDart, [1, 2, 3]);
    final user = js['user'] as JSObject;
    expect((user['id'] as JSUint8Array).toDart, [9]);
    expect(user.has('skip'), isFalse);
    final list = js['list'] as JSArray;
    expect(list.toDart.length, 3);
    expect((list.toDart[0] as JSUint8Array).toDart, [7, 8]);
  });

  test('credentialToJson builds registration shape without toJSON', () {
    final cred = _obj({
      'id': 'abc'.toJS,
      'type': 'public-key'.toJS,
      'authenticatorAttachment': 'platform'.toJS,
      'rawId': _buf([251, 255, 0]),
      'response': _obj({
        'clientDataJSON': _buf([1, 2]),
        'attestationObject': _buf([3, 4]),
        'getTransports': (() => ['internal'.toJS].toJS).toJS,
        'getPublicKey': (() => _buf([5])).toJS,
        'getPublicKeyAlgorithm': (() => (-7).toJS).toJS,
        'getAuthenticatorData': (() => _buf([6])).toJS,
      }),
      'getClientExtensionResults': (() => _obj({
        'prf': _obj({
          'enabled': true.toJS,
          'results': _obj({
            'first': _buf([255, 254]),
          }),
        }),
        'credProps': _obj({'rk': true.toJS}),
      })).toJS,
    });
    final json = credentialToJson(cred);
    expect(json['rawId'], '-_8A');
    final r = WebAuthnCodec.parseRegistrationResponse(json, username: 'bob');
    expect(r.id, 'abc');
    expect(r.rawId, '-_8A');
    expect(r.authenticatorAttachment, 'platform');
    expect(r.username, 'bob');
    expect(r.response.clientDataJSON, 'AQI');
    expect(r.response.attestationObject, 'AwQ');
    expect(r.response.transports, ['internal']);
    expect(r.response.publicKey, 'BQ');
    expect(r.response.publicKeyAlgorithm, -7);
    expect(r.response.authenticatorData, 'Bg');
    expect(r.clientExtensionResults.credProps?.rk, isTrue);
    expect(r.clientExtensionResults.prf?.enabled, isTrue);
    expect(r.clientExtensionResults.prf?.results?['first'], '__4');
  });

  test('credentialToJson builds assertion shape without toJSON', () {
    final cred = _obj({
      'id': 'abc'.toJS,
      'type': 'public-key'.toJS,
      'rawId': _buf([1]),
      'response': _obj({
        'clientDataJSON': _buf([1, 2]),
        'authenticatorData': _buf([3]),
        'signature': _buf([4]),
        'userHandle': _buf([5]),
      }),
      'getClientExtensionResults': (() => _obj({
        'largeBlob': _obj({
          'blob': _buf([9, 9]),
        }),
      })).toJS,
    });
    final r = WebAuthnCodec.parseAuthenticationResponse(credentialToJson(cred));
    expect(r.response.authenticatorData, 'Aw');
    expect(r.response.signature, 'BA');
    expect(r.response.userHandle, 'BQ');
    expect(r.clientExtensionResults?.largeBlob?.blob, [9, 9]);
  });

  test('credentialToJson uses instance toJSON when present', () {
    final cred = _obj({
      'toJSON': (() => _obj({'id': 'x'.toJS, 'marker': 1.toJS})).toJS,
    });
    expect(credentialToJson(cred), {'id': 'x', 'marker': 1});
  });

  group('toPasskeyException', () {
    Future<Object> rejection(String script) async {
      final p = globalContext.callMethod<JSPromise>('eval'.toJS, script.toJS);
      try {
        await p.toDart;
      } catch (e) {
        return e;
      }
      fail('did not reject');
    }

    test('DOMException NotAllowedError -> userCancelled', () async {
      final e = await rejection(
        "Promise.reject(new DOMException('x','NotAllowedError'))",
      );
      final pe = toPasskeyException(e, WebAuthnOp.create);
      expect(pe.errorType, PasskeyErrorType.userCancelled);
      expect(pe.message, 'x');
    });

    test('TypeError -> invalidParameters', () async {
      final e = await rejection('Promise.reject(new TypeError("bad"))');
      expect(
        toPasskeyException(e, WebAuthnOp.get).errorType,
        PasskeyErrorType.invalidParameters,
      );
    });

    test('non-error value -> unknownError', () async {
      final e = await rejection("Promise.reject('boom')");
      final pe = toPasskeyException(e, WebAuthnOp.get);
      expect(pe.errorType, PasskeyErrorType.unknownError);
      expect(pe.message, contains('boom'));
    });

    test('PasskeyException passes through; Dart error is unknown', () {
      final pk = PasskeyException(
        errorType: PasskeyErrorType.invalidResponse,
        message: 'm',
        details: '',
      );
      expect(identical(toPasskeyException(pk, WebAuthnOp.get), pk), isTrue);
      expect(
        toPasskeyException(StateError('s'), WebAuthnOp.get).errorType,
        PasskeyErrorType.unknownError,
      );
    });
  });
}
