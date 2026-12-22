# Capabilities, conditional upgrade and security keys for flutter_passkey_service

Last updated: 2026-12-22 (plugin version 0.2.0)

This guide covers `getClientCapabilities()`, `registerConditionally()`, the `hints` parameter and how security keys are offered on Apple platforms.

The snippets need two imports, `package:flutter_passkey_service/flutter_passkey_service.dart` and `package:flutter_passkey_service/pigeons/messages.g.dart` (request, response and error types).

## Client capabilities

`FlutterPasskeyService.getClientCapabilities()` returns a `ClientCapabilities` object with 12 `bool?` keys. It is best-effort and never shows UI. `true` means the OS exposes the API, `false` means it definitely does not, and `null` means unknown (the same as a missing key in WebAuthn `getClientCapabilities()`).

```dart
final caps = await FlutterPasskeyService.getClientCapabilities();
print(caps.conditionalCreate); // true, false or null
```

Keys: `passkeyPlatformAuthenticator`, `securityKey`, `hybridTransport`, `conditionalCreate`, `conditionalGet`, `prf`, `largeBlob`, `signalUnknownCredential`, `signalAllAcceptedCredentials`, `signalCurrentUserDetails`, `passwordSignIn`, `passwordSave`.

| Key | iOS | macOS | Android (API 28+) | Web |
|---|---|---|---|---|
| `passkeyPlatformAuthenticator` | true (16+) | true (13+) | true | from the browser |
| `securityKey` | true, except on the simulator | true (13+) | null | null (false in an insecure context) |
| `hybridTransport` | true (16+) | true (13+) | null | from the browser, else null |
| `conditionalCreate` | true on 18+ | true on 15+ | null | from the browser, else null |
| `conditionalGet` | false | false | false | from the browser; the plugin does not support autofill |
| `prf` | true on 18+ | true on 15+ | null | from the browser, else null |
| `largeBlob` | true on 17+ | true on 14+ | null | from the browser, else null |
| `signalUnknownCredential`, `signalAllAcceptedCredentials`, `signalCurrentUserDetails` | true on 26.0+ | true on 26.0+ | null | from the browser, else whether the static exists |
| `passwordSignIn` | true (16+) | true (13+) | true | false |
| `passwordSave` | true on 26.2+ | false | true | false |

Below the listed version the value is `false`. Android computes the result from the SDK level; keys marked null depend on the credential provider.

macOS floors: 13 base, 14 largeBlob, 15 prf and conditionalCreate, 26.0 signal.

Web: the values come from `PublicKeyCredential.getClientCapabilities()` (Safari 17.4, Chrome 133, Firefox 135). Without it the plugin probes `isUserVerifyingPlatformAuthenticatorAvailable`, `isConditionalMediationAvailable` and the signal statics, and every other key is `null`. With no `PublicKeyCredential` (insecure context) the WebAuthn keys are `false`. See the [web guide](./web.md).

## Conditional passkey upgrade

`registerConditionally(options)` is an opportunistic upgrade. Call it right after a password sign-in succeeds, with registration options from your server.

```dart
try {
  await FlutterPasskeyService.registerConditionally(options);
} on PasskeyException catch (e) {
  if (e.errorType != PasskeyErrorType.conditionalCreateNotPerformed) rethrow;
}
```

- It may fail without showing UI with `PasskeyErrorType.conditionalCreateNotPerformed`. Ignore that error and retry on the next sign-in.
- It uses the platform authenticator only. `hints` and `authenticatorAttachment` are ignored.
- It needs iOS 18 or macOS 15. Below that it throws `platformNotSupported`.
- On Android it uses Credential Manager `isConditional`.
- On web it runs `create({mediation: 'conditional'})` only when the browser reports `conditionalCreate == true`; otherwise it throws `platformNotSupported`.
- If a modal `register` or `authenticate` starts while it is pending, the pending request completes with `conditionalCreateNotPerformed`. A second `registerConditionally` replaces the first the same way.

## Security keys and hints

`hints` is a `List<String>?` on `createRegistrationOptions` and `createAuthenticationOptions`, and is read from server JSON by the `...FromJson` helpers. Values are WebAuthn hints such as `security-key`, `client-device` and `hybrid`.

Apple (iOS and macOS) uses `authenticatorAttachment` and `hints` to decide what to offer.

Registration:

| `authenticatorAttachment` | `hints` | Offered |
|---|---|---|
| null | none | platform passkeys only |
| `cross-platform` | any | platform passkeys and security keys (the platform request covers hybrid / QR) |
| null | `['security-key']` only | security key only |
| null | `security-key` plus other hints | platform passkeys and security keys |

Authentication: a security key is offered as well when `allowCredentials` contains a `usb`, `nfc` or `ble` transport, or when hints are present.

Other rules:

- PRF and largeBlob are not applied to security keys on Apple.
- Behaviour change: servers that already send `authenticatorAttachment: 'cross-platform'` now also show the security-key option to Apple users.
- On Android, `hints` and `authenticatorAttachment` are forwarded in the request JSON and the credential provider decides.
- On web, both are passed to the browser, which decides what to offer; security keys work as far as the browser allows.

## Related

- [Error reference](./error-reference.md): `conditionalCreateNotPerformed`, `platformNotSupported` versus `operationNotSupported`.
- [Server integration](./server-integration.md): JSON shapes.
