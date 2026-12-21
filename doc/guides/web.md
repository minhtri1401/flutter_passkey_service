# Flutter web support for flutter_passkey_service

Last updated: 2026-12-22 (plugin version 0.1.0, features in Unreleased)

This guide covers running `flutter_passkey_service` in a Flutter web app: setup, `rpId` and origin rules, how options and responses are converted, capabilities, conditional create, error mapping and limitations. The Dart API and the Pigeon data types are the same as on mobile.

## What works

- `register` and `authenticate` call `navigator.credentials.create` and `navigator.credentials.get`.
- `getClientCapabilities()` reports what the browser exposes.
- `registerConditionally()` runs a conditional create when the browser supports it.
- Errors are thrown as `PasskeyException` with a typed `PasskeyErrorType`.
- Both dart2js and dart2wasm builds work (`flutter build web --wasm`).
- `signalUnknownCredential`, `signalAllAcceptedCredentials` and `signalCurrentUserDetails` work where the browser exposes the matching `PublicKeyCredential.signal*` static; otherwise they throw `platformNotSupported`. See the [Signal API guide](./signal-api.md).

Not supported: conditional get / passkey autofill (Flutter's text input element does not carry `autocomplete="username webauthn"`), Windows and Linux.

## Setup

No association files are needed on web: skip `apple-app-site-association` and `assetlinks.json`. Instead:

1. Serve the app over `https`, or from `localhost` during development. WebAuthn is available only in a secure context.
2. Set `rpId` to the page's host or a parent domain of it, but not a public suffix (not `com` or `co.uk`). For `https://app.example.com`, both `app.example.com` and `example.com` are valid.
3. Call `register` and `authenticate` directly from a user gesture such as a button tap. Do not put an `await` on network calls between the tap and the plugin call, because Safari rejects requests that lose user activation. Fetch the options from your server first, then show a button that triggers the passkey call.

## Local testing

Use `localhost` as the `rpId`:

```bash
flutter run -d chrome --web-hostname localhost --web-port 8080
```

```dart
final options = FlutterPasskeyService.createAuthenticationOptions(
  challenge: serverChallenge,
  rpId: 'localhost',
);
```

The example app defaults its `rpId` to the page host on web, so it works on `localhost` without edits.

## Origin on the server

The `clientDataJSON.origin` your server receives on web is `https://<domain>`, or `http://localhost:8080` in local testing. It is not the `android:apk-key-hash:<hash>` origin that Android reports. If one backend serves several clients, configure it to accept every origin you ship. See the [server integration guide](./server-integration.md).

## How options and responses are converted

The plugin accepts the same `RegisterGenerateOptionData` and `AuthGenerateOptionResponseData` as on mobile.

- Options: when the browser provides `PublicKeyCredential.parseCreationOptionsFromJSON` and `parseRequestOptionsFromJSON`, the plugin builds the WebAuthn JSON and hands it to them. When either is missing, a built-in converter decodes the base64url fields (`challenge`, `user.id`, credential IDs) into the binary types `navigator.credentials` expects.
- Responses: when the credential has `toJSON()`, the plugin uses it. Otherwise it builds the same JSON shape manually from the credential's fields.

The result is the same response objects you get on mobile, so the server-side verification code does not change.

## Client capabilities

`getClientCapabilities()` uses `PublicKeyCredential.getClientCapabilities()` when the browser has it. That method is available in Safari 17.4, Chrome 133 and Firefox 135. Without it, the plugin probes `isUserVerifyingPlatformAuthenticatorAvailable`, `isConditionalMediationAvailable` and the presence of the signal statics.

- Keys the browser cannot answer are `null`.
- `passwordSignIn` and `passwordSave` are always `false`.
- With no `PublicKeyCredential` (for example in an insecure context), the WebAuthn keys are `false`.
- `securityKey` is `null` whenever the browser is reachable (both through `getClientCapabilities()` and the fallback probe). With no `PublicKeyCredential` (insecure context), every WebAuthn key including `securityKey` is `false`.

Check `conditionalCreate` before calling `registerConditionally()` if you want to avoid the `platformNotSupported` error.

## Conditional create

`registerConditionally(options)` runs `create({mediation: 'conditional'})` only when the browser reports `conditionalCreate == true`. Otherwise it throws `platformNotSupported`, because browsers that do not know the option would show a modal prompt instead.

A modal `register` or `authenticate` call, or a second `registerConditionally`, aborts a pending conditional request. The aborted call fails with `conditionalCreateNotPerformed`; ignore it and retry on the next sign-in.

## Hints and security keys

The browser decides which authenticators to show. `hints` and `authenticatorAttachment` are passed through in the options and the browser applies them as it supports them, so security keys work as far as the browser allows. `preferImmediatelyAvailableCredentials` has no web equivalent and is ignored.

## Error mapping

| DOMException name | `PasskeyErrorType` |
|---|---|
| `NotAllowedError`, `AbortError` | `userCancelled` (`conditionalCreateNotPerformed` for a conditional create) |
| `InvalidStateError` during `register` | `excludeCredentialsMatch` |
| `SecurityError` | `securityViolation` |
| `NotSupportedError` | `operationNotSupported` |
| `TypeError`, `EncodingError` | `invalidParameters` |
| anything else, including `InvalidStateError` during `authenticate` | `webauthnError` |

`message` keeps the browser's text and `details` holds the DOMException name. Browsers use `NotAllowedError` for several situations: the user dismissed the dialog, the request timed out, no matching passkey exists, or the page had no focus or user activation. The plugin cannot tell them apart, so `noCredentialsAvailable` is not raised on web.

## Limitations

- No conditional get / autofill.
- `preferImmediatelyAvailableCredentials` is ignored.
- Hints and attachment are applied by the browser, not the plugin.
- Windows and Linux desktop builds are not supported.

## What to test

In Chrome and Safari, on `localhost` and on your https domain:

1. Register a passkey, then sign in with it, from a button tap.
2. Dismiss the dialog and confirm your app handles `userCancelled`.
3. Register twice with `excludeCredentials` set and confirm `excludeCredentialsMatch`.
4. Use a wrong `rpId` and confirm `securityViolation`.
5. Call `getClientCapabilities()` and compare `conditionalCreate` with what the browser documents.
6. If you use `registerConditionally`, confirm it throws `platformNotSupported` in a browser that does not report `conditionalCreate`.
7. In Safari, confirm a passkey call made after a long `await` (user activation lost) fails, and one made straight from the tap works.

## Related

- [Capabilities and security keys](./capabilities-and-security-keys.md)
- [Signal API](./signal-api.md)
- [Error reference](./error-reference.md)
- [Server integration](./server-integration.md)
- [Troubleshooting](./troubleshooting.md)
