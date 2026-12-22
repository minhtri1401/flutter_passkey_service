# PasskeyErrorType reference for flutter_passkey_service

Last updated: 2026-12-22 (plugin version 0.2.0)

Every failure in `flutter_passkey_service` is thrown as a `PasskeyException` with three fields: `errorType` (a `PasskeyErrorType` enum value), `message` (short, English, plugin-authored) and `details` (the underlying platform error text). Catch it like this:

```dart
import 'dart:developer';

import 'package:flutter_passkey_service/flutter_passkey_service.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';

try {
  final response = await FlutterPasskeyService.authenticate(options);
} on PasskeyException catch (e) {
  switch (e.errorType) {
    case PasskeyErrorType.userCancelled:
      // expected: user dismissed the sheet
      break;
    case PasskeyErrorType.noCredentialsAvailable:
      // offer registration or another sign-in method
      break;
    case PasskeyErrorType.domainNotAssociated:
      // configuration bug: fix AASA / assetlinks.json
      break;
    default:
      log('${e.errorType}: ${e.message} (${e.details})');
  }
}
```

## Errors you should handle in every app

| `errorType` | Platforms | When it happens | Recommended handling |
|---|---|---|---|
| `userCancelled` | iOS, macOS, Android, web | The user dismissed the passkey sheet, pressed cancel, or the Android flow timed out while waiting for the user. On web, `NotAllowedError` also covers a timeout, no matching passkey, and a page without focus or user activation. | Silent return to the previous screen. Not an error to show. `signIn` and `savePassword` raise it when the user dismisses their sheet. |
| `noCredentialsAvailable` | iOS, macOS, Android | Authentication was requested but no passkey exists for this `rpId` on the device or in the synced keychain. On iOS this is also returned when `preferImmediatelyAvailableCredentials` is true and no local passkey exists. | Offer registration or a fallback sign-in method. `signIn` raises it when the sheet has no saved password or passkey for the domain. |
| `domainNotAssociated` | iOS, macOS | The app is not associated with `rpId`. Apple could not fetch or validate `/.well-known/apple-app-site-association`, or the Associated Domains capability is missing. | Configuration bug. See the troubleshooting guide. |
| `excludeCredentialsMatch` | iOS, macOS, Android, web (platform passkeys: iOS 17.4+, macOS 13.5+) | Registration was called with `excludeCredentials` that matches a passkey already on the device. | Tell the user a passkey already exists and switch to authentication. |
| `userTimeout` | Android | The Credential Manager flow raised a WebAuthn `TimeoutError`. | Allow the user to retry. |
| `userOptedOut` | Android | The user opted out of passkeys in the provider (`OptOutError`). | Offer another sign-in method. |

## Full list

| `errorType` | Category | Platforms | Source |
|---|---|---|---|
| `invalidParameters` | Input validation | iOS, macOS, Android, web | `signIn` with no `passkey` and `password: false`, or `savePassword` with an empty `username`, `password` or `domain` (both raised in Dart). Signal API: empty `rpId` (raised in Dart), or Android rejected the signal request JSON. Android: `IllegalArgumentException` while building the request. Web: `TypeError` or `EncodingError` from the browser's JSON parse helpers or `navigator.credentials`. |
| `missingRequiredField` | Input validation | reserved | Not raised by 0.2.0. |
| `invalidFormat` | Input validation | iOS, macOS, Android | Android: WebAuthn `DataError`, `InvalidCharacterError` or `SyntaxError`. iOS/macOS: `user.id` could not be base64url-decoded or decoded to zero bytes, or `prf.eval.first` is missing or not base64url. Signal API (all platforms, raised in Dart): an id is empty or not base64url; `details` names the field, such as `allAcceptedCredentialIds[1]`. |
| `decodingChallenge` | Input validation | iOS, macOS | The `challenge` string is not valid base64url. |
| `userCancelled` | User interaction | iOS, macOS, Android, web | See table above. |
| `userTimeout` | User interaction | Android | WebAuthn `TimeoutError`. |
| `userOptedOut` | User interaction | Android | WebAuthn `OptOutError`. |
| `insufficientPermissions` | Permission | Android | `SecurityException` from Credential Manager. |
| `securityViolation` | Permission | Android, web | Signal API: an Android security error, or web `SecurityError`. WebAuthn `SecurityError`, typically an `rpId` that does not match `assetlinks.json` (Android) or the page origin (web). |
| `notAllowed` | Permission | Android | WebAuthn `NotAllowedError`. Common causes: `rpId` mismatch, missing user verification. |
| `domainNotAssociated` | Permission | iOS, macOS | See table above. |
| `noCredentialsAvailable` | Credential | iOS, macOS, Android | See table above. |
| `credentialNotFound` | Credential | Android | WebAuthn `NotFoundError`. |
| `invalidCredential` | Credential | reserved | Not raised by 0.2.0. |
| `credentialAlreadyExists` | Credential | reserved | Not raised by 0.2.0; excluded-credential matches use `excludeCredentialsMatch`. |
| `invalidResponse` | Credential | iOS, macOS, Android | iOS/macOS: `ASAuthorizationError.invalidResponse`. Android: the provider's response JSON lacks a required field; `details` names it. |
| `notHandled` | Credential | iOS, macOS | `ASAuthorizationError.notHandled` or `.notInteractive` (the request could not be shown). |
| `failed` | Credential | iOS, macOS | `ASAuthorizationError.failed` with no recognized domain-association text. |
| `platformNotSupported` | Platform | iOS, macOS, Android, web | `savePassword` on iOS below 26.2, on macOS and on web; `signIn` on web without `passkey`. Signal API: iOS/macOS below 26.0, an Android provider configuration problem, or a browser without the `PublicKeyCredential.signal*` static. Web: an insecure context or missing `PublicKeyCredential`, and `registerConditionally` when `conditionalCreate` is not `true`. iOS/macOS: The OS is too old or the API does not exist on the platform; for example `registerConditionally` below iOS 18 / macOS 15. The deployment targets (iOS 16, macOS 13) stop the app installing on older OS versions, and extensions above the OS floor (largeBlob, PRF) are silently ignored rather than rejected. |
| `operationNotSupported` | Platform | iOS, macOS, Android, web | Web: `NotSupportedError` (also from the Signal API). iOS/macOS: another passkey or password call (`register`, `authenticate`, `signIn` or `savePassword`) is still in progress; wait for it to finish. Android: WebAuthn `NotSupportedError`, and `savePassword` when no password provider accepted the request (autofill set to None, or no password manager). The API exists but rejected this specific request. |
| `conditionalCreateNotPerformed` | Platform | iOS 18+, macOS 15+, Android, web | `registerConditionally` ended without showing UI, or was replaced by a later `register`, `authenticate` or `registerConditionally`. Ignore it and retry on the next sign-in. |
| `systemError` | Platform | iOS, macOS, Android | Android Signal API: rate limited. iOS/macOS: no key window was available to present the passkey sheet (call after the first frame is rendered). Android: WebAuthn `QuotaExceededError`. |
| `networkError` | Platform | Android | WebAuthn `NetworkError`. Credential Manager may need network access to validate `assetlinks.json`. |
| `domError` | WebAuthn | Android | Any other WebAuthn DOM error (`ConstraintError`, `EncodingError`, `InvalidStateError` during authentication, `OperationError`, and so on). Read `details` for the original message. |
| `webauthnError` | WebAuthn | web | Any DOMException on web not listed in the Web table (including other Signal API rejections), and `InvalidStateError` during `authenticate`. Not raised on mobile. |
| `attestationError` | WebAuthn | reserved | Not raised by 0.2.0. |
| `excludeCredentialsMatch` | WebAuthn | iOS, macOS, Android, web | Web: `InvalidStateError` during registration. Android `InvalidStateError` during registration; iOS 18+/macOS 15+ `ASAuthorizationError.matchedExcludedCredential`; iOS 16-17 `WKErrorDomain` code 8. Platform passkeys send `excludeCredentials` only on iOS 17.4+ / macOS 13.5+. |
| `unexpectedAuthorizationResponse` | iOS specific | iOS, macOS | The system returned a credential type the plugin did not request. |
| `wkErrorDomain` | iOS specific | iOS, macOS | An `NSError` outside `ASAuthorizationError` that the plugin does not classify. `details` holds the domain and code. |
| `unknownError` | Unknown | iOS, macOS, Android | Signal API: an error thrown by the system API (iOS/macOS) or any other Android failure. `ASAuthorizationError.unknown`, Android `CreateCredentialUnknownException`, or WebAuthn `UnknownError`. |
| `unexpectedError` | Unknown | Android | Any exception not covered above, including a `register`, `authenticate`, `signIn` or `savePassword` call with no Activity available. `details` holds the original message. |

## `platformNotSupported` or `operationNotSupported`

- `platformNotSupported`: the OS is too old, or the API does not exist on this platform. Retrying will not help until the OS changes. Check `getClientCapabilities()` first.
- `operationNotSupported`: the API exists but rejected this specific request, for example a concurrent modal request. The same call may succeed later or with different input.

## Web

On Flutter web, DOMException names map as follows. `message` is the browser's text and `details` is the DOMException name.

| DOMException | `errorType` |
|---|---|
| `NotAllowedError`, `AbortError` | `userCancelled`; `conditionalCreateNotPerformed` for a conditional create |
| `InvalidStateError` during `register` | `excludeCredentialsMatch` |
| `InvalidStateError` during `authenticate` | `webauthnError` |
| `SecurityError` | `securityViolation` (the `rpId` does not match the page) |
| `NotSupportedError` | `operationNotSupported` |
| `TypeError`, `EncodingError` | `invalidParameters` |
| anything else | `webauthnError` |

`registerConditionally` throws `platformNotSupported` when the browser does not report `conditionalCreate`. `noCredentialsAvailable` is not raised on web, because browsers report a missing passkey as `NotAllowedError`. See the [web guide](./web.md).

## Platform notes

- iOS and macOS report a missing passkey and a user cancel with the same system code. With `preferImmediatelyAvailableCredentials`, the plugin returns `noCredentialsAvailable` when the system attaches a failure reason to that code, in any device language. Without the option it matches the English text "no credentials", so on a device set to another language a no-credentials error from `authenticate` or `signIn` can still surface as `userCancelled`.
- iOS and macOS detect "not associated with domain" by matching the English text of the system error.
- Android `CreatePublicKeyCredentialDomException` with the text "Flow has timed out" is mapped to `userCancelled`, not `userTimeout`, because the Credential Manager sheet closes without user action.
- Android reports `credProps.rk` as `false` when the provider omits it; this is not an error.
