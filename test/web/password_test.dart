@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_passkey_service/flutter_passkey_service_web.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

// Decision D4: on web, signIn is passkey-only and savePassword is unsupported.
// The browser PasswordCredential API is never used.

JSAny? _js(String script) =>
    globalContext.callMethod<JSAny?>('eval'.toJS, script.toJS);

Matcher _throwsType(PasskeyErrorType t) =>
    throwsA(isA<PasskeyException>().having((e) => e.errorType, 'errorType', t));

AuthGenerateOptionResponseData _request() => AuthGenerateOptionResponseData(
  challenge: 'Yw',
  rpId: 'localhost',
  allowCredentials: [],
  userVerification: 'preferred',
);

// A get() assertion whose toJSON yields the WebAuthn assertion shape.
const _assertionJson = '''{
  id: 'abc', rawId: 'YWJj', type: 'public-key',
  response: {clientDataJSON: 'Y2Rq', authenticatorData: 'Aw',
    signature: 'BA', userHandle: 'BQ'},
  clientExtensionResults: {},
}''';

void main() {
  late JSAny? originalPkc;
  late JSObject credentials;
  late FlutterPasskeyServiceWeb plugin;

  setUp(() {
    originalPkc = globalContext['PublicKeyCredential'];
    credentials = web.window.navigator.credentials as JSObject;
    plugin = FlutterPasskeyServiceWeb();
    // Without parse statics the Dart decoder is used, as in the other web tests.
    _js('globalThis.PublicKeyCredential = {}');
  });

  tearDown(() {
    globalContext['PublicKeyCredential'] = originalPkc;
    credentials.delete('get'.toJS);
  });

  void stubGet() {
    _js('''(() => {
      navigator.credentials.get = function () {
        return Promise.resolve({toJSON: () => ($_assertionJson)});
      };
    })()''');
  }

  group('signIn (passkey only)', () {
    test('passkey path returns a passkey response and no password', () async {
      stubGet();
      final r = await plugin.signIn(passkey: _request(), password: true);
      expect(r.passkey, isNotNull);
      expect(r.passkey!.id, 'abc');
      expect(r.password, isNull);
    });

    test('no passkey request throws platformNotSupported', () async {
      await expectLater(
        plugin.signIn(passkey: null, password: true),
        _throwsType(PasskeyErrorType.platformNotSupported),
      );
    });

    test(
      'the platformNotSupported message says passwords are unsupported',
      () async {
        await expectLater(
          plugin.signIn(passkey: null, password: true),
          throwsA(
            isA<PasskeyException>().having(
              (e) => e.message,
              'message',
              contains('not supported on web'),
            ),
          ),
        );
      },
    );
  });

  test('savePassword throws platformNotSupported', () async {
    await expectLater(
      plugin.savePassword(
        SavePasswordRequest(
          username: 'alice',
          password: 'secret',
          domain: 'localhost',
        ),
      ),
      _throwsType(PasskeyErrorType.platformNotSupported),
    );
  });

  test('client capabilities report no password support', () async {
    final c = await plugin.getClientCapabilities();
    expect(c.passwordSignIn, isFalse);
    expect(c.passwordSave, isFalse);
  });
}
