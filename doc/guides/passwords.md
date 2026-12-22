# Passwords and passkey migration for flutter_passkey_service

Last updated: 2026-12-22 (plugin version 0.2.0)

This guide covers `signIn`, `savePassword` and how to move users from passwords to passkeys: what each call does, which platforms support it, and which errors it throws.

The snippets need two imports, `package:flutter_passkey_service/flutter_passkey_service.dart` and `package:flutter_passkey_service/pigeons/messages.g.dart` (request, response and error types).

## Overview

- `signIn({passkey, password = true})` shows one system sheet with saved passwords and passkeys and returns a sealed `SignInResult`: `PasskeySignInResult(credential)` or `PasswordSignInResult(username, password)`.
- `savePassword({username, password, domain, title})` offers to save a password to the platform password manager.
- `authenticate()` is unchanged and stays passkey-only.

The plugin only hands credentials to your app. Your server still verifies the passkey assertion or the password.

## Setup

Passwords need the same associated-domain setup as passkeys, or the system will not offer saved credentials for your app: `webcredentials` on iOS and macOS, Digital Asset Links on Android. See [Domain Verification Setup](../../README.md#-domain-verification-setup) and [Troubleshooting](./troubleshooting.md).

## Sign in with a password or a passkey

```dart
final options = FlutterPasskeyService.createAuthenticationOptionsFromJson(serverJson);

try {
  final result = await FlutterPasskeyService.signIn(passkey: options);
  switch (result) {
    case PasskeySignInResult(:final credential):
      await verifyPasskeyOnServer(credential);
    case PasswordSignInResult(:final username, :final password):
      await loginWithPassword(username, password);
  }
} on PasskeyException catch (e) {
  if (e.errorType != PasskeyErrorType.userCancelled) {
    // Show your own form login.
  }
}
```

- `passkey: null` with `password: true` (the default) offers passwords only.
- `passkey` set with `password: false` offers passkeys only.
- `passkey: null` with `password: false` throws `invalidParameters`.
- `PasswordSignInResult.toString()` hides the password. Do not log or persist it yourself.

## Upgrade to a passkey after a password sign-in

After the server accepts a password login, ask it for registration options and call `registerConditionally`. The upgrade is opportunistic: ignore `conditionalCreateNotPerformed` and try again on the next sign-in.

```dart
final result = await FlutterPasskeyService.signIn(passkey: options);
if (result is PasswordSignInResult) {
  await loginWithPassword(result.username, result.password);
  try {
    final registration = await fetchRegistrationOptions();
    await FlutterPasskeyService.registerConditionally(registration);
  } on PasskeyException catch (e) {
    if (e.errorType != PasskeyErrorType.conditionalCreateNotPerformed) {
      // Log it; do not interrupt the user.
    }
  }
}
```

Requirements for `registerConditionally` are in [Capabilities and security keys](./capabilities-and-security-keys.md). `signIn` and `savePassword` are modal: a pending `registerConditionally` is cancelled and completes with `conditionalCreateNotPerformed`, so start the upgrade after they finish.

## Save a password after a form login

```dart
await FlutterPasskeyService.savePassword(
  username: username,
  password: password,
  domain: 'example.com',
  title: 'Example',
);
```

All of `username`, `password` and `domain` must be non-empty. Check `getClientCapabilities()` `passwordSave` first if you want to hide the option on unsupported platforms.

## Platform matrix

| | `signIn` | `savePassword` |
|---|---|---|
| Android | `GetPasswordOption` and `GetPublicKeyCredentialOption` in one Credential Manager request | `CreatePasswordRequest`; `domain` and `title` are ignored |
| iOS | `ASAuthorizationPasswordProvider` and the passkey assertion in one controller, iOS 16+ | iOS 26.2+ `ASCredentialDataManager.save`; `domain` becomes the `ASAutoFillURLScope` host. Below 26.2: `platformNotSupported`, no fallback |
| macOS | Same as iOS, macOS 13+ | `platformNotSupported` (API unavailable on macOS) |
| Web | Passkey only; `password` is ignored; `passkey: null` throws `platformNotSupported`. The browser `PasswordCredential` API is not used | `platformNotSupported` |

Capabilities `passwordSignIn` and `passwordSave` report this: Android true/true, iOS true / 26.2+, macOS true/false, web false/false.

## Errors

See the [error reference](./error-reference.md) for the full list.

| Error | When |
|---|---|
| `invalidParameters` | `signIn` with no `passkey` and `password: false`; `savePassword` with an empty field |
| `platformNotSupported` | `savePassword` on iOS below 26.2, macOS and web; `signIn` on web without `passkey` |
| `userCancelled` | The user dismissed the sheet. Not an error to show |
| `noCredentialsAvailable` | `signIn` found no saved password or passkey for this domain; fall back to your own form |
| `operationNotSupported` | Android `savePassword` when no password provider accepted the request (autofill set to None, or no password manager). Saving needs a password provider such as Google Password Manager |

## Related

- [Capabilities and security keys](./capabilities-and-security-keys.md)
- [Error reference](./error-reference.md)
- [Flutter web](./web.md)
- [Signal API](./signal-api.md)
