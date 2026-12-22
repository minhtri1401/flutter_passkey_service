# Signal API for flutter_passkey_service

Last updated: 2026-12-22 (plugin version 0.2.0)

This guide covers `signalUnknownCredential`, `signalAllAcceptedCredentials` and `signalCurrentUserDetails`: when to call them, what each platform does, which errors they throw, and how to use them for key rotation.

The snippets need two imports, `package:flutter_passkey_service/flutter_passkey_service.dart` and `package:flutter_passkey_service/pigeons/messages.g.dart` (request, response and error types).

## What it is

The WebAuthn Signal API lets your app tell the credential manager (iCloud Keychain, Google Password Manager, a browser) what your server knows about a user's passkeys. The credential manager can then hide a stale passkey or refresh an account label. The calls are hints: they return nothing, and success only means the request was well-formed. Whether anything changes depends on the credential manager.

```dart
await FlutterPasskeyService.signalUnknownCredential(
  rpId: 'example.com',
  credentialId: credentialId, // base64url
);
```

All three methods are static on `FlutterPasskeyService` and return `Future<void>`.

## When to call each method

| Method | Call it when |
|---|---|
| `signalUnknownCredential({rpId, credentialId})` | A sign-in failed because the server does not recognise the credential id (for example the user deleted the passkey on your side). |
| `signalAllAcceptedCredentials({rpId, userId, allAcceptedCredentialIds})` | The server's list of credentials for a signed-in user changed: a credential was removed or replaced. Pass every id the server still accepts for that user. |
| `signalCurrentUserDetails({rpId, userId, name, displayName})` | A signed-in user changed their username or display name. |

Privacy: call `signalAllAcceptedCredentials` and `signalCurrentUserDetails` only for a signed-in user. They reveal account data to the credential manager and are not meant for anonymous sessions.

Warning: `signalAllAcceptedCredentials` with an incomplete list can hide valid passkeys. Credentials missing from the list are treated as removed. Build the list from the server's full set for that user. An empty list is valid and means the user has no passkeys left.

## Input rules

- `credentialId`, `userId` and every entry in `allAcceptedCredentialIds` must be non-empty base64url strings.
- `rpId` must not be empty.
- Dart checks these before any platform call. A bad id throws `PasskeyException` with `invalidFormat`, and `details` names the field (for example `allAcceptedCredentialIds[1]`). An empty `rpId` throws `invalidParameters`.
- `name` and `displayName` are not validated.

## Per platform

| Platform | Implementation | Notes |
|---|---|---|
| Android | `CredentialManager.signalCredentialState` with `SignalUnknownCredentialRequest`, `SignalAllAcceptedCredentialIdsRequest` and `SignalCurrentUserDetailsRequest` (androidx.credentials 1.6.0) | No Activity needed. The effect depends on the credential provider. |
| iOS and macOS 26.2+ | `ASCredentialDataManager` | Building needs Xcode 26.2+. |
| iOS and macOS 26.0 to 26.1 | `ASCredentialUpdater` | Below 26.0 the call throws `platformNotSupported`. |
| Web | `PublicKeyCredential.signalUnknownCredential`, `signalAllAcceptedCredentials`, `signalCurrentUserDetails` | Works in browsers that expose `PublicKeyCredential.signal*`; otherwise `platformNotSupported`. |

On Apple platforms `signalCurrentUserDetails` sends only `name` (as the new name); `displayName` is ignored.

`getClientCapabilities()` reports `signalUnknownCredential`, `signalAllAcceptedCredentials` and `signalCurrentUserDetails`: true on iOS and macOS 26.0+, null on Android, and from the browser on web. See [Capabilities and security keys](./capabilities-and-security-keys.md).

Signals are not modal. They never cancel a pending `registerConditionally`.

## Errors

| `PasskeyErrorType` | Cause |
|---|---|
| `invalidFormat` | An id is not valid base64url or is empty. `details` names the field. |
| `invalidParameters` | Empty `rpId`; Android: the request JSON was rejected; web: `TypeError`. |
| `platformNotSupported` | iOS or macOS below 26.0; Android: provider configuration problem; web: the browser does not expose the static. |
| `securityViolation` | Android: security error; web: `SecurityError` (for example an `rpId` that does not match the origin). |
| `systemError` | Android: rate limited. |
| `operationNotSupported` | Web: `NotSupportedError`. |
| `webauthnError` | Web: any other rejection. |
| `unknownError` | Android: any other failure; iOS and macOS: an error thrown by the system API. |

See the [error reference](./error-reference.md) for the full list.

## Recipe: key rotation

Replace a user's passkey and tell the credential manager to drop the old one.

1. The signed-in user registers a new passkey with `register()`.
2. Your server verifies the registration, stores the new credential, then deletes the old credential.
3. The app calls `signalAllAcceptedCredentials` with every credential id the server still has for this user, so the credential manager can hide or remove the old key.

```dart
// 1. Register a new passkey for the signed-in user.
final options = FlutterPasskeyService.createRegistrationOptionsFromJson(
  await api.beginRegistration(),
);
final created = await FlutterPasskeyService.register(options);

// 2. Server verifies and stores the new credential, deletes the old one,
//    and returns the ids it still accepts. `api` is your own server client.
final acceptedIds = await api.finishRegistration(created);

// 3. Tell the credential manager. Errors are not fatal for the rotation.
try {
  await FlutterPasskeyService.signalAllAcceptedCredentials(
    rpId: 'example.com',
    userId: userId, // base64url user handle
    allAcceptedCredentialIds: acceptedIds, // every id the server still has
  );
} on PasskeyException catch (e) {
  if (e.errorType != PasskeyErrorType.platformNotSupported) {
    debugPrint('Signal failed: ${e.errorType}');
  }
}
```

For a failed sign-in with an id the server does not know:

```dart
await FlutterPasskeyService.signalUnknownCredential(
  rpId: 'example.com',
  credentialId: assertion.id,
);
```

## Related

- [Capabilities and security keys](./capabilities-and-security-keys.md)
- [Error reference](./error-reference.md)
- [Flutter web](./web.md)
- [Server integration](./server-integration.md)
