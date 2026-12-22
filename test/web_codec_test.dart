import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_passkey_service/flutter_passkey_service.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_passkey_service/src/web/webauthn_codec.dart';
import 'package:flutter_test/flutter_test.dart';

String b64u(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

Matcher throwsPasskey(PasskeyErrorType type) => throwsA(
  isA<PasskeyException>().having((e) => e.errorType, 'errorType', type),
);

Object? stripPad(Object? v) {
  if (v is Map) return {for (final e in v.entries) e.key: stripPad(e.value)};
  if (v is List) return [for (final e in v) stripPad(e)];
  if (v is String) return v.replaceAll('=', '');
  return v;
}

RegisterGenerateOptionData fullCreation() => RegisterGenerateOptionData(
  challenge: 'AQIDBA==',
  rp: RegisterGenerateOptionRp(name: 'Example', id: 'example.com'),
  user: RegisterGenerateOptionUser(
    id: 'BAUGBw==',
    name: 'a@b.c',
    displayName: 'A',
  ),
  pubKeyCredParams: [
    RegisterGenerateOptionPublicKeyParams(alg: -7, type: 'public-key'),
  ],
  timeout: 60000,
  attestation: 'none',
  excludeCredentials: [
    RegisterGenerateOptionExcludeCredential(
      id: 'ZXg=',
      type: 'public-key',
      transports: ['internal', 'hybrid'],
    ),
  ],
  authenticatorSelection: RegisterGenerateOptionAuthenticatorSelection(
    residentKey: 'required',
    userVerification: 'preferred',
    requireResidentKey: true,
    authenticatorAttachment: 'platform',
  ),
  extensions: RegisterGenerateOptionExtension(
    credProps: true,
    prf: PrfExtensionInput(eval: {'first': 'AQ==', 'second': 'Ag=='}),
    largeBlob: LargeBlobExtensionRegistrationInput(support: 'required'),
  ),
  hints: ['security-key', 'hybrid'],
  attestationFormats: ['packed'],
);

AuthGenerateOptionResponseData fullAuth({Uint8List? write, bool? read}) =>
    AuthGenerateOptionResponseData(
      rpId: 'example.com',
      challenge: 'AQIDBA==',
      allowCredentials: [
        AuthGenerateOptionAllowCredential(
          id: 'YWw=',
          type: 'public-key',
          transports: ['usb'],
        ),
      ],
      timeout: 30000,
      userVerification: 'required',
      hints: ['client-device'],
      extensions: AuthGenerateOptionExtension(
        appid: 'https://example.com/appid',
        prf: PrfExtensionInput(eval: {'first': 'AQ=='}),
        largeBlob: LargeBlobExtensionAuthInput(read: read, write: write),
      ),
      preferImmediatelyAvailableCredentials: true,
    );

void main() {
  group('options to JSON', () {
    test('creation equals toJson()', () {
      final o = fullCreation();
      final json = WebAuthnCodec.creationOptionsToJson(o);
      expect(json, stripPad(o.toJson()));
      expect(json['challenge'], 'AQIDBA');
      expect((json['user'] as Map)['id'], 'BAUGBw');
      expect(((json['excludeCredentials'] as List).single as Map)['id'], 'ZXg');
      final prf = (json['extensions'] as Map)['prf'] as Map;
      expect(prf['eval'], {'first': 'AQ', 'second': 'Ag'});
    });

    test('creation drops null hints and defaults largeBlob support', () {
      final o = fullCreation()
        ..hints = ['hybrid', null]
        ..extensions.largeBlob = LargeBlobExtensionRegistrationInput();
      final json = WebAuthnCodec.creationOptionsToJson(o);
      expect(json['hints'], ['hybrid']);
      expect((json['extensions'] as Map)['largeBlob'], {
        'support': 'preferred',
      });
    });

    test('prf with only null eval entries omits eval', () {
      final o = fullCreation()
        ..extensions.prf = PrfExtensionInput(eval: {'first': null});
      final json = WebAuthnCodec.creationOptionsToJson(o);
      expect((json['extensions'] as Map)['prf'], <String, Object?>{});
    });

    test('prf eval with second but no first omits eval', () {
      final o = fullCreation()
        ..extensions.prf = PrfExtensionInput(eval: {'second': 'Ag=='});
      final json = WebAuthnCodec.creationOptionsToJson(o);
      expect((json['extensions'] as Map)['prf'], <String, Object?>{});
    });

    test('standard base64 chars are converted to url-safe', () {
      final o = fullCreation()..challenge = 'a+b/cw==';
      expect(WebAuthnCodec.creationOptionsToJson(o)['challenge'], 'a-b_cw');
    });

    test('creation with minimal fields omits optionals', () {
      final o = fullCreation()
        ..hints = null
        ..attestationFormats = null
        ..timeout = null
        ..authenticatorSelection = null
        ..extensions = RegisterGenerateOptionExtension(credProps: true);
      final json = WebAuthnCodec.creationOptionsToJson(o);
      expect(json, stripPad(o.toJson()));
      expect(json.containsKey('hints'), isFalse);
      expect(json.containsKey('authenticatorSelection'), isFalse);
    });

    test('authentication equals toJson() (largeBlob write unpadded)', () {
      // 4 bytes -> padded base64 would end with "==".
      final o = fullAuth(write: Uint8List.fromList([1, 2, 3, 4]));
      final json = WebAuthnCodec.requestOptionsToJson(o);
      final expected = Map<String, Object?>.from(stripPad(o.toJson()) as Map);
      expected.remove('preferImmediatelyAvailableCredentials');
      expect(json, expected);
      expect((json['extensions'] as Map)['largeBlob'], {'write': 'AQIDBA'});
      expect(json['challenge'], 'AQIDBA');
      expect(((json['allowCredentials'] as List).single as Map)['id'], 'YWw');
      expect(
        json.containsKey('preferImmediatelyAvailableCredentials'),
        isFalse,
      );
    });

    test('authentication credential without transports omits the key', () {
      final o = fullAuth()
        ..allowCredentials = [
          AuthGenerateOptionAllowCredential(id: 'YWw=', type: 'public-key'),
        ];
      final json = WebAuthnCodec.requestOptionsToJson(o);
      expect(json['allowCredentials'], [
        {'id': 'YWw', 'type': 'public-key'},
      ]);
    });

    test('authentication largeBlob read:false + write emits write only', () {
      final o = fullAuth(read: false, write: Uint8List.fromList([1, 2, 3, 4]));
      final json = WebAuthnCodec.requestOptionsToJson(o);
      expect((json['extensions'] as Map)['largeBlob'], {'write': 'AQIDBA'});
    });

    test('authentication read:true + write emits read only', () {
      final o = fullAuth(read: true, write: Uint8List.fromList([1]));
      final json = WebAuthnCodec.requestOptionsToJson(o);
      expect((json['extensions'] as Map)['largeBlob'], {'read': true});
    });

    test('authentication largeBlob read', () {
      final o = fullAuth(read: true);
      final expected = Map<String, Object?>.from(stripPad(o.toJson()) as Map);
      expected.remove('preferImmediatelyAvailableCredentials');
      expect(WebAuthnCodec.requestOptionsToJson(o), expected);
    });

    test('prf with no eval serializes as empty map', () {
      final o = fullAuth()..extensions!.prf = PrfExtensionInput();
      final json = WebAuthnCodec.requestOptionsToJson(o);
      expect((json['extensions'] as Map)['prf'], <String, Object?>{});
    });
  });

  group('decode options', () {
    test('creation: binary paths become bytes, rest untouched', () {
      final input = <String, Object?>{
        'challenge': 'AQID',
        'rp': {'name': 'E', 'id': 'example.com'},
        'user': {'id': 'BAUG', 'name': 'n', 'displayName': 'd'},
        'excludeCredentials': [
          {
            'id': 'BwgJ',
            'type': 'public-key',
            'transports': ['usb'],
          },
        ],
        'timeout': 5,
        'extensions': {
          'credProps': true,
          'prf': {
            'eval': {'first': 'AQ', 'second': 'Ag=='},
            'evalByCredential': {
              'BwgJ': {'first': 'Aw'},
            },
          },
        },
      };
      final out = WebAuthnCodec.decodeCreationOptions(input);
      expect(out['challenge'], Uint8List.fromList([1, 2, 3]));
      expect((out['user'] as Map)['id'], Uint8List.fromList([4, 5, 6]));
      expect((out['user'] as Map)['name'], 'n');
      final ex = (out['excludeCredentials'] as List).single as Map;
      expect(ex['id'], Uint8List.fromList([7, 8, 9]));
      expect(ex['transports'], ['usb']);
      final prf = (out['extensions'] as Map)['prf'] as Map;
      expect((prf['eval'] as Map)['first'], Uint8List.fromList([1]));
      expect((prf['eval'] as Map)['second'], Uint8List.fromList([2]));
      expect(
        ((prf['evalByCredential'] as Map)['BwgJ'] as Map)['first'],
        Uint8List.fromList([3]),
      );
      expect((out['extensions'] as Map)['credProps'], true);
      expect(out['timeout'], 5);
      // input not mutated
      expect(input['challenge'], 'AQID');
    });

    test('request: binary paths become bytes', () {
      final out = WebAuthnCodec.decodeRequestOptions({
        'challenge': 'AQID',
        'rpId': 'example.com',
        'allowCredentials': [
          {'id': 'BAUG', 'type': 'public-key'},
        ],
        'extensions': {
          'appid': 'https://x',
          'prf': {
            'eval': {'first': 'AQ'},
            'evalByCredential': {
              'BAUG': {'first': 'Ag', 'second': 'Aw'},
            },
          },
          'largeBlob': {'write': 'AQIDBA'},
        },
      });
      expect(out['challenge'], Uint8List.fromList([1, 2, 3]));
      expect(
        ((out['allowCredentials'] as List).single as Map)['id'],
        Uint8List.fromList([4, 5, 6]),
      );
      final ext = out['extensions'] as Map;
      expect(ext['appid'], 'https://x');
      expect(
        (ext['largeBlob'] as Map)['write'],
        Uint8List.fromList([1, 2, 3, 4]),
      );
      final byCred = (ext['prf'] as Map)['evalByCredential'] as Map;
      expect((byCred['BAUG'] as Map)['second'], Uint8List.fromList([3]));
    });

    test('padded and unpadded input both work', () {
      for (final s in ['AQIDBA', 'AQIDBA==']) {
        final out = WebAuthnCodec.decodeRequestOptions({
          'challenge': s,
          'rpId': 'x',
        });
        expect(out['challenge'], Uint8List.fromList([1, 2, 3, 4]));
      }
    });

    test('standard base64 chars are accepted on decode', () {
      final out = WebAuthnCodec.decodeRequestOptions({'challenge': '+/+/'});
      expect(out['challenge'], Uint8List.fromList([0xfb, 0xff, 0xbf]));
    });

    test('invalid base64url throws invalidFormat', () {
      expect(
        () => WebAuthnCodec.decodeRequestOptions({'challenge': '!!!!'}),
        throwsPasskey(PasskeyErrorType.invalidFormat),
      );
      expect(
        () => WebAuthnCodec.decodeCreationOptions({
          'challenge': 'AQID',
          'user': {'id': 'a'},
        }),
        throwsPasskey(PasskeyErrorType.invalidFormat),
      );
    });
  });

  group('parse responses', () {
    Map<String, Object?> regJson() => {
      'id': 'cred-id',
      'rawId': 'cmF3',
      'type': 'public-key',
      'authenticatorAttachment': 'platform',
      'response': {
        'clientDataJSON': 'Y2Rq',
        'attestationObject': 'YW8',
        'transports': ['internal', 'hybrid'],
        'publicKey': 'cGs',
        'publicKeyAlgorithm': -7,
        'authenticatorData': 'YWQ',
      },
      'clientExtensionResults': {
        'credProps': {'rk': true},
        'prf': {
          'enabled': true,
          'results': {'first': 'cjE', 'second': 'cjI'},
        },
        'largeBlob': {'supported': true},
      },
    };

    test('registration', () {
      final r = WebAuthnCodec.parseRegistrationResponse(regJson());
      expect(r.id, 'cred-id');
      expect(r.rawId, 'cmF3');
      expect(r.type, 'public-key');
      expect(r.authenticatorAttachment, 'platform');
      expect(r.username, 'username');
      expect(r.response.clientDataJSON, 'Y2Rq');
      expect(r.response.attestationObject, 'YW8');
      expect(r.response.transports, ['internal', 'hybrid']);
      expect(r.response.publicKey, 'cGs');
      expect(r.response.publicKeyAlgorithm, -7);
      expect(r.response.authenticatorData, 'YWQ');
      expect(r.clientExtensionResults.credProps!.rk, isTrue);
      expect(r.clientExtensionResults.prf!.enabled, isTrue);
      expect(r.clientExtensionResults.prf!.results, {
        'first': 'cjE',
        'second': 'cjI',
      });
      expect(r.clientExtensionResults.largeBlob!.supported, isTrue);
      expect(
        WebAuthnCodec.parseRegistrationResponse(
          regJson(),
          username: 'bob',
        ).username,
        'bob',
      );
    });

    test('registration without extension results', () {
      final j = regJson()..remove('clientExtensionResults');
      final r = WebAuthnCodec.parseRegistrationResponse(j);
      expect(r.clientExtensionResults.credProps, isNull);
      expect(r.clientExtensionResults.prf, isNull);
    });

    test('registration missing clientDataJSON -> invalidResponse', () {
      final j = regJson();
      (j['response'] as Map).remove('clientDataJSON');
      expect(
        () => WebAuthnCodec.parseRegistrationResponse(j),
        throwsPasskey(PasskeyErrorType.invalidResponse),
      );
    });

    Map<String, Object?> authJson() => {
      'id': 'cred-id',
      'rawId': 'cmF3',
      'type': 'public-key',
      'response': {
        'clientDataJSON': 'Y2Rq',
        'authenticatorData': 'YWQ',
        'signature': 'c2ln',
        'userHandle': null,
      },
      'clientExtensionResults': {
        'appid': true,
        'prf': {
          'results': {'first': 'cjE'},
        },
        'largeBlob': {'blob': 'AQIDBA', 'written': false},
      },
    };

    test('authentication', () {
      final r = WebAuthnCodec.parseAuthenticationResponse(authJson());
      expect(r.id, 'cred-id');
      expect(r.rawId, 'cmF3');
      expect(r.type, 'public-key');
      expect(r.authenticatorAttachment, isNull);
      expect(r.username, '');
      expect(r.response.clientDataJSON, 'Y2Rq');
      expect(r.response.authenticatorData, 'YWQ');
      expect(r.response.signature, 'c2ln');
      expect(r.response.userHandle, isNull);
      expect(r.clientExtensionResults!.appid, isTrue);
      expect(r.clientExtensionResults!.prf!.results, {'first': 'cjE'});
      expect(r.clientExtensionResults!.prf!.enabled, isNull);
      expect(
        r.clientExtensionResults!.largeBlob!.blob,
        Uint8List.fromList([1, 2, 3, 4]),
      );
      expect(r.clientExtensionResults!.largeBlob!.written, isFalse);
    });

    test('authentication userHandle and missing fields', () {
      final j = authJson();
      (j['response'] as Map)['userHandle'] = 'dWg';
      expect(
        WebAuthnCodec.parseAuthenticationResponse(j).response.userHandle,
        'dWg',
      );
      final bad = authJson();
      (bad['response'] as Map).remove('signature');
      expect(
        () => WebAuthnCodec.parseAuthenticationResponse(bad),
        throwsPasskey(PasskeyErrorType.invalidResponse),
      );
      final noResp = authJson()..remove('response');
      expect(
        () => WebAuthnCodec.parseAuthenticationResponse(noResp),
        throwsPasskey(PasskeyErrorType.invalidResponse),
      );
    });
  });

  group('mapDomException', () {
    PasskeyErrorType map(String n, WebAuthnOp op) =>
        WebAuthnCodec.mapDomException(n, 'msg', op: op).errorType;

    test('per-op mapping', () {
      const expected = {
        // name: [create, get, conditionalCreate]
        'NotAllowedError': [
          PasskeyErrorType.userCancelled,
          PasskeyErrorType.userCancelled,
          PasskeyErrorType.conditionalCreateNotPerformed,
        ],
        'AbortError': [
          PasskeyErrorType.userCancelled,
          PasskeyErrorType.userCancelled,
          PasskeyErrorType.conditionalCreateNotPerformed,
        ],
        'InvalidStateError': [
          PasskeyErrorType.excludeCredentialsMatch,
          PasskeyErrorType.webauthnError,
          PasskeyErrorType.excludeCredentialsMatch,
        ],
        'SecurityError': [
          PasskeyErrorType.securityViolation,
          PasskeyErrorType.securityViolation,
          PasskeyErrorType.securityViolation,
        ],
        'NotSupportedError': [
          PasskeyErrorType.operationNotSupported,
          PasskeyErrorType.operationNotSupported,
          PasskeyErrorType.operationNotSupported,
        ],
        'TypeError': [
          PasskeyErrorType.invalidParameters,
          PasskeyErrorType.invalidParameters,
          PasskeyErrorType.invalidParameters,
        ],
        'EncodingError': [
          PasskeyErrorType.invalidParameters,
          PasskeyErrorType.invalidParameters,
          PasskeyErrorType.invalidParameters,
        ],
        'WeirdError': [
          PasskeyErrorType.webauthnError,
          PasskeyErrorType.webauthnError,
          PasskeyErrorType.webauthnError,
        ],
      };
      expected.forEach((name, types) {
        for (final op in WebAuthnOp.values.where(
          (o) => o != WebAuthnOp.signal,
        )) {
          expect(map(name, op), types[op.index], reason: '$name / $op');
        }
      });
    });

    test('signal op maps only Security/NotSupported/TypeError', () {
      const expected = {
        'SecurityError': PasskeyErrorType.securityViolation,
        'NotSupportedError': PasskeyErrorType.operationNotSupported,
        'TypeError': PasskeyErrorType.invalidParameters,
        'NotAllowedError': PasskeyErrorType.webauthnError,
        'AbortError': PasskeyErrorType.webauthnError,
        'InvalidStateError': PasskeyErrorType.webauthnError,
        'EncodingError': PasskeyErrorType.webauthnError,
        'WeirdError': PasskeyErrorType.webauthnError,
      };
      expected.forEach((name, type) {
        expect(map(name, WebAuthnOp.signal), type, reason: name);
      });
    });

    test('keeps message and details', () {
      final e = WebAuthnCodec.mapDomException(
        'SecurityError',
        'bad rp id',
        op: WebAuthnOp.get,
      );
      expect(e.message, 'bad rp id');
      expect(e.details, 'SecurityError');
    });
  });
}
