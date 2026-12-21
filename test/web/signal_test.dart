@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_passkey_service/flutter_passkey_service_web.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_test/flutter_test.dart';

JSObject _promiseStatic() => globalContext['Promise'] as JSObject;

JSAny _resolved() => _promiseStatic().callMethod<JSAny>('resolve'.toJS);

JSAny _rejected(JSAny reason) =>
    _promiseStatic().callMethod<JSAny>('reject'.toJS, reason);

JSAny _domException(String name, String message) =>
    (globalContext['DOMException'] as JSFunction).callAsConstructor<JSAny>(
      message.toJS,
      name.toJS,
    );

JSAny _typeError(String message) => (globalContext['TypeError'] as JSFunction)
    .callAsConstructor<JSAny>(message.toJS);

typedef _Call = Future<void> Function(FlutterPasskeyServiceWeb w);

final _calls = <String, _Call>{
  'signalUnknownCredential': (w) =>
      w.signalUnknownCredential(rpId: 'example.com', credentialId: 'Y3JlZA'),
  'signalAllAcceptedCredentials': (w) => w.signalAllAcceptedCredentials(
    rpId: 'example.com',
    userId: 'dXNlcg',
    allAcceptedCredentialIds: ['YQ', 'Yg'],
  ),
  'signalCurrentUserDetails': (w) => w.signalCurrentUserDetails(
    rpId: 'example.com',
    userId: 'dXNlcg',
    name: 'bob',
    displayName: 'Bob',
  ),
};

Future<void> _expectType(
  Future<void> Function() f,
  PasskeyErrorType type,
) async {
  try {
    await f();
    fail('expected PasskeyException');
  } on PasskeyException catch (e) {
    expect(e.errorType, type);
  }
}

void main() {
  late JSAny? original;
  late FlutterPasskeyServiceWeb web;
  setUp(() {
    original = globalContext['PublicKeyCredential'];
    web = FlutterPasskeyServiceWeb();
  });
  tearDown(() => globalContext['PublicKeyCredential'] = original);

  for (final entry in _calls.entries) {
    final method = entry.key;
    group(method, () {
      test('platformNotSupported when PublicKeyCredential is missing', () {
        globalContext['PublicKeyCredential'] = null;
        return _expectType(
          () => entry.value(web),
          PasskeyErrorType.platformNotSupported,
        );
      });

      test('platformNotSupported when the static is missing', () {
        globalContext['PublicKeyCredential'] = JSObject();
        return _expectType(
          () => entry.value(web),
          PasskeyErrorType.platformNotSupported,
        );
      });

      test('maps SecurityError to securityViolation', () {
        final pkc = JSObject();
        pkc.setProperty(
          method.toJS,
          ((JSAny? _) => _rejected(
            _domException('SecurityError', 'nope'),
          )).toJS,
        );
        globalContext['PublicKeyCredential'] = pkc;
        return _expectType(
          () => entry.value(web),
          PasskeyErrorType.securityViolation,
        );
      });

      test('maps TypeError to invalidParameters', () {
        final pkc = JSObject();
        pkc.setProperty(
          method.toJS,
          ((JSAny? _) => _rejected(_typeError('bad'))).toJS,
        );
        globalContext['PublicKeyCredential'] = pkc;
        return _expectType(
          () => entry.value(web),
          PasskeyErrorType.invalidParameters,
        );
      });

      test('maps NotAllowedError to webauthnError, not userCancelled', () {
        final pkc = JSObject();
        pkc.setProperty(
          method.toJS,
          ((JSAny? _) => _rejected(_domException('NotAllowedError', 'x'))).toJS,
        );
        globalContext['PublicKeyCredential'] = pkc;
        return _expectType(
          () => entry.value(web),
          PasskeyErrorType.webauthnError,
        );
      });
    });
  }

  Future<JSObject> record(String method, _Call call) async {
    JSObject? seen;
    var argc = -1;
    final pkc = JSObject();
    pkc.setProperty(
      method.toJS,
      ((JSAny? a, [JSAny? b]) {
        seen = a as JSObject?;
        argc = b == null ? 1 : 2;
        return _resolved();
      }).toJS,
    );
    globalContext['PublicKeyCredential'] = pkc;
    await call(web);
    expect(argc, 1);
    return seen!;
  }

  test('signalUnknownCredential passes the options object', () async {
    final o = await record(
      'signalUnknownCredential',
      _calls['signalUnknownCredential']!,
    );
    expect(
      (globalContext['Object'] as JSObject)
          .callMethod<JSArray<JSString>>('keys'.toJS, o)
          .toDart
          .map((e) => e.toDart)
          .toSet(),
      {'rpId', 'credentialId'},
    );
    expect((o['rpId'] as JSString).toDart, 'example.com');
    expect((o['credentialId'] as JSString).toDart, 'Y3JlZA');
  });

  test('signalAllAcceptedCredentials passes ids as an array', () async {
    final o = await record(
      'signalAllAcceptedCredentials',
      _calls['signalAllAcceptedCredentials']!,
    );
    expect(
      (globalContext['Object'] as JSObject)
          .callMethod<JSArray<JSString>>('keys'.toJS, o)
          .toDart
          .map((e) => e.toDart)
          .toSet(),
      {'rpId', 'userId', 'allAcceptedCredentialIds'},
    );
    expect((o['userId'] as JSString).toDart, 'dXNlcg');
    final ids = o['allAcceptedCredentialIds'] as JSArray;
    expect(ids.toDart.map((e) => (e as JSString).toDart), ['YQ', 'Yg']);
  });

  test('signalCurrentUserDetails passes user details', () async {
    final o = await record(
      'signalCurrentUserDetails',
      _calls['signalCurrentUserDetails']!,
    );
    expect(
      (globalContext['Object'] as JSObject)
          .callMethod<JSArray<JSString>>('keys'.toJS, o)
          .toDart
          .map((e) => e.toDart)
          .toSet(),
      {'rpId', 'userId', 'name', 'displayName'},
    );
    expect((o['name'] as JSString).toDart, 'bob');
    expect((o['displayName'] as JSString).toDart, 'Bob');
  });

  // Not covered: "a pending registerConditionally is not aborted by a signal".
  // It needs stubbing navigator.credentials and capability probing; the impl
  // simply never touches _epoch/_pendingConditional.
}
