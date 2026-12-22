import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_passkey_service/src/sign_in_result.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthResponse implements GetPasskeyAuthenticationResponseData {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Matcher _invalidResponse() => isA<PasskeyException>().having(
  (e) => e.errorType,
  'errorType',
  PasskeyErrorType.invalidResponse,
);

void main() {
  group('signInResultFromResponse', () {
    test(
      'passkey-only maps to PasskeySignInResult with the same credential',
      () {
        final credential = _FakeAuthResponse();
        final result = signInResultFromResponse(
          SignInResponse(passkey: credential),
        );
        expect(result, isA<PasskeySignInResult>());
        expect(
          identical((result as PasskeySignInResult).credential, credential),
          isTrue,
        );
      },
    );

    test('password-only maps to PasswordSignInResult', () {
      final result = signInResultFromResponse(
        SignInResponse(
          password: PasswordCredentialData(
            username: 'alice',
            password: 'hunter2',
          ),
        ),
      );
      expect(result, isA<PasswordSignInResult>());
      final password = result as PasswordSignInResult;
      expect(password.username, 'alice');
      expect(password.password, 'hunter2');
    });

    test('neither field set throws invalidResponse', () {
      expect(
        () => signInResultFromResponse(SignInResponse()),
        throwsA(_invalidResponse()),
      );
    });

    test(
      'both fields set throws invalidResponse without leaking the password',
      () {
        final response = SignInResponse(
          passkey: _FakeAuthResponse(),
          password: PasswordCredentialData(
            username: 'alice',
            password: 'hunter2',
          ),
        );
        expect(
          () => signInResultFromResponse(response),
          throwsA(_invalidResponse()),
        );
        try {
          signInResultFromResponse(response);
          fail('expected PasskeyException');
        } on PasskeyException catch (e) {
          expect(e.message, isNot(contains('hunter2')));
          expect(e.details, isNot(contains('hunter2')));
        }
      },
    );
  });

  test('PasswordSignInResult.toString never includes the password', () {
    const result = PasswordSignInResult(username: 'alice', password: 'hunter2');
    expect(result.toString(), contains('alice'));
    expect(result.toString(), isNot(contains('hunter2')));
  });
}
