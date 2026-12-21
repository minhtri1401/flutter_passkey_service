import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_passkey_service/flutter_passkey_service.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_passkey_service/flutter_passkey_service_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MethodChannelFlutterPasskeyService platform =
      MethodChannelFlutterPasskeyService();
  const MethodChannel channel = MethodChannel('flutter_passkey_service');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          return '42';
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('getPlatformVersion', () async {
    expect(await platform.getPlatformVersion(), '42');
  });

  hostApiErrorTests();
}

class _ThrowingHostApi implements PasskeyHostApi {
  _ThrowingHostApi(this.error);
  final Object error;

  @override
  Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) async => throw error;

  @override
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) async => throw error;

  @override
  Future<ClientCapabilities> getClientCapabilities() async => throw error;

  @override
  Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) async => throw error;

  @override
  Future<void> signalUnknownCredential(
    String rpId,
    String credentialId,
  ) async => throw error;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingHostApi implements PasskeyHostApi {
  final calls = <String, List<Object?>>{};

  @override
  Future<void> signalUnknownCredential(String rpId, String credentialId) async {
    calls['signalUnknownCredential'] = [rpId, credentialId];
  }

  @override
  Future<void> signalAllAcceptedCredentials(
    String rpId,
    String userId,
    List<String> allAcceptedCredentialIds,
  ) async {
    calls['signalAllAcceptedCredentials'] = [
      rpId,
      userId,
      allAcceptedCredentialIds,
    ];
  }

  @override
  Future<void> signalCurrentUserDetails(
    String rpId,
    String userId,
    String name,
    String displayName,
  ) async {
    calls['signalCurrentUserDetails'] = [rpId, userId, name, displayName];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void hostApiErrorTests() {
  final regOptions = FlutterPasskeyService.createRegistrationOptions(
    challenge: 'c',
    rpName: 'rp',
    rpId: 'example.com',
    userId: 'dXNlcg',
    username: 'u',
  );
  final authOptions = FlutterPasskeyService.createAuthenticationOptions(
    challenge: 'c',
    rpId: 'example.com',
  );
  final passkeyEx = PasskeyException(
    errorType: PasskeyErrorType.invalidParameters,
    message: 'm',
    details: 'd',
  );

  group('MethodChannelFlutterPasskeyService error unwrapping', () {
    test(
      'register unwraps PlatformException(details: PasskeyException)',
      () async {
        final p = MethodChannelFlutterPasskeyService(
          hostApi: _ThrowingHostApi(
            PlatformException(code: 'x', details: passkeyEx),
          ),
        );
        await expectLater(p.register(regOptions), throwsA(same(passkeyEx)));
      },
    );

    test(
      'authenticate unwraps PlatformException(details: PasskeyException)',
      () async {
        final p = MethodChannelFlutterPasskeyService(
          hostApi: _ThrowingHostApi(
            PlatformException(code: 'x', details: passkeyEx),
          ),
        );
        await expectLater(
          p.authenticate(authOptions),
          throwsA(same(passkeyEx)),
        );
      },
    );

    test('register rethrows other PlatformException unchanged', () async {
      final e = PlatformException(code: 'other', details: 'plain');
      final p = MethodChannelFlutterPasskeyService(
        hostApi: _ThrowingHostApi(e),
      );
      await expectLater(p.register(regOptions), throwsA(same(e)));
    });

    test('authenticate rethrows other PlatformException unchanged', () async {
      final e = PlatformException(code: 'other', details: 'plain');
      final p = MethodChannelFlutterPasskeyService(
        hostApi: _ThrowingHostApi(e),
      );
      await expectLater(p.authenticate(authOptions), throwsA(same(e)));
    });

    test(
      'getClientCapabilities unwraps PlatformException(details: PasskeyException)',
      () async {
        final p = MethodChannelFlutterPasskeyService(
          hostApi: _ThrowingHostApi(
            PlatformException(code: 'x', details: passkeyEx),
          ),
        );
        await expectLater(p.getClientCapabilities(), throwsA(same(passkeyEx)));
      },
    );

    test(
      'registerConditionally unwraps PlatformException(details: PasskeyException)',
      () async {
        final p = MethodChannelFlutterPasskeyService(
          hostApi: _ThrowingHostApi(
            PlatformException(code: 'x', details: passkeyEx),
          ),
        );
        await expectLater(
          p.registerConditionally(regOptions),
          throwsA(same(passkeyEx)),
        );
      },
    );

    test(
      'registerConditionally rethrows other PlatformException unchanged',
      () async {
        final e = PlatformException(code: 'other', details: 'plain');
        final p = MethodChannelFlutterPasskeyService(
          hostApi: _ThrowingHostApi(e),
        );
        await expectLater(
          p.registerConditionally(regOptions),
          throwsA(same(e)),
        );
      },
    );

    test('signalUnknownCredential forwards arguments', () async {
      final api = _RecordingHostApi();
      final p = MethodChannelFlutterPasskeyService(hostApi: api);
      await p.signalUnknownCredential(rpId: 'example.com', credentialId: 'cid');
      expect(api.calls['signalUnknownCredential'], ['example.com', 'cid']);
    });

    test('signalAllAcceptedCredentials forwards arguments', () async {
      final api = _RecordingHostApi();
      final p = MethodChannelFlutterPasskeyService(hostApi: api);
      await p.signalAllAcceptedCredentials(
        rpId: 'example.com',
        userId: 'uid',
        allAcceptedCredentialIds: ['a', 'b'],
      );
      expect(api.calls['signalAllAcceptedCredentials'], [
        'example.com',
        'uid',
        ['a', 'b'],
      ]);
    });

    test('signalCurrentUserDetails forwards arguments', () async {
      final api = _RecordingHostApi();
      final p = MethodChannelFlutterPasskeyService(hostApi: api);
      await p.signalCurrentUserDetails(
        rpId: 'example.com',
        userId: 'uid',
        name: 'n',
        displayName: 'dn',
      );
      expect(api.calls['signalCurrentUserDetails'], [
        'example.com',
        'uid',
        'n',
        'dn',
      ]);
    });

    test(
      'signalUnknownCredential unwraps PlatformException(details: PasskeyException)',
      () async {
        final p = MethodChannelFlutterPasskeyService(
          hostApi: _ThrowingHostApi(
            PlatformException(code: 'x', details: passkeyEx),
          ),
        );
        await expectLater(
          p.signalUnknownCredential(rpId: 'example.com', credentialId: 'cid'),
          throwsA(same(passkeyEx)),
        );
      },
    );
  });
}
