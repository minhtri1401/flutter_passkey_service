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

  AuthGenerateOptionResponseData? signInPasskeyArg;
  bool? signInPasswordArg;
  int signInCalls = 0;
  SignInResponse? signInResponse;

  @override
  Future<SignInResponse> signIn({
    AuthGenerateOptionResponseData? passkey,
    required bool password,
  }) async {
    signInCalls++;
    signInPasskeyArg = passkey;
    signInPasswordArg = password;
    if (error != null) throw error!;
    return signInResponse!;
  }

  SavePasswordRequest? savedRequest;
  int saveCalls = 0;

  @override
  Future<void> savePassword(SavePasswordRequest request) async {
    saveCalls++;
    savedRequest = request;
    if (error != null) throw error!;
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

  test(
    'signIn forwards passkey and password flags and maps a password result',
    () async {
      fake.signInResponse = SignInResponse(
        password: PasswordCredentialData(
          username: 'alice',
          password: 'hunter2',
        ),
      );
      final result = await FlutterPasskeyService.signIn(passkey: authOptions);
      expect(identical(fake.signInPasskeyArg, authOptions), isTrue);
      expect(fake.signInPasswordArg, isTrue);
      expect(result, isA<PasswordSignInResult>());
      final password = result as PasswordSignInResult;
      expect(password.username, 'alice');
      expect(password.password, 'hunter2');
    },
  );

  test('signIn maps a passkey result to the same credential object', () async {
    fake.signInResponse = SignInResponse(passkey: fake.authResult);
    final result = await FlutterPasskeyService.signIn(
      passkey: authOptions,
      password: false,
    );
    expect(fake.signInPasswordArg, isFalse);
    expect(result, isA<PasskeySignInResult>());
    expect(
      identical((result as PasskeySignInResult).credential, fake.authResult),
      isTrue,
    );
  });

  test('signIn with no arguments asks for passwords only', () async {
    fake.signInResponse = SignInResponse(
      password: PasswordCredentialData(username: 'alice', password: 'hunter2'),
    );
    await FlutterPasskeyService.signIn();
    expect(fake.signInPasskeyArg, isNull);
    expect(fake.signInPasswordArg, isTrue);
  });

  test('signIn rejects passkey null with password false', () async {
    await expectLater(
      FlutterPasskeyService.signIn(passkey: null, password: false),
      throwsA(
        _passkeyError(PasskeyErrorType.invalidParameters, 'passkey,password'),
      ),
    );
    expect(fake.signInCalls, 0);
  });

  test('signIn propagates PasskeyException unchanged', () async {
    final ex = PasskeyException(
      errorType: PasskeyErrorType.platformNotSupported,
      message: 'm',
      details: 'd',
    );
    fake.error = ex;
    await expectLater(
      FlutterPasskeyService.signIn(passkey: authOptions),
      throwsA(same(ex)),
    );
  });

  test(
    'savePassword forwards a SavePasswordRequest with all four fields',
    () async {
      await FlutterPasskeyService.savePassword(
        username: 'alice',
        password: 'hunter2',
        domain: 'example.com',
        title: 'Example',
      );
      final request = fake.savedRequest!;
      expect(request.username, 'alice');
      expect(request.password, 'hunter2');
      expect(request.domain, 'example.com');
      expect(request.title, 'Example');
      expect(fake.saveCalls, 1);
    },
  );

  test(
    'savePassword rejects an empty username without calling platform',
    () async {
      await expectLater(
        FlutterPasskeyService.savePassword(
          username: '',
          password: 'hunter2',
          domain: 'example.com',
        ),
        throwsA(_passkeyError(PasskeyErrorType.invalidParameters, 'username')),
      );
      expect(fake.saveCalls, 0);
    },
  );

  test(
    'savePassword rejects an empty password without calling platform',
    () async {
      await expectLater(
        FlutterPasskeyService.savePassword(
          username: 'alice',
          password: '',
          domain: 'example.com',
        ),
        throwsA(_passkeyError(PasskeyErrorType.invalidParameters, 'password')),
      );
      expect(fake.saveCalls, 0);
    },
  );

  test(
    'savePassword rejects an empty domain without calling platform',
    () async {
      await expectLater(
        FlutterPasskeyService.savePassword(
          username: 'alice',
          password: 'hunter2',
          domain: '',
        ),
        throwsA(_passkeyError(PasskeyErrorType.invalidParameters, 'domain')),
      );
      expect(fake.saveCalls, 0);
    },
  );

  test('savePassword propagates PasskeyException unchanged', () async {
    final ex = PasskeyException(
      errorType: PasskeyErrorType.platformNotSupported,
      message: 'm',
      details: 'd',
    );
    fake.error = ex;
    await expectLater(
      FlutterPasskeyService.savePassword(
        username: 'alice',
        password: 'hunter2',
        domain: 'example.com',
      ),
      throwsA(same(ex)),
    );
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

  test(
    'signal statics accept padded base64url and forward it unpadded',
    () async {
      await FlutterPasskeyService.signalUnknownCredential(
        rpId: 'example.com',
        credentialId: 'AQ==',
      );
      expect(fake.unknownCredentialId, 'AQ');
      expect(fake.signalCalls, 1);
    },
  );

  test('signal statics reject wrong padding', () async {
    await expectLater(
      FlutterPasskeyService.signalUnknownCredential(
        rpId: 'example.com',
        credentialId: 'AQ=',
      ),
      throwsA(_passkeyError(PasskeyErrorType.invalidFormat, 'credentialId')),
    );
    expect(fake.signalCalls, 0);
  });

  test('signalAllAcceptedCredentials strips userId and every entry', () async {
    await FlutterPasskeyService.signalAllAcceptedCredentials(
      rpId: 'example.com',
      userId: 'AQ==',
      allAcceptedCredentialIds: ['AQI=', 'AQID', 'AQ=='],
    );
    expect(fake.allUserId, 'AQ');
    expect(fake.allAcceptedIds, ['AQI', 'AQID', 'AQ']);
  });

  test('signalCurrentUserDetails strips userId', () async {
    await FlutterPasskeyService.signalCurrentUserDetails(
      rpId: 'example.com',
      userId: 'AQ==',
      name: 'n',
      displayName: 'd',
    );
    expect(fake.detailsUserId, 'AQ');
  });

  RegisterGenerateOptionData paddedRegOptions() {
    final o = FlutterPasskeyService.createRegistrationOptions(
      challenge: 'c==',
      rpName: 'rp',
      rpId: 'example.com',
      userId: 'AQ==',
      username: 'u',
      excludeCredentials: [
        RegisterGenerateOptionExcludeCredential(
          id: 'AQI=',
          type: 'public-key',
          transports: ['internal'],
        ),
        RegisterGenerateOptionExcludeCredential(id: 'AQID', type: 'public-key'),
      ],
    );
    return o;
  }

  test(
    'register strips padding from ids without mutating the caller',
    () async {
      final options = paddedRegOptions();
      await FlutterPasskeyService.register(options);
      final sent = fake.registerArg!;
      expect(sent.user.id, 'AQ');
      expect(sent.excludeCredentials.map((e) => e.id), ['AQI', 'AQID']);
      expect(sent.excludeCredentials[0].transports, ['internal']);
      expect(sent.challenge, 'c==');
      expect(options.user.id, 'AQ==');
      expect(options.excludeCredentials[0].id, 'AQI=');
    },
  );

  test('registerConditionally strips padding from ids', () async {
    final options = paddedRegOptions();
    await FlutterPasskeyService.registerConditionally(options);
    expect(fake.conditionalArg!.user.id, 'AQ');
    expect(fake.conditionalArg!.excludeCredentials[0].id, 'AQI');
    expect(options.user.id, 'AQ==');
  });

  AuthGenerateOptionResponseData paddedAuthOptions() =>
      FlutterPasskeyService.createAuthenticationOptions(
        challenge: 'c==',
        rpId: 'example.com',
        allowCredentials: [
          AuthGenerateOptionAllowCredential(id: 'AQ==', type: 'public-key'),
          AuthGenerateOptionAllowCredential(id: 'AQID', type: 'public-key'),
        ],
      );

  test('authenticate strips padding without mutating the caller', () async {
    final options = paddedAuthOptions();
    await FlutterPasskeyService.authenticate(options);
    expect(fake.authArg!.allowCredentials.map((e) => e.id), ['AQ', 'AQID']);
    expect(fake.authArg!.challenge, 'c==');
    expect(options.allowCredentials[0].id, 'AQ==');
  });

  test('signIn strips padding from passkey allowCredentials', () async {
    fake.signInResponse = SignInResponse();
    final options = paddedAuthOptions();
    try {
      await FlutterPasskeyService.signIn(passkey: options);
    } catch (_) {}
    expect(fake.signInPasskeyArg!.allowCredentials.map((e) => e.id), [
      'AQ',
      'AQID',
    ]);
    expect(options.allowCredentials[0].id, 'AQ==');
  });

  test('unpadded ids are forwarded unchanged', () async {
    await FlutterPasskeyService.register(regOptions);
    await FlutterPasskeyService.authenticate(authOptions);
    expect(identical(fake.registerArg, regOptions), isTrue);
    expect(identical(fake.authArg, authOptions), isTrue);
    await FlutterPasskeyService.signalUnknownCredential(
      rpId: 'example.com',
      credentialId: 'AQID',
    );
    expect(fake.unknownCredentialId, 'AQID');
  });
}
