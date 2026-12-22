import '../pigeons/messages.g.dart';

/// The outcome of a `FlutterPasskeyService.signIn` call.
///
/// Exactly one of the subclasses is returned: [PasskeySignInResult] when the
/// user picked a passkey, or [PasswordSignInResult] when the user picked a
/// saved password.
sealed class SignInResult {
  const SignInResult();
}

/// The user signed in with a passkey.
final class PasskeySignInResult extends SignInResult {
  /// Creates a result for a passkey sign-in.
  const PasskeySignInResult(this.credential);

  /// The authentication response, the same shape that `authenticate` returns.
  final GetPasskeyAuthenticationResponseData credential;
}

/// The user picked a saved password from the platform password manager.
///
/// The password is returned in plain text so the app can send it to its own
/// server. Do not log or persist it. [toString] never includes it.
final class PasswordSignInResult extends SignInResult {
  /// Creates a result for a saved-password sign-in.
  const PasswordSignInResult({required this.username, required this.password});

  /// The saved account username.
  final String username;

  /// The saved account password.
  final String password;

  @override
  String toString() =>
      'PasswordSignInResult(username: $username, password: ***)';
}

/// Maps the platform response to a [SignInResult].
///
/// Throws [PasskeyException] with `PasskeyErrorType.invalidResponse` unless
/// exactly one of `passkey` and `password` is set. The password is never
/// placed in the exception message or details.
SignInResult signInResultFromResponse(SignInResponse response) {
  final passkey = response.passkey;
  final password = response.password;
  if (passkey != null && password == null) {
    return PasskeySignInResult(passkey);
  }
  if (password != null && passkey == null) {
    return PasswordSignInResult(
      username: password.username,
      password: password.password,
    );
  }
  throw PasskeyException(
    errorType: PasskeyErrorType.invalidResponse,
    message: passkey == null
        ? 'signIn returned neither a passkey nor a password'
        : 'signIn returned both a passkey and a password',
    details: 'SignInResponse',
  );
}
