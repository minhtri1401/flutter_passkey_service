import 'package:flutter_passkey_service/flutter_passkey_service.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_passkey_service/flutter_passkey_service_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakeRegisterResponse implements CreatePasskeyResponseData {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthResponse implements GetPasskeyAuthenticationResponseData {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePlatform extends FlutterPasskeyServicePlatform
    with MockPlatformInterfaceMixin {
  RegisterGenerateOptionData? registerArg;
  AuthGenerateOptionResponseData? authArg;
  final registerResult = _FakeRegisterResponse();
  final authResult = _FakeAuthResponse();
  Object? error;

  @override
  Future<CreatePasskeyResponseData> register(
    RegisterGenerateOptionData options,
  ) async {
    registerArg = options;
    if (error != null) throw error!;
    return registerResult;
  }

  @override
  Future<GetPasskeyAuthenticationResponseData> authenticate(
    AuthGenerateOptionResponseData request,
  ) async {
    authArg = request;
    if (error != null) throw error!;
    return authResult;
  }
}

void main() {
  final original = FlutterPasskeyServicePlatform.instance;
  late _FakePlatform fake;

  setUp(() {
    fake = _FakePlatform();
    FlutterPasskeyServicePlatform.instance = fake;
  });

  tearDown(() {
    FlutterPasskeyServicePlatform.instance = original;
  });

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

  test('register delegates to platform instance', () async {
    final result = await FlutterPasskeyService.register(regOptions);
    expect(identical(fake.registerArg, regOptions), isTrue);
    expect(identical(result, fake.registerResult), isTrue);
  });

  test('authenticate delegates to platform instance', () async {
    final result = await FlutterPasskeyService.authenticate(authOptions);
    expect(identical(fake.authArg, authOptions), isTrue);
    expect(identical(result, fake.authResult), isTrue);
  });

  test('register propagates PasskeyException unchanged', () async {
    final ex = PasskeyException(
      errorType: PasskeyErrorType.invalidParameters,
      message: 'm',
      details: 'd',
    );
    fake.error = ex;
    await expectLater(
      FlutterPasskeyService.register(regOptions),
      throwsA(same(ex)),
    );
  });

  test('authenticate propagates PasskeyException unchanged', () async {
    final ex = PasskeyException(
      errorType: PasskeyErrorType.invalidParameters,
      message: 'm',
      details: 'd',
    );
    fake.error = ex;
    await expectLater(
      FlutterPasskeyService.authenticate(authOptions),
      throwsA(same(ex)),
    );
  });
}
