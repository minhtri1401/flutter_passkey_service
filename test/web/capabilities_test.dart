@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_passkey_service/flutter_passkey_service_web.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

JSAny? _js(String script) =>
    globalContext.callMethod<JSAny?>('eval'.toJS, script.toJS);

RegisterGenerateOptionData _options() => RegisterGenerateOptionData(
  challenge: 'Yw',
  rp: RegisterGenerateOptionRp(name: 'x', id: 'localhost'),
  user: RegisterGenerateOptionUser(id: 'dQ', name: 'alice'),
  pubKeyCredParams: [],
  attestation: 'none',
  excludeCredentials: [],
  extensions: RegisterGenerateOptionExtension(credProps: false),
);

Matcher _throwsType(PasskeyErrorType t) =>
    throwsA(isA<PasskeyException>().having((e) => e.errorType, 'errorType', t));

int _count(String name) =>
    (_js('globalThis.__calls.$name.length') as JSNumber).toDartInt;

void main() {
  late JSAny? originalPkc;
  late JSObject credentials;
  late FlutterPasskeyServiceWeb plugin;

  setUp(() {
    originalPkc = globalContext['PublicKeyCredential'];
    credentials = web.window.navigator.credentials as JSObject;
    plugin = FlutterPasskeyServiceWeb();
    _js('globalThis.__calls = {create: [], get: [], parse: []}');
  });

  tearDown(() {
    globalContext['PublicKeyCredential'] = originalPkc;
    credentials.delete('create'.toJS);
    credentials.delete('get'.toJS);
    globalContext.delete('__calls'.toJS);
  });

  void stubPkc(String body) => _js('globalThis.PublicKeyCredential = $body');

  group('getClientCapabilities', () {
    test('maps the static getClientCapabilities result', () async {
      stubPkc('''{
        getClientCapabilities: () => Promise.resolve({
          conditionalCreate: true,
          passkeyPlatformAuthenticator: false,
          'extension:prf': true,
          hybridTransport: 'yes',
        }),
      }''');
      final c = await plugin.getClientCapabilities();
      expect(c.conditionalCreate, isTrue);
      expect(c.passkeyPlatformAuthenticator, isFalse);
      expect(c.prf, isTrue);
      expect(c.hybridTransport, isNull); // non-bool
      expect(c.largeBlob, isNull);
      expect(c.conditionalGet, isNull);
      expect(c.securityKey, isNull);
      expect(c.signalUnknownCredential, isNull);
      expect(c.passwordSignIn, isFalse);
      expect(c.passwordSave, isFalse);
    });

    test('falls back to legacy probes when the static is absent', () async {
      stubPkc('''{
        isUserVerifyingPlatformAuthenticatorAvailable: () => Promise.resolve(true),
        isConditionalMediationAvailable: () => Promise.resolve(false),
        signalUnknownCredential: () => {},
      }''');
      final c = await plugin.getClientCapabilities();
      expect(c.passkeyPlatformAuthenticator, isTrue);
      expect(c.conditionalGet, isFalse);
      expect(c.signalUnknownCredential, isTrue);
      expect(c.signalAllAcceptedCredentials, isFalse);
      expect(c.signalCurrentUserDetails, isFalse);
      expect(c.conditionalCreate, isNull);
      expect(c.prf, isNull);
      expect(c.largeBlob, isNull);
      expect(c.hybridTransport, isNull);
      expect(c.passwordSignIn, isFalse);
    });

    test('fallback leaves conditionalGet null when probe is absent', () async {
      stubPkc('{}');
      final c = await plugin.getClientCapabilities();
      expect(c.passkeyPlatformAuthenticator, isNull);
      expect(c.conditionalGet, isNull);
    });

    test('rejecting static falls back', () async {
      stubPkc('''{
        getClientCapabilities: () => Promise.reject(new Error('x')),
        isUserVerifyingPlatformAuthenticatorAvailable: () => Promise.resolve(true),
      }''');
      final c = await plugin.getClientCapabilities();
      expect(c.passkeyPlatformAuthenticator, isTrue);
      expect(c.conditionalCreate, isNull);
    });

    test('everything false without PublicKeyCredential', () async {
      globalContext['PublicKeyCredential'] = null;
      final c = await plugin.getClientCapabilities();
      for (final v in [
        c.passkeyPlatformAuthenticator,
        c.securityKey,
        c.hybridTransport,
        c.conditionalCreate,
        c.conditionalGet,
        c.prf,
        c.largeBlob,
        c.signalUnknownCredential,
        c.signalAllAcceptedCredentials,
        c.signalCurrentUserDetails,
        c.passwordSignIn,
        c.passwordSave,
      ]) {
        expect(v, isFalse);
      }
    });
  });

  // Installs navigator.credentials.create/get stubs. A call without a
  // mediation resolves with [resolveWith]; a conditional one stays pending
  // until its signal aborts.
  void stubCredentials({String resolveWith = 'null'}) {
    _js('''(() => {
      const mk = (name) => function (o) {
        globalThis.__calls[name].push({
          mediation: o.mediation,
          hasSignal: !!o.signal,
        });
        return new Promise((resolve, reject) => {
          if (o.mediation === 'conditional') {
            o.signal.addEventListener('abort', () =>
              reject(new DOMException('aborted', 'AbortError')));
          } else {
            resolve($resolveWith);
          }
        });
      };
      navigator.credentials.create = mk('create');
      navigator.credentials.get = mk('get');
    })()''');
  }

  const credJson = '''{
    id: 'abc', rawId: 'YWJj', type: 'public-key',
    response: {clientDataJSON: 'Y2Rq', attestationObject: 'YW8',
      transports: ['internal']},
    clientExtensionResults: {},
  }''';

  group('registerConditionally', () {
    test(
      'unsupported browser: platformNotSupported, create untouched',
      () async {
        stubPkc('''{
        getClientCapabilities: () => Promise.resolve({conditionalCreate: false}),
      }''');
        stubCredentials();
        await expectLater(
          plugin.registerConditionally(_options()),
          _throwsType(PasskeyErrorType.platformNotSupported),
        );
        expect(_count('create'), 0);
      },
    );

    test('unknown conditionalCreate also refuses', () async {
      stubPkc('{}');
      stubCredentials();
      await expectLater(
        plugin.registerConditionally(_options()),
        _throwsType(PasskeyErrorType.platformNotSupported),
      );
      expect(_count('create'), 0);
    });

    test('modal register aborts the pending conditional request', () async {
      stubPkc('''{
        getClientCapabilities: () => Promise.resolve({conditionalCreate: true}),
      }''');
      stubCredentials(resolveWith: '{toJSON: () => ($credJson)}');
      final pending = plugin.registerConditionally(_options());
      final pendingResult = expectLater(
        pending,
        _throwsType(PasskeyErrorType.conditionalCreateNotPerformed),
      );
      // Let the capability probe finish and create be called.
      while (_count('create') == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final modal = await plugin.register(_options());
      await pendingResult;
      expect(modal.id, 'abc');
      expect(_count('create'), 2);
      expect(
        (_js('globalThis.__calls.create[0].mediation') as JSString).toDart,
        'conditional',
      );
      expect(
        (_js("typeof globalThis.__calls.create[1].mediation") as JSString)
            .toDart,
        'undefined',
      );
    });

    test('authenticate also aborts the pending conditional request', () async {
      stubPkc('''{
        getClientCapabilities: () => Promise.resolve({conditionalCreate: true}),
      }''');
      stubCredentials();
      final pending = plugin.registerConditionally(_options());
      final pendingResult = expectLater(
        pending,
        _throwsType(PasskeyErrorType.conditionalCreateNotPerformed),
      );
      while (_count('create') == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      // The get stub resolves null; the abort is what matters here.
      final auth = AuthGenerateOptionResponseData(
        challenge: 'Yw',
        rpId: 'localhost',
        allowCredentials: [],
        userVerification: 'preferred',
      );
      await expectLater(
        plugin.authenticate(auth),
        _throwsType(PasskeyErrorType.invalidResponse),
      );
      await pendingResult;
    });

    test('a newer registerConditionally replaces the older one', () async {
      stubPkc('''{
        getClientCapabilities: () => Promise.resolve({conditionalCreate: true}),
      }''');
      stubCredentials();
      final first = plugin.registerConditionally(_options());
      final firstResult = expectLater(
        first,
        _throwsType(PasskeyErrorType.conditionalCreateNotPerformed),
      );
      while (_count('create') == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final second = plugin.registerConditionally(_options());
      final secondResult = expectLater(
        second,
        _throwsType(PasskeyErrorType.conditionalCreateNotPerformed),
      );
      await firstResult;
      while (_count('create') < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      // Abort the second through a modal call.
      await plugin.register(_options()).then((_) {}, onError: (_) {});
      await secondResult;
    });
  });

  group('end to end through stubbed credentials', () {
    test('null credential -> invalidResponse', () async {
      stubPkc('{}');
      stubCredentials();
      await expectLater(
        plugin.register(_options()),
        _throwsType(PasskeyErrorType.invalidResponse),
      );
    });

    test('credential with toJSON -> response with username', () async {
      stubPkc('{}');
      stubCredentials(resolveWith: '{toJSON: () => ($credJson)}');
      final r = await plugin.register(_options());
      expect(r.id, 'abc');
      expect(r.username, 'alice');
      expect(r.response.clientDataJSON, 'Y2Rq');
    });

    test('uses parse statics when present', () async {
      stubPkc('''{
        parseCreationOptionsFromJSON: (j) => {
          globalThis.__calls.parse.push('creation');
          return {challenge: new Uint8Array([1]), rp: {name: 'x'},
            user: {id: new Uint8Array([1]), name: 'a', displayName: 'a'},
            pubKeyCredParams: []};
        },
        parseRequestOptionsFromJSON: (j) => ({}),
      }''');
      stubCredentials(resolveWith: '{toJSON: () => ($credJson)}');
      await plugin.register(_options());
      expect(_count('parse'), 1);
    });

    test('falls back to the Dart decoder without parse statics', () async {
      stubPkc('{}');
      stubCredentials(resolveWith: '{toJSON: () => ($credJson)}');
      await plugin.register(_options());
      expect(_count('parse'), 0);
      expect(_count('create'), 1);
    });
  });
}
