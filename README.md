# flutter_passkey_service: Passkeys (WebAuthn / FIDO2) for Flutter on iOS, macOS, Android and web

[![pub package](https://img.shields.io/pub/v/flutter_passkey_service.svg)](https://pub.dev/packages/flutter_passkey_service)
[![Pub Points](https://img.shields.io/pub/points/flutter_passkey_service)](https://pub.dev/packages/flutter_passkey_service/score)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**flutter_passkey_service** is an open-source Flutter plugin that adds passkey registration and sign-in (WebAuthn / FIDO2) to iOS, macOS, Android and Flutter web apps. It wraps Apple's `AuthenticationServices`, Android's `CredentialManager` and the browser's WebAuthn API behind one type-safe Dart API, works with any WebAuthn server, and supports the PRF and largeBlob extensions for key derivation and on-credential storage.

Last updated: 2026-12-22 · Current version: 0.2.0 · License: MIT

### At a glance

| | |
|---|---|
| **What it does** | Create a passkey (`register`) and sign in with a passkey (`authenticate`) using Face ID, Touch ID, fingerprint or device PIN. Also signs in with a saved password or passkey from one sheet (`signIn`) and offers to save a password (`savePassword`) |
| **Platforms** | iOS 16+, macOS 13+, Android API 28+ (library minSdk 23), web (secure context, browser with WebAuthn); Flutter 3.44+ and Dart 3.12+; Android build needs JDK 17+ |
| **Not supported** | Windows, Linux, conditional get / passkey autofill (not in 0.2.0) |
| **Backend** | Any WebAuthn relying-party server (SimpleWebAuthn, webauthn4j, py_webauthn, go-webauthn, Corbado, Hanko, ...) |
| **Extensions** | PRF (iOS 18+ / macOS 15+ / Android), largeBlob (iOS 17+ / macOS 14+; on Android it depends on the credential provider), credProps |
| **Native APIs** | `ASAuthorizationPlatformPublicKeyCredentialProvider` and `ASAuthorizationSecurityKeyPublicKeyCredentialProvider` (Darwin), `androidx.credentials.CredentialManager` 1.6.0 (Android), `navigator.credentials` (web) |
| **Errors** | One `PasskeyException` with a typed `PasskeyErrorType` enum on every platform |
| **For AI agents** | [`llms.txt`](./llms.txt), [`llms-full.txt`](./llms-full.txt), [`context7.json`](./context7.json) |

## 📖 Table of Contents

- [Features](#-features)
- [Platform Support](#-platform-support)
- [Tested on](#tested-on)
- [Installation](#-installation)
- [Migration to 0.1.0](#migration-to-010)
- [Domain Verification Setup](#-domain-verification-setup)
  - [iOS Setup](#ios-setup-apple-app-site-association)
  - [Android Setup](#android-setup-digital-asset-links)
- [Web setup](#web-setup)
- [Usage Guide](#-usage-guide)
  - [Registration Flow](#1-registration-flow)
  - [Authentication Flow](#2-authentication-flow)
  - [Working with Server JSON](#3-working-with-server-json)
  - [Error Handling](#4-error-handling)
  - [WebAuthn Extensions](#5-webauthn-extensions-prf--large-blob)
  - [Check capabilities](#6-check-capabilities)
  - [Conditional passkey upgrade](#7-conditional-passkey-upgrade)
  - [Security keys](#8-security-keys)
  - [Signal API](#9-signal-api)
  - [Passwords](#10-passwords)
- [Advanced Usage](#️-advanced-usage)
- [How it compares](#how-it-compares)
- [FAQ](#faq)
- [Guides](#guides)
- [Security Considerations](#-security-considerations)
- [Contributing & Support](#-contributing--support)
- [License](#-license)

---

## ✨ Features

- **Passwordless Authentication**: Secure biometric and device-based authentication.
- **Cross-Platform**: Unifies iOS and macOS AuthenticationServices, Android Credential Manager and the browser WebAuthn API (Flutter web).
- **Cross-Device Sync**: Auto-sync across devices via iCloud Keychain and Google Password Manager.
- **WebAuthn Compliant**: Full compliance with W3C WebAuthn standards.
- **Advanced Extensions**: Native support for **PRF** (derive symmetric Key Encryption Keys) and **Large Blob** (store data directly on the passkey).
- **Client Capabilities**: `getClientCapabilities()` reports which passkey features the device exposes, without showing UI.
- **Conditional Passkey Upgrade**: `registerConditionally()` offers a passkey right after a password sign-in (iOS 18+ / macOS 15+ / Android, and browsers that report `conditionalCreate`).
- **Security Keys on Apple**: hardware security keys are offered on iOS and macOS through `authenticatorAttachment` and `hints`. On web the browser decides which authenticators to show.
- **Passwords**: `signIn()` shows one system sheet with saved passwords and passkeys; `savePassword()` offers to save a password to the platform password manager (support varies by platform, see [Passwords](#10-passwords)).
- **Signal API**: `signalUnknownCredential`, `signalAllAcceptedCredentials` and `signalCurrentUserDetails` hint to the credential manager which passkeys your server still accepts (iOS/macOS 26.0+, Android, browsers that expose `PublicKeyCredential.signal*`).
- **Type-Safe API**: Reliable Flutter-to-native communication generated with Pigeon.
- **JSON Serialization**: Easy conversion to and from server JSON responses.

## 📋 Platform Support

| Platform | Minimum Version | Notes |
|----------|-----------------|-------|
| **iOS**     | 16.0+          | Platform passkeys (iCloud Keychain). `excludeCredentials` 17.4+, Large Blob 17.0+, PRF 18.0+. For platform passkeys, `pubKeyCredParams`, `timeout`, `attestationFormats`, `residentKey` and `requireResidentKey` are ignored. Security-key requests use `pubKeyCredParams` and `residentKey`. The `appid` extension (a U2F AppID URL string) is passed through on Android and accepted but ignored on iOS/macOS, because Apple only allows it for web browsers. `clientExtensionResults.credProps` is always null. |
| **macOS**   | 13.0+          | Same as iOS. `excludeCredentials` 13.5+, Large Blob 14.0+, PRF 15.0+. |
| **Android** | API 28+ (9.0)  | Credential Manager (`androidx.credentials` 1.6.0). WebAuthn JSON fields are forwarded to the provider as sent; `credProps.rk` is reported as false when the provider omits it. Library minSdk is 23; passkeys require Google Play services on Android 9+. The Android module compiles with Java 17 and targets the AGP 9 / Kotlin 2.4 toolchain (example built with Gradle 9.5 / AGP 9.3.1 / KGP 2.4.20); apps need JDK 17+ and Flutter 3.44+. |
| **Web** | Browser with WebAuthn, on https or `localhost` | `register` and `authenticate` call `navigator.credentials.create` / `get`. Options use `PublicKeyCredential.parseCreationOptionsFromJSON` / `parseRequestOptionsFromJSON` when the browser has them, with a built-in base64url fallback otherwise; responses use `credential.toJSON()` when present. `getClientCapabilities()` uses the browser's `PublicKeyCredential.getClientCapabilities()` when available and probes individual APIs otherwise. `registerConditionally` runs only when the browser reports `conditionalCreate`. The browser decides hints and `authenticatorAttachment`; `preferImmediatelyAvailableCredentials` is ignored. Works with dart2js and dart2wasm. See the [web guide](./doc/guides/web.md). |

Building for iOS/macOS requires Xcode 26.2+ (the plugin references `ASCredentialDataManager` for the Signal API). The minimum deployment targets above are unchanged.

Both Swift Package Manager and CocoaPods are supported on iOS and macOS via the shared `darwin/` package.

## Tested on

Version 0.2.0, 2026-12-22. Devices were tested by hand with the example app; Chrome was an automated run.

- **iPhone 14 Pro, iOS 27.2.1 (Vietnamese):** passkey flows, largeBlob, PRF, signals, `savePassword` and password `signIn` worked. No passkey with `preferImmediatelyAvailableCredentials` gave `noCredentialsAvailable`; closing the sheet gave `userCancelled`, also after a failed Face ID.
- **Mac, macOS 27.0.1 (Touch ID):** passkey register and sign-in, PRF, largeBlob, signals and cancel worked. `registerConditionally` ended with `conditionalCreateNotPerformed`.
- **Pixel 8, Android 16 (Google Password Manager):** passkey and password flows, PRF, signals and `registerConditionally` worked. largeBlob returned nothing; cause not established.
- **Chrome 159, virtual authenticator only:** register, sign-in, PRF, largeBlob and signals.

Not tested: Safari, physical security keys, iOS 17/18 devices (an iOS 18.3 simulator ran the automated tests), successful conditional create on macOS or Chrome, the macOS `savePassword` error, password `signIn` on macOS.

Not recorded: the outcome of `registerConditionally` on the iPhone, and dismissing the Android sheet.

## 🚀 Installation

**Building for iOS/macOS requires Xcode 26.2+.**

Add `flutter_passkey_service` to your `pubspec.yaml`:

```yaml
dependencies:
  flutter_passkey_service: ^0.2.0
```

Run:
```bash
flutter pub get
```

## Migration to 0.1.0

1. **iOS/macOS user handle.** Passkeys registered on iOS/macOS with 0.0.x carry a user handle equal to the UTF-8 bytes of the `userId` string you passed. Their assertions still return the same `userHandle` as before. New registrations use the base64url-decoded bytes, matching Android. If your server compares `userHandle` to its stored `user.id`, accept both forms during the transition or re-register iOS users. iOS/macOS now decode `user.id` as base64url bytes exactly as Android does. A string that happens to be valid base64 but is not your intended handle (for example `user-123`) decodes to unintended bytes rather than failing, so base64url-encode your handle before sending it. `invalidFormat` is returned only when the string cannot be decoded at all or decodes to zero bytes.
2. **JSON defaults.** If you relied on the plugin adding `userVerification: required` or `authenticatorAttachment: platform` to server JSON, send them from the server.
3. **CocoaPods apps:** run `pod install` in `ios/` and `macos/` after upgrading.

---

## 🔧 Domain Verification Setup

⚠️ **Important**: Passkeys require cryptographic proof that your app is tied to a specific web domain. **Domain verification is mandatory** on iOS, macOS and Android. On web the browser checks `rpId` against the page origin instead; see [Web setup](#web-setup).

### iOS Setup (Apple App Site Association)

1. **Add Capability**: In Xcode, go to your target's **Signing & Capabilities**, add **Associated Domains**, and enter `webcredentials:yourdomain.com`.
2. **Host Association File**: Create an `apple-app-site-association` file (no `.json` extension) and host it at `https://yourdomain.com/.well-known/apple-app-site-association`.

   ```json
   {
     "webcredentials": {
       "apps": ["TEAMID.com.yourcompany.yourapp"]
     }
   }
   ```
   *(Ensure Response Content-Type is `application/json`)*

### Android Setup (Digital Asset Links)

> **Build toolchain:** the plugin's Android module compiles with Java 17 and targets the AGP 9 / Kotlin 2.4 toolchain. It relies on AGP 9 built-in Kotlin or Flutter's Gradle plugin to apply `kotlin-android`. Apps need JDK 17+ and Flutter 3.44+ (example built with Gradle 9.5 / AGP 9.3.1 / KGP 2.4.20).

1. **Get SHA256 Fingerprint**: Obtain the SHA256 signature of your release and debug keystores.
2. **Host Asset Links File**: Create an `assetlinks.json` file and host it at `https://yourdomain.com/.well-known/assetlinks.json`.

   ```json
   [{
     "relation": ["delegate_permission/common.get_login_creds", "delegate_permission/common.handle_all_urls"],
     "target": {
       "namespace": "android_app",
       "package_name": "com.yourcompany.yourapp",
       "sha256_cert_fingerprints": ["YOUR_SHA256_FINGERPRINT"]
     }
   }]
   ```
   *(Ensure Response Content-Type is `application/json`)*

---

## Web setup

Flutter web needs no association files. Instead:

- Serve the page over `https`, or from `localhost` during development. Outside a secure context the browser hides WebAuthn, so `register` and `authenticate` fail and `getClientCapabilities()` reports the WebAuthn keys as `false`.
- `rpId` must be the page's host or a parent domain of it, but not a public suffix (not `com` or `co.uk`). A mismatch fails with `PasskeyErrorType.securityViolation`.
- The `clientDataJSON.origin` your server sees is `https://<domain>` (or `http://localhost:8080` locally), not the `android:apk-key-hash:` origin used on Android. Allow every origin you ship on your server.
- Call `register` and `authenticate` from a user gesture such as a button tap. Safari rejects requests without one.

To test locally, use `localhost` as the `rpId`:

```bash
flutter run -d chrome --web-hostname localhost --web-port 8080
```

Conditional get / autofill is not supported on web. Windows and Linux remain unsupported. See the [web guide](./doc/guides/web.md) for details.

---

## 💻 Usage Guide

Import both libraries. The main library has the `FlutterPasskeyService` API, `ClientCapabilities` and `SignInResult`. The request, response and error types (such as `PasskeyException` and `PasskeyErrorType`) are in `pigeons/messages.g.dart`. The snippets below assume both imports.

### 1. Registration Flow

Create a new Passkey credential for the user. Usually, you request creation options from your backend.

```dart
import 'package:flutter_passkey_service/flutter_passkey_service.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';

Future<void> registerPasskey() async {
  try {
    final options = FlutterPasskeyService.createRegistrationOptions(
      challenge: 'base64url-encoded-challenge-from-server',
      rpName: 'Your App Name',
      rpId: 'yourdomain.com', // Must match verified domain
      userId: 'dXNlci11bmlxdWUtaWQ', // base64url of your user handle bytes
      username: 'user@example.com',
      displayName: 'John Doe',
    );
    
    // Perform biometric authentication to create the Passkey
    final response = await FlutterPasskeyService.register(options);
    
    // Send `response` back to your server to store the public key
    print('Registration successful: ${response.id}');
  } on PasskeyException catch (e) {
    print('Registration failed: ${e.message}');
  }
}
```

### 2. Authentication Flow

Authenticate a user with an existing Passkey.

```dart
Future<void> authenticate() async {
  try {
    final request = FlutterPasskeyService.createAuthenticationOptions(
      challenge: 'base64url-encoded-challenge-from-server',
      rpId: 'yourdomain.com', // Must match verified domain
    );
    
    // Prompt biometric authentication
    final response = await FlutterPasskeyService.authenticate(request);
    
    // Send `response` back to your server to verify the signature
    print('Authentication successful: ${response.id}');
  } on PasskeyException catch (e) {
    print('Authentication failed: ${e.message}');
  }
}
```

### 3. Working with Server JSON

Often, your server will generate the WebAuthn options directly as JSON. The plugin natively supports parsing these.

```dart
// Register
final serverRegistrationJson = await backend.getRegistrationOptions();
final registerOptions = FlutterPasskeyService.createRegistrationOptionsFromJson(serverRegistrationJson);
final regResponse = await FlutterPasskeyService.register(registerOptions);

// Authenticate
final serverAuthJson = await backend.getAuthenticationOptions();
final authOptions = FlutterPasskeyService.createAuthenticationOptionsFromJson(serverAuthJson);
final authResponse = await FlutterPasskeyService.authenticate(authOptions);
```

You can also export options back to JSON for debugging:
```dart
print(registerOptions.toJsonString());
```

### 4. Error Handling

The plugin provides a unified `PasskeyException` with typed errors.

```dart
try {
  await FlutterPasskeyService.authenticate(request);
} on PasskeyException catch (e) {
  switch (e.errorType) {
    case PasskeyErrorType.userCancelled:
      print('User cancelled the biometric prompt');
      break;
    case PasskeyErrorType.noCredentialsAvailable:
      print('No passkeys found for this site.');
      break;
    case PasskeyErrorType.platformNotSupported:
      print('Passkeys are not supported on this OS version.');
      break;
    case PasskeyErrorType.domainNotAssociated:
      print('Domain verification failed. Check assetlinks.json / apple-app-site-association.');
      break;
    default:
      print('Unhandled passkey error: ${e.message}');
  }
}
```

### 5. WebAuthn Extensions (PRF & Large Blob)

**PRF (Key Encryption Key)**
The PRF extension allows you to derive a symmetric key (KEK) during authentication, tied strictly to the passkey. This is perfect for encrypting local offline game saves or profiles.

```dart
// 1. Enable PRF during Registration
final regOptions = FlutterPasskeyService.createRegistrationOptions(
  /* ... */
  enablePrf: true, 
);

// 2. Derive Key during Authentication
final authOptions = FlutterPasskeyService.createAuthenticationOptionsFromJson(serverAuthJson);
// Send your salt to derive the KEK
authOptions.extensions = AuthGenerateOptionExtension(
  prf: PrfExtensionInput(eval: {'first': 'base64url-encoded-salt-here'})
);
final response = await FlutterPasskeyService.authenticate(authOptions);
final derivedKey = response.clientExtensionResults?.prf?.results?['first'];
```

**Large Blob Storage**
The Large Blob extension lets you store up to 1KB of arbitrary data with the passkey.

On Android, largeBlob depends on the credential provider. In our test on a Pixel 8 (Android 16) with Google Password Manager it returned nothing. Check `clientExtensionResults.largeBlob.supported` after registration and keep a fallback.

```dart
import 'dart:typed_data';

import 'package:flutter_passkey_service/flutter_passkey_service.dart';

// 1. Enable Large Blob Support during Registration
final regOptions = FlutterPasskeyService.createRegistrationOptions(
  /* ... */
  enableLargeBlob: true,
);

// 2. Write Data during Authentication
final authOptionsWrite = FlutterPasskeyService.createAuthenticationOptions(
  /* ... */
  largeBlobWrite: Uint8List.fromList('Hello World'.codeUnits),
);
await FlutterPasskeyService.authenticate(authOptionsWrite);

// 3. Read Data during Authentication
final authOptionsRead = FlutterPasskeyService.createAuthenticationOptions(
  /* ... */
  largeBlobRead: true,
);
final response = await FlutterPasskeyService.authenticate(authOptionsRead);
final blobData = response.clientExtensionResults?.largeBlob?.blob;
```

### 6. Check capabilities

`getClientCapabilities()` is best-effort and never shows UI. Each key is `true` when the OS exposes the API, `false` when it definitely does not, and `null` when unknown (the same as a missing key in WebAuthn `getClientCapabilities()`). On Android, keys that depend on the credential provider are `null`. On web the values come from the browser's `PublicKeyCredential.getClientCapabilities()` when it exists, otherwise from probing individual APIs, and keys the browser cannot answer are `null`.

```dart
final caps = await FlutterPasskeyService.getClientCapabilities();
if (caps.prf == true) {
  // Offer PRF-based features.
}
final canUseSecurityKey = caps.securityKey == true;
```

See [Capabilities and security keys](./doc/guides/capabilities-and-security-keys.md) for the per-platform values.

### 7. Conditional passkey upgrade

Call `registerConditionally()` right after a successful password sign-in to offer a passkey. It uses the platform authenticator only (`hints` and `authenticatorAttachment` are ignored) and needs iOS 18+ / macOS 15+; below that it throws `platformNotSupported`. On Android it uses Credential Manager `isConditional`. On web it runs `navigator.credentials.create` with `mediation: 'conditional'`, and only when the browser reports `conditionalCreate`; otherwise it throws `platformNotSupported`.

```dart
try {
  await FlutterPasskeyService.registerConditionally(options);
} on PasskeyException catch (e) {
  if (e.errorType != PasskeyErrorType.conditionalCreateNotPerformed) {
    rethrow;
  }
  // No UI was shown. Ignore and try again on the next sign-in.
}
```

If a modal `register` or `authenticate` starts while the call is pending, the pending call completes with `conditionalCreateNotPerformed`. A second `registerConditionally` replaces the first the same way.

### 8. Security keys

Pass `hints` (for example `'security-key'`, `'client-device'`, `'hybrid'`) to `createRegistrationOptions` and `createAuthenticationOptions`, or send them in the server JSON. On iOS and macOS they help decide whether a hardware security key is offered.

`createRegistrationOptions` defaults `authenticatorAttachment` to `'platform'`, so pass `'cross-platform'` to register a security key. For registration:

- `hints: ['security-key']` alone: security key only, whatever the attachment.
- Otherwise, `'platform'` (the builder default): platform passkeys only, even if the hints include `security-key` among others.
- Otherwise, `'cross-platform'`: platform passkeys (including hybrid / QR) and security keys.
- Otherwise, no attachment (server JSON or the model class only): both if the hints include `security-key`, else platform passkeys only.

For authentication, `authenticatorAttachment` plays no part:

- `hints: ['security-key']` alone: security key only.
- Any other non-empty hints, or an `allowCredentials` entry with a `usb`, `nfc` or `ble` transport: platform passkeys and security keys.
- Neither: platform passkeys only.

PRF and largeBlob are not applied to security keys on Apple.

```dart
final options = FlutterPasskeyService.createRegistrationOptions(
  /* ... */
  authenticatorAttachment: 'cross-platform',
  hints: ['security-key'],
);
```

On Android, `hints` and `authenticatorAttachment` (including the builder's default `'platform'`) are forwarded in the request JSON and the credential provider decides. On web they are passed to the browser, which decides which authenticators to offer.

## 📚 Tutorials & Articles

To get an in-depth understanding of the transition to passwordless logins and see a complete conceptual walkthrough of this plugin, check out this comprehensive guide:
- 📖 [**Unlock the Future of Authentication: A Guide to Passwordless Login with Passkey**](https://dev.to/tri_dev_dhm/unlock-the-future-of-authentication-a-guide-to-passwordless-login-with-passkey-516b)

## 🏗️ Advanced Usage

For granular control, you can define custom options using the typed model classes directly:

```dart
final customOptions = RegisterGenerateOptionData(
  challenge: '...',
  rp: RegisterGenerateOptionRp(name: 'App', id: 'domain.com'),
  user: RegisterGenerateOptionUser(id: 'dXNlci0xMjM', name: 'user', displayName: 'User'),
  pubKeyCredParams: [
    RegisterGenerateOptionPublicKeyParams(alg: -7, type: 'public-key'), // ES256
    RegisterGenerateOptionPublicKeyParams(alg: -257, type: 'public-key'), // RS256
  ],
  timeout: 60000,
  attestation: 'direct',
  excludeCredentials: [],
  extensions: RegisterGenerateOptionExtension(credProps: true),
  authenticatorSelection: RegisterGenerateOptionAuthenticatorSelection(
    residentKey: 'required',
    userVerification: 'required',
    authenticatorAttachment: 'platform',
  ),
);
```

### 9. Signal API

Tell the credential manager what your server knows, so it can hide stale passkeys or refresh an account label. These are fire-and-forget hints: success means the request was well-formed, not that anything changed. Ids are base64url.

```dart
// A sign-in failed because the server does not know this credential id.
await FlutterPasskeyService.signalUnknownCredential(
  rpId: 'example.com',
  credentialId: credentialId,
);

// Signed-in user: pass EVERY id the server still accepts.
await FlutterPasskeyService.signalAllAcceptedCredentials(
  rpId: 'example.com',
  userId: userId,
  allAcceptedCredentialIds: acceptedIds,
);

await FlutterPasskeyService.signalCurrentUserDetails(
  rpId: 'example.com',
  userId: userId,
  name: 'user@example.com',
  displayName: 'John Doe', // ignored on iOS/macOS
);
```

Needs iOS/macOS 26.0+ (older throws `platformNotSupported`), Android via Credential Manager (provider-dependent), or a browser that exposes `PublicKeyCredential.signal*`. An incomplete `allAcceptedCredentialIds` list can hide valid passkeys. See the [Signal API guide](./doc/guides/signal-api.md), including the key-rotation recipe.

### 10. Passwords

`signIn()` shows one system sheet that offers saved passwords and passkeys, and returns whichever the user picks. `authenticate()` stays passkey-only.

```dart
final options = FlutterPasskeyService.createAuthenticationOptionsFromJson(serverJson);

try {
  final result = await FlutterPasskeyService.signIn(passkey: options);
  switch (result) {
    case PasskeySignInResult(:final credential):
      // Send the assertion to your server, as with authenticate().
      await verifyOnServer(credential);
    case PasswordSignInResult(:final username, :final password):
      // Send to your own login endpoint. Do not log or persist the password.
      await loginWithPassword(username, password);
  }
} on PasskeyException catch (e) {
  // userCancelled and noCredentialsAvailable are expected outcomes.
}
```

Pass `password: false` for a passkey-only sheet, or omit `passkey` for passwords only. Omitting `passkey` and passing `password: false` throws `invalidParameters`.

After a form login, offer to save the password:

```dart
await FlutterPasskeyService.savePassword(
  username: 'user@example.com',
  password: password,
  domain: 'example.com',
  title: 'Example', // optional
);
```

`signIn` and `savePassword` are modal: a pending `registerConditionally()` is cancelled and completes with `conditionalCreateNotPerformed`.

| | `signIn` | `savePassword` |
|---|---|---|
| Android | Password and passkey options in one Credential Manager request | Credential Manager password create request; `domain` and `title` are ignored. Needs a password provider such as Google Password Manager |
| iOS | Password and passkey in one controller, iOS 16+ | iOS 26.2+ only; `domain` becomes the `ASAutoFillURLScope` host. Below 26.2: `platformNotSupported`, no fallback |
| macOS | Same as iOS, macOS 13+ | `platformNotSupported` (API unavailable on macOS) |
| Web | Passkey only; `password` is ignored; without `passkey` it throws `platformNotSupported`. The browser `PasswordCredential` API is not used | `platformNotSupported` |

`getClientCapabilities()` reports this through `passwordSignIn` and `passwordSave`. The system only offers saved credentials for your domain when the same [domain verification](#-domain-verification-setup) as passkeys is in place (`webcredentials` on Apple, Digital Asset Links on Android). See the [Passwords guide](./doc/guides/passwords.md) for the password-to-passkey migration flow.

## How it compares

Facts below were checked against each package's pub.dev page on 2026-10-03. Verify before choosing; both projects move quickly.

| | flutter_passkey_service | [passkeys](https://pub.dev/packages/passkeys) (Corbado) | [local_auth](https://pub.dev/packages/local_auth) |
|---|---|---|---|
| Purpose | WebAuthn passkey registration and assertion against your own server | WebAuthn passkey registration and assertion, optional Corbado backend | Device-local biometric prompt only; no server-verifiable credential |
| Platforms | iOS, macOS, Android, Web | iOS, macOS, Android, Web, Windows | iOS, macOS, Android, Windows |
| PRF extension | Yes (iOS 18+, macOS 15+, Android) | Yes (iOS 18+, macOS 15+, Android, Web, Windows) | n/a |
| largeBlob extension | Yes (iOS 17+, macOS 14+; Android depends on the provider) | Not documented on pub.dev as of 2026-10 | n/a |
| Server JSON helpers | `createRegistrationOptionsFromJson` / `createAuthenticationOptionsFromJson` | Typed request objects | n/a |
| Platform channel | Pigeon (generated, type-safe) | Federated plugin | Federated plugin |
| Security keys | Yes on iOS / macOS (see [guide](./doc/guides/capabilities-and-security-keys.md)); Android via the provider | Not checked | n/a |
| Conditional create | Yes (iOS 18+, macOS 15+, Android, browsers that report `conditionalCreate`) | Not checked | n/a |
| Signal API | Yes (iOS 26.0+, macOS 26.0+, Android, browsers that expose `PublicKeyCredential.signal*`) | Not checked | n/a |
| License | MIT | BSD-3-Clause | BSD-3-Clause |

Rows marked 'Not checked' were added after 2026-10-03.

Choose **flutter_passkey_service** when you want a small, backend-agnostic passkey client for iOS, macOS, Android and web with PRF and largeBlob. Choose **passkeys** when you also need Windows. Use **local_auth** only for gating UI behind a biometric check, since it produces nothing a server can verify.

## FAQ

**What is a passkey?**
A passkey is a FIDO2 / WebAuthn credential: a public-private key pair created by the device, unlocked with biometrics or the device PIN, and synced through iCloud Keychain or Google Password Manager. The server stores only the public key, so there is no password to phish or leak.

**Does flutter_passkey_service work with any WebAuthn backend?**
Yes. It exchanges standard WebAuthn JSON (`PublicKeyCredentialCreationOptionsJSON` / `PublicKeyCredentialRequestOptionsJSON`) and returns the standard credential response fields. Any relying-party library can verify the result. See the [server integration guide](./doc/guides/server-integration.md).

**Which OS versions are required?**
iOS 16.0, macOS 13.0 and Android 9 (API 28) with Google Play services. On web, a browser with WebAuthn support in a secure context. The Android library compiles for minSdk 23 but Credential Manager passkeys need API 28+. Building the Android side needs JDK 17+ and Flutter 3.44+ (the module targets AGP 9 / Kotlin 2.4; the example builds with Gradle 9.5). PRF needs iOS 18 / macOS 15; largeBlob needs iOS 17 / macOS 14.

**Does it support Flutter web, Windows or Linux?**
Flutter web is supported: the same `register` and `authenticate` calls run `navigator.credentials.create` / `get` in the browser. The page must be served over https or `localhost`, and no AASA or assetlinks files are needed. See [Web setup](#web-setup) and the [web guide](./doc/guides/web.md). Windows and Linux are not supported.

**Do passkeys sync between a user's devices?**
Yes, through the platform provider: iCloud Keychain on Apple devices and Google Password Manager on Android. Cross-ecosystem sign-in uses the hybrid (QR code) flow that the OS presents automatically.

**Why do I get `domainNotAssociated` on iOS?**
Apple could not validate `https://<rpId>/.well-known/apple-app-site-association` for your Team ID and bundle ID, or the Associated Domains capability is missing. See [troubleshooting](./doc/guides/troubleshooting.md).

**Why do I get `noCredentialsAvailable`?**
No passkey exists for `rpId` on this device or in the synced keychain, or `allowCredentials` listed IDs the device does not have. Offer registration, or send an empty `allowCredentials` list for discoverable sign-in.

**How do I derive an encryption key from a passkey?**
Register with `enablePrf: true`, then authenticate with `prfEval: {'first': base64urlSalt}` and read `response.clientExtensionResults?.prf?.results?['first']`. The 32-byte output is suitable as a key-encryption key for local data. See the [PRF guide](https://github.com/minhtri1401/flutter_passkey_service/blob/main/kek_feature_article.md).

**Can I store data on the passkey?**
Yes, up to about 1 KB with the largeBlob extension. Register with `enableLargeBlob: true`, then authenticate with `largeBlobWrite: bytes` or `largeBlobRead: true`. On Android it depends on the credential provider; see [troubleshooting](./doc/guides/troubleshooting.md#largeblob-results-are-null). See the [largeBlob guide](https://github.com/minhtri1401/flutter_passkey_service/blob/main/large_blob_article.md).

**Does it support hardware security keys?**
Yes. On iOS and macOS, register with `authenticatorAttachment: 'cross-platform'` (`createRegistrationOptions` defaults to `'platform'`), or with `hints: ['security-key']` alone for a security key only. To sign in, pass `hints` or a `usb`, `nfc` or `ble` transport. On Android the request JSON is forwarded and the provider decides; on web the browser decides. See [Security keys](#8-security-keys).

**Does it support conditional UI (passkey autofill)?**
Conditional create, yes: `registerConditionally()` upgrades a password sign-in to a passkey (iOS 18+ / macOS 15+ / Android / browsers that report `conditionalCreate`). Conditional get (passkey autofill in a text field) is not in 0.2.0.

**How do I keep passkeys in sync with my server?**
Use the Signal API: `signalAllAcceptedCredentials` after the server changes a user's credentials, `signalUnknownCredential` after a sign-in with an id the server does not know, and `signalCurrentUserDetails` after a name change. For key rotation, register the new passkey, let the server store it and delete the old one, then pass every remaining id to `signalAllAcceptedCredentials`. See the [Signal API guide](./doc/guides/signal-api.md).

**Can it also handle passwords?**
Yes, in a limited way. `signIn()` offers saved passwords and passkeys in one system sheet on Android, iOS and macOS, and `savePassword()` offers to save a password on Android and on iOS 26.2+. Web is passkey-only for `signIn` and does not support `savePassword`. The plugin returns the credentials to your app; verifying them is up to your server. See [Passwords](#10-passwords) and the [Passwords guide](./doc/guides/passwords.md).

**How is this different from local_auth?**
`local_auth` shows a biometric prompt and returns a boolean; nothing is sent to a server. `flutter_passkey_service` produces a signed WebAuthn assertion that your server verifies, so it replaces the password rather than guarding the UI.

**What changed in 0.1.0?**
`ios/` and `macos/` merged into one `darwin/` Swift package with SPM support, iOS/macOS now base64url-decode `user.id` like Android, the JSON helpers stopped injecting defaults, and several option fields became nullable. See [Migration to 0.1.0](#migration-to-010) and the [CHANGELOG](./CHANGELOG.md).

## Guides

- [Error reference](./doc/guides/error-reference.md): every `PasskeyErrorType` value, which platform raises it, and what to do.
- [Server integration](./doc/guides/server-integration.md): JSON shapes, base64url rules, user handle and origin handling.
- [Capabilities and security keys](./doc/guides/capabilities-and-security-keys.md): `getClientCapabilities()` per platform, the conditional upgrade flow, security-key and `hints` rules.
- [Passwords](./doc/guides/passwords.md): `signIn`, `savePassword` and moving users from passwords to passkeys.
- [Signal API](./doc/guides/signal-api.md): when to call each signal method, per-platform behaviour, errors and the key-rotation recipe.
- [Flutter web](./doc/guides/web.md): setup, `rpId` and origin rules, option conversion, capabilities, conditional create, error mapping and limitations.
- [Troubleshooting](./doc/guides/troubleshooting.md): domain association, "no credentials", emulators, macOS entitlements, web.
- [Deriving a Key Encryption Key with PRF](https://github.com/minhtri1401/flutter_passkey_service/blob/main/kek_feature_article.md) and [storing data with largeBlob](https://github.com/minhtri1401/flutter_passkey_service/blob/main/large_blob_article.md).
- [API reference on pub.dev](https://pub.dev/documentation/flutter_passkey_service/latest/).

## 🔐 Security Considerations

- **Server-Side Verification**: This plugin only handles the client-side component of WebAuthn. You MUST securely verify the cryptographic signatures on your backend.
- **Challenge Generation**: Challenges must be generated server-side using cryptographically secure random number generators to prevent replay attacks.
- **HTTPS**: Apple and Google require your associated domain to be served over secure HTTPS. Browsers expose WebAuthn only in a secure context (https or `localhost`).
- **Verification Result**: Always use `clientDataJSON`, `authenticatorData`, and `signature` to securely verify the passkey login or credential registration.

## 🤝 Contributing & Support

- **Repository**: [GitHub](https://github.com/minhtri1401/flutter_passkey_service)
- **Issue Tracker**: [Report a bug or request a feature](https://github.com/minhtri1401/flutter_passkey_service/issues)
- Contributions are welcome! Read the `CONTRIBUTING.md` for guidelines.

### 🌟 Contributors

Thanks to these wonderful people who have contributed to the project:

| Contributor | Contribution |
|-------------|--------------|
| [@minhtri1401](https://github.com/minhtri1401) | Project creator & maintainer — iOS & Android implementation, PRF and Large Blob extensions |
| [@hhanh00](https://github.com/hhanh00) | macOS platform support ([#2](https://github.com/minhtri1401/flutter_passkey_service/pull/2)) |

Want your name here? Check out [CONTRIBUTING.md](./CONTRIBUTING.md) and open a pull request!

## 📄 License

This project is licensed under the MIT License - see the `LICENSE` file for details.