# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-22

### ⚠️ Breaking
- **`appid` is now `String?`:** `AuthGenerateOptionExtension.appid` was a `bool?`; per WebAuthn it is the FIDO U2F AppID URL. Migration: pass the AppID URL (for example `'https://example.com/app-id.json'`) instead of `true`, or `null` to omit. The `clientExtensionResults.appid` output stays a `bool?`.

- **Xcode 26.2+ for iOS/macOS builds:** the plugin references `ASCredentialDataManager` (Signal API), so building for iOS or macOS requires Xcode 26.2 or newer. Deployment targets are unchanged (iOS 16, macOS 13).

- **Minimum Flutter and Dart versions:** every platform now needs Flutter 3.44.0 or newer and Dart 3.12 or newer (0.1.0 needed Flutter 3.24.0 and Dart 3.8.1).

- **Android toolchain:** the plugin's Android module now compiles with Java 17 and targets the AGP 9 / Kotlin 2.4 toolchain. It no longer applies `kotlin-android` itself; it relies on AGP 9 built-in Kotlin or on Flutter's Gradle plugin applying it. Apps need JDK 17+. The example app builds with Gradle 9.5 / AGP 9.3.1 / KGP 2.4.20.

- **Possible break:** `PasskeyErrorType.conditionalCreateNotPerformed` is a new enum case. Exhaustive `switch` statements over `PasskeyErrorType` without a `default` branch will stop compiling.

### Added
- Flutter Web support. `register`, `authenticate`, `getClientCapabilities()` and `registerConditionally()` run on `navigator.credentials` with the same Dart API and `PasskeyException` errors as mobile; options and responses use the browser's JSON helpers when present with a built-in fallback, and conditional create runs only when the browser reports `conditionalCreate`. Needs a secure context (https or `localhost`); conditional get / autofill is not supported. Works with dart2js and dart2wasm. New guide `doc/guides/web.md`.
- `FlutterPasskeyService.getClientCapabilities()` returns a `ClientCapabilities` with 12 best-effort `bool?` keys (`true` supported, `false` not, `null` unknown).
- `FlutterPasskeyService.registerConditionally(options)` for an opportunistic passkey upgrade after a password sign-in. It can fail without UI with the new `PasskeyErrorType.conditionalCreateNotPerformed`; ignore it and retry on the next sign-in. Needs iOS 18 / macOS 15; uses Credential Manager `isConditional` on Android.
- `hints` parameter on `createRegistrationOptions` and `createAuthenticationOptions`.
- Security key support on iOS and macOS, driven by `authenticatorAttachment` and `hints`. PRF and largeBlob are not applied to security keys.
- New guide `doc/guides/capabilities-and-security-keys.md`.
- Signal API: `FlutterPasskeyService.signalUnknownCredential`, `signalAllAcceptedCredentials` and `signalCurrentUserDetails` hint to the credential manager which passkeys the server still accepts. Android uses `CredentialManager.signalCredentialState`; iOS/macOS 26.0+ use `ASCredentialUpdater` (26.0-26.1) or `ASCredentialDataManager` (26.2+); web uses `PublicKeyCredential.signal*` when the browser exposes it. Success only means the request was well-formed. `displayName` is ignored on Apple platforms. Ids are validated as base64url in Dart. New guide `doc/guides/signal-api.md` with a key-rotation recipe.
- `FlutterPasskeyService.signIn({passkey, password = true})` shows one system sheet with saved passwords and passkeys and returns a sealed `SignInResult` (`PasskeySignInResult` or `PasswordSignInResult`). `authenticate` stays passkey-only. On web `signIn` is passkey-only.
- `FlutterPasskeyService.savePassword({username, password, domain, title})` offers to save a password: Android Credential Manager, iOS 26.2+; `platformNotSupported` on older iOS, macOS and web.
- New guide `doc/guides/passwords.md` for password-to-passkey migration.

### Fixed
- iOS/macOS: with `preferImmediatelyAvailableCredentials` and no local passkey, devices set to a language other than English could report `userCancelled` instead of `noCredentialsAvailable`. Detection no longer depends on the English error text in that case.
- base64url credential ids and user handles given with `=` padding are stripped of the padding before they reach the platform (signals, `user.id`, exclude and allow credential ids).
- Android `register`, `authenticate` and signal calls reply exactly once, even if the reply callback throws.

### Changed
- `appid` is passed through on Android and accepted but ignored on iOS/macOS for non-browser apps (Apple restricts it to web browsers); `clientExtensionResults.appid` is always null there.
- `createAuthenticationOptions(allowedCredentialIds: ...)` no longer adds `transports: ['internal', 'hybrid']` to each credential, so passkeys on USB/NFC security keys can be used through it. Behaviour change: users on web and Android may now be offered a security key; on iOS and macOS a security key still needs `hints`. To narrow the choice, pass `allowCredentials` with `transports`.
- On iOS and macOS, `authenticatorAttachment: 'cross-platform'` now offers security keys alongside platform passkeys. Servers that already send `cross-platform` will show the security-key option to Apple users.

## [0.1.0] - 2026-09-20

### ⚠️ Breaking
- **Dart API:** `RegisterGenerateOptionData.timeout`, `.authenticatorSelection` (and its four fields), `AuthGenerateOptionResponseData.timeout`, `.userVerification`, and credential-descriptor `transports` are now nullable. Code that reads them without a null check, or that relied on `createRegistrationOptionsFromJson` / `createAuthenticationOptionsFromJson` injecting defaults, must be updated.
- **iOS/macOS user handle:** `user.id` is now base64url-decoded before registration (matching Android). Servers comparing `userHandle` to a raw string will see a different value for newly registered iOS/macOS passkeys. See Migration.
- **Native layout:** `ios/` and `macos/` are replaced by `darwin/`. CocoaPods users must re-run `pod install`; Flutter 3.24+ with SPM needs no action.

### Changed
- **Shared Darwin package.** `ios/` and `macos/` are replaced by one `darwin/` Swift package with a `Package.swift` (Swift Package Manager) and a single podspec (CocoaPods). Apps on Flutter 3.24+ with SPM enabled build the plugin as a Swift package; other apps keep using CocoaPods.
- **iOS/macOS user handle now follows the WebAuthn JSON format.** `user.id` is base64url-decoded before being handed to the authenticator, matching Android. See Migration.
- **`createRegistrationOptionsFromJson` / `createAuthenticationOptionsFromJson` no longer inject defaults.** Fields the server omits (`timeout`, `userVerification`, `authenticatorSelection` and its members, credential `transports`) stay null and are left to the platform. `createRegistrationOptions` / `createAuthenticationOptions` keep their explicit defaults.
- Pigeon models: `timeout`, `userVerification`, `authenticatorSelection` (and its four fields) and credential `transports` are nullable.
- Android: `androidx.credentials` 1.6.0 (stable); `play-services-auth` dependency removed.

### Added
- iOS/macOS apply `displayName`, `userVerification` and `attestation` from the options.
- iOS 18+ / macOS 15+ evaluate PRF salts at registration when `extensions.prf.eval` is set, returning `clientExtensionResults.prf.results` like Android.
- Android forwards `hints`, `attestationFormats` and the `appid` extension.
- Kotlin unit tests for request JSON, response parsing and exception mapping.

### Fixed
- iOS 18+ / macOS 15+ excluded-credential matches now map to `excludeCredentialsMatch` instead of `unknownError`.
- "No credentials" and "domain not associated" detection no longer depends on one exact English sentence; it scans the error's description, failure reason, debug description and underlying errors. Matching is still against English needles, so on a non-English device a no-credentials cancel may still surface as `userCancelled`.
- Android no longer crashes when a credential provider omits optional response fields (`transports`, `authenticatorData`, `publicKey`, `publicKeyAlgorithm`, `userHandle`); a missing required field yields `invalidResponse`.
- iOS/macOS report `transports: ["internal", "hybrid"]` and `null` (not `""`) for fields AuthenticationServices does not expose.
- A second `register`/`authenticate` call while one is pending fails fast with `operationNotSupported` instead of hanging the first call forever.
- Stale macOS `Messages.swift` eliminated (single generated file).
- Android maps a WebAuthn `InvalidStateError` during registration (an `excludeCredentials` entry matched) to `excludeCredentialsMatch`, the same type iOS/macOS return.

### Migration
1. **iOS/macOS user handle.** Passkeys registered on iOS/macOS with 0.0.x carry a user handle equal to the UTF-8 bytes of the `userId` string you passed. Their assertions still return the same `userHandle` as before. New registrations use the base64url-decoded bytes, matching Android. If your server compares `userHandle` to its stored `user.id`, accept both forms during the transition or re-register iOS users. iOS/macOS now decode `user.id` as base64url bytes exactly as Android does. A string that happens to be valid base64 but is not your intended handle (for example `user-123`) decodes to unintended bytes rather than failing, so base64url-encode your handle before sending it. `invalidFormat` is returned only when the string cannot be decoded at all or decodes to zero bytes.
2. **JSON defaults.** If you relied on the plugin adding `userVerification: required` or `authenticatorAttachment: platform` to server JSON, send them from the server.
3. **CocoaPods apps:** run `pod install` in `ios/` and `macos/` after upgrading.

## [0.0.7] - 2026-04-22

### Added
- **macOS platform support**: Full passkey registration and authentication on macOS 13.0+ via the native `AuthenticationServices` framework. Contributed by [@hhanh00](https://github.com/hhanh00) in [#2](https://github.com/minhtri1401/flutter_passkey_service/pull/2).
- PRF extension support on macOS 15.0+ for deterministic symmetric key (KEK) derivation.
- Large Blob extension support on macOS 14.0+ for on-authenticator blob storage.
- `preferImmediatelyAvailableCredentials` flag exposed across all platforms for prompt behavior control.

### Fixed
- Corrected macOS podspec platform declaration from `:osx, '10.14'` to `:osx, '13.0'` so the pod manifest aligns with the `@available(macOS 13.0, *)` runtime gating in the plugin Swift sources. This prevents CocoaPods from attempting to build for unsupported macOS versions.
- Replaced placeholder metadata (`http://example.com` homepage, generic author) in the macOS podspec with the repository homepage and plugin author.

## [0.0.6]

### Fixed
- Replaced hardcoded `username: "username"` in Passkey authentication and registration responses with dynamically passed usernames for registration and empty strings for authentication across iOS and Android, conforming strictly with the WebAuthn standard and correct mapping expectations.

## [0.0.5] - 2026-03-21

### Added
- **WebAuthn Large Blob Extension**: Support for storing and retrieving up to 1KB of opaque data directly on the passkey authenticator hardware across iOS 17+ and Android.
- Comprehensive JSON parsing support and unit tests for the `largeBlob` WebAuthn extension.

## [0.0.4] - 2026-03-21

### Added
- Included `hints`, `attestationFormats`, and `extensions` to WebAuthn creation underlying parameters for robust JSON mapping.
- Implemented `clientExtensionResults` support within authentication response payloads.
- **WebAuthn PRF (Key Encryption Key)** extension support across iOS 18+ and Android Credential Manager, allowing extraction of symmetric keys from deterministic PRF salts directly during authentication.
- Added `enablePrf` parameter directly to `createRegistrationOptions` for enabling PRF evaluation during passkey registrations.
- Added PRF KEK Extraction Example directly inside the `example` application's UI demonstrating symmetric key derivation.

### Changed
- Standardized and completely overhauled `README.md` to remove duplicated guides, ensuring much clearer setup instructions for both iOS and Android.
- Expanded the Dart unit test suite extensively to verify missing field defaults and string JSON edge cases natively.

### Fixed
- Migrated explicitly nullable fields (`userHandle`, `authenticatorAttachment`, `publicKey`, etc.) in `messages.dart` to fully align natively with the permissive WebAuthn standard and prevent FIDO hardware decoder issues.

## [0.0.3] - 2025-09-09

### Added
- Enhanced JSON integration support for server communication
- New helper methods for creating options from server JSON responses
- JSON serialization extension methods for debugging and logging
- Improved developer experience with comprehensive API documentation

### Enhanced
- Updated documentation with detailed JSON workflow examples
- Added production-ready integration examples
- Improved error handling documentation
- Enhanced comprehensive guide with server integration patterns

## [0.0.2] - 2024-09-07

### Added
- Initial release of Flutter Passkey Service
- Cross-platform support for iOS 16.0+ and Android API 28+
- WebAuthn compliant passkey registration and authentication
- Type-safe API generated with Pigeon for reliable Flutter-to-native communication
- Comprehensive error handling with `PasskeyException`
- Support for biometric authentication (Touch ID, Face ID, Fingerprint)
- Device PIN/passcode authentication support
- Cross-device passkey synchronization via platform providers
- Helper methods for creating registration and authentication options
- Complete API documentation with examples

### iOS Features
- Native iOS AuthenticationServices integration
- Support for Touch ID, Face ID, and device passcode
- Associated Domains capability support
- Graceful fallback for unsupported iOS versions

### Android Features
- Android Credential Manager API integration
- Biometric authentication support
- Google Play Services integration
- Digital Asset Links configuration support

### Developer Experience
- Professional README.md with comprehensive guides
- Type-safe API with full IntelliSense support
- Detailed error types and handling
- Example application demonstrating usage
- Unit and integration testing support

### Technical Implementation
- Pigeon-generated type-safe communication layer
- Shared exception handling across platforms
- Manual JSON serialization for compatibility
- Lazy initialization to prevent startup crashes
- Clean separation of concerns with utility classes

[0.0.7]: https://github.com/minhtri1401/flutter_passkey_service/releases/tag/v0.0.7
[0.0.6]: https://github.com/minhtri1401/flutter_passkey_service/releases/tag/v0.0.6
[0.0.5]: https://github.com/minhtri1401/flutter_passkey_service/releases/tag/v0.0.5
[0.0.4]: https://github.com/minhtri1401/flutter_passkey_service/releases/tag/v0.0.4
[0.0.3]: https://github.com/minhtri1401/flutter_passkey_service/releases/tag/v0.0.3
[0.0.2]: https://github.com/minhtri1401/flutter_passkey_service/releases/tag/v0.0.2