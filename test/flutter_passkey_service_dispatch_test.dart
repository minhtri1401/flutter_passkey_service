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
  RegisterGenerateOptionData? conditionalArg;
  final conditionalResult = _FakeRegisterResponse();
  final capabilities = ClientCapabilities(prf: true, conditionalGet: false);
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

  @override
  Future<ClientCapabilities> getClientCapabilities() async {
    if (error != null) throw error!;
    return capabilities;
  }

  @override
  Future<CreatePasskeyResponseData> registerConditionally(
    RegisterGenerateOptionData options,
  ) async {
    conditionalArg = options;
    if (error != null) throw error!;
    return conditionalResult;
  }

  int signalCalls = 0;
  String? unknownRpId;
  String? unknownCredentialId;
  String? allRpId;
  String? allUserId;
  List<String>? allAcceptedIds;
  String? detailsRpId;
  String? detailsUserId;
  String? detailsName;
  String? detailsDisplayName;

  @override
  Future<void> signalUnknownCredential({
    required String rpId,
    required String credentialId,
  }) async {
    signalCalls++;
    unknownRpId = rpId;
    unknownCredentialId = credentialId;
  }

  @override
  Future<void> signalAllAcceptedCredentials({
    required String rpId,
    required String userId,
    required List<String> allAcceptedCredentialIds,
  }) async {
    signalCalls++;
    allRpId = rpId;
    allUserId = userId;
    allAcceptedIds = allAcceptedCredentialIds;
  }

  @override
  Future<void> signalCurrentUserDetails({
    required String rpId,
    required String userId,
    required String name,
    required String displayName,
  }) async {
    signalCalls++;
    detailsRpId = rpId;
    detailsUserId = userId;
    detailsName = name;
    detailsDisplayName = displayName;
  }
}

Matcher _passkeyError(PasskeyErrorType type, String details) =>
    isA<PasskeyException>()
        .having((e) => e.errorType, 'errorType', type)
        .having((e) => e.details, 'details', details);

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

  test('getClientCapabilities delegates to platform instance', () async {
    final result = await FlutterPasskeyService.getClientCapabilities();
    expect(identical(result, fake.capabilities), isTrue);
    expect(result.prf, true);
    expect(result.conditionalGet, false);
    expect(result.securityKey, isNull);
  });

  test('getClientCapabilities propagates PasskeyException unchanged', () async {
    final ex = PasskeyException(
      errorType: PasskeyErrorType.invalidParameters,
      message: 'm',
      details: 'd',
    );
    fake.error = ex;
    await expectLater(
      FlutterPasskeyService.getClientCapabilities(),
      throwsA(same(ex)),
    );
  });

  test('registerConditionally delegates to platform instance', () async {
    final result = await FlutterPasskeyService.registerConditionally(
      regOptions,
    );
    expect(identical(fake.conditionalArg, regOptions), isTrue);
    expect(identical(result, fake.conditionalResult), isTrue);
  });

  test('registerConditionally propagates PasskeyException unchanged', () async {
    final ex = PasskeyException(
      errorType: PasskeyErrorType.conditionalCreateNotPerformed,
      message: 'm',
      details: 'd',
    );
    fake.error = ex;
    await expectLater(
      FlutterPasskeyService.registerConditionally(regOptions),
      throwsA(same(ex)),
    );
  });

  test('signal statics forward exact arguments to platform', () async {
    await FlutterPasskeyService.signalUnknownCredential(
      rpId: 'example.com',
      credentialId: 'AQID',
    );
    expect(fake.unknownRpId, 'example.com');
    expect(fake.unknownCredentialId, 'AQID');

    await FlutterPasskeyService.signalAllAcceptedCredentials(
      rpId: 'example.com',
      userId: 'dXNlcg',
      allAcceptedCredentialIds: ['AQID', 'BAUG'],
    );
    expect(fake.allRpId, 'example.com');
    expect(fake.allUserId, 'dXNlcg');
    expect(fake.allAcceptedIds, ['AQID', 'BAUG']);

    await FlutterPasskeyService.signalCurrentUserDetails(
      rpId: 'example.com',
      userId: 'dXNlcg',
      name: 'user@example.com',
      displayName: 'User',
    );
    expect(fake.detailsRpId, 'example.com');
    expect(fake.detailsUserId, 'dXNlcg');
    expect(fake.detailsName, 'user@example.com');
    expect(fake.detailsDisplayName, 'User');
    expect(fake.signalCalls, 3);
  });

  test('signalUnknownCredential rejects non-base64url credentialId', () async {
    for (final bad in ['abc+/', '']) {
      await expectLater(
        FlutterPasskeyService.signalUnknownCredential(
          rpId: 'example.com',
          credentialId: bad,
        ),
        throwsA(_passkeyError(PasskeyErrorType.invalidFormat, 'credentialId')),
        reason: 'credentialId "$bad"',
      );
    }
    expect(fake.signalCalls, 0);
  });

  test('signalAllAcceptedCredentials reports the bad element index', () async {
    await expectLater(
      FlutterPasskeyService.signalAllAcceptedCredentials(
        rpId: 'example.com',
        userId: 'dXNlcg',
        allAcceptedCredentialIds: ['AQID', 'not base64!'],
      ),
      throwsA(
        _passkeyError(
          PasskeyErrorType.invalidFormat,
          'allAcceptedCredentialIds[1]',
        ),
      ),
    );
    expect(fake.signalCalls, 0);
  });

  test('signalAllAcceptedCredentials forwards an empty list', () async {
    await FlutterPasskeyService.signalAllAcceptedCredentials(
      rpId: 'example.com',
      userId: 'dXNlcg',
      allAcceptedCredentialIds: const [],
    );
    expect(fake.allAcceptedIds, isEmpty);
    expect(fake.signalCalls, 1);
  });

  test('signalCurrentUserDetails rejects non-base64url userId', () async {
    await expectLater(
      FlutterPasskeyService.signalCurrentUserDetails(
        rpId: 'example.com',
        userId: 'not base64!',
        name: 'n',
        displayName: 'd',
      ),
      throwsA(_passkeyError(PasskeyErrorType.invalidFormat, 'userId')),
    );
    expect(fake.signalCalls, 0);
  });

  test('signal statics reject an empty rpId', () async {
    await expectLater(
      FlutterPasskeyService.signalUnknownCredential(
        rpId: '',
        credentialId: 'AQID',
      ),
      throwsA(_passkeyError(PasskeyErrorType.invalidParameters, 'rpId')),
    );
    expect(fake.signalCalls, 0);
  });

  test('signal statics accept padded base64url', () async {
    await FlutterPasskeyService.signalUnknownCredential(
      rpId: 'example.com',
      credentialId: 'AQ==',
    );
    expect(fake.unknownCredentialId, 'AQ==');
    expect(fake.signalCalls, 1);
  });
}
