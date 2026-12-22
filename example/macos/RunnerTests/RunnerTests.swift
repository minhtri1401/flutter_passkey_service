import Cocoa
import FlutterMacOS
import XCTest
import AuthenticationServices

@testable import flutter_passkey_service

class RunnerTests: XCTestCase {

  func testFromBase64UrlDecodesUnpaddedInput() {
    XCTAssertEqual(Data.fromBase64Url("AQID"), Data([1, 2, 3]))
  }

  // MARK: ClientCapabilitiesBuilder

  private func caps(_ major: Int, _ minor: Int = 0, mac: Bool = false, sim: Bool = false) -> ClientCapabilities {
    ClientCapabilitiesBuilder.build(
      os: OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0),
      isMacOS: mac, isSimulator: sim)
  }

  func testCapabilitiesIOS() {
    let c16 = caps(16)
    XCTAssertEqual(c16.passkeyPlatformAuthenticator, true)
    XCTAssertEqual(c16.hybridTransport, true)
    XCTAssertEqual(c16.passwordSignIn, true)
    XCTAssertEqual(c16.securityKey, true)
    XCTAssertEqual(c16.largeBlob, false)
    XCTAssertEqual(c16.prf, false)
    XCTAssertEqual(c16.conditionalCreate, false)
    XCTAssertEqual(c16.conditionalGet, false)
    XCTAssertEqual(c16.signalUnknownCredential, false)
    XCTAssertEqual(c16.passwordSave, false)

    let c174 = caps(17, 4)
    XCTAssertEqual(c174.largeBlob, true)
    XCTAssertEqual(c174.prf, false)
    XCTAssertEqual(c174.conditionalCreate, false)

    let c18 = caps(18)
    XCTAssertEqual(c18.prf, true)
    XCTAssertEqual(c18.conditionalCreate, true)
    XCTAssertEqual(c18.signalAllAcceptedCredentials, false)

    let c26 = caps(26)
    XCTAssertEqual(c26.signalUnknownCredential, true)
    XCTAssertEqual(c26.signalAllAcceptedCredentials, true)
    XCTAssertEqual(c26.signalCurrentUserDetails, true)
    XCTAssertEqual(c26.passwordSave, false)

    XCTAssertEqual(caps(26, 2).passwordSave, true)
    XCTAssertEqual(caps(26, 2, sim: true).securityKey, false)
    XCTAssertEqual(caps(26, 2, sim: true).passwordSave, true)
    XCTAssertEqual(caps(26, 2, sim: false).securityKey, true)
  }

  func testCapabilitiesMacOS() {
    let c13 = caps(13, mac: true)
    XCTAssertEqual(c13.securityKey, true)
    XCTAssertEqual(c13.largeBlob, false)
    XCTAssertEqual(c13.prf, false)
    XCTAssertEqual(c13.conditionalCreate, false)
    XCTAssertEqual(c13.passwordSave, false)
    XCTAssertEqual(c13.conditionalGet, false)

    XCTAssertEqual(caps(14, mac: true).largeBlob, true)
    XCTAssertEqual(caps(14, mac: true).prf, false)

    let c15 = caps(15, mac: true)
    XCTAssertEqual(c15.prf, true)
    XCTAssertEqual(c15.conditionalCreate, true)
    XCTAssertEqual(c15.signalUnknownCredential, false)

    let c26 = caps(26, 2, mac: true, sim: true)
    XCTAssertEqual(c26.signalUnknownCredential, true)
    XCTAssertEqual(c26.passwordSave, false)
    XCTAssertEqual(c26.securityKey, true)
  }

  // MARK: convertConditionalCreateError

  private func asError(_ code: Int, _ description: String? = nil) -> Error {
    var info: [String: Any] = [:]
    if let d = description { info[NSLocalizedDescriptionKey] = d }
    return NSError(domain: ASAuthorizationErrorDomain, code: code, userInfo: info)
  }

  func testConditionalCreateErrorMapping() {
    // 1000 unknown, 1001 canceled, 1002 invalidResponse, 1003 notHandled, 1005 notInteractive
    for code in [1000, 1001, 1002, 1003, 1004, 1005] {
      XCTAssertEqual(convertConditionalCreateError(asError(code)).errorType, .conditionalCreateNotPerformed, "code \(code)")
    }
    XCTAssertEqual(
      convertConditionalCreateError(asError(1004, "Application is not associated with domain example.com")).errorType,
      .domainNotAssociated)
    XCTAssertEqual(convertConditionalCreateError(asError(1006)).errorType, .excludeCredentialsMatch)
    XCTAssertEqual(
      convertConditionalCreateError(NSError(domain: "Other", code: 1)).errorType,
      .conditionalCreateNotPerformed)
  }

  // MARK: canceled: no credentials vs real cancel

  private func canceled(_ reason: String?) -> Error {
    var info: [String: Any] = [:]
    if let r = reason { info[NSLocalizedFailureReasonErrorKey] = r }
    return NSError(domain: ASAuthorizationErrorDomain, code: 1001, userInfo: info)
  }

  private func mappedType(_ error: Error, _ immediate: Bool) -> PasskeyErrorType {
    convertAuthorizationError(error, preferImmediatelyAvailableCredentials: immediate).errorType
  }

  // Expected shape on a Vietnamese OS 27 (text from Apple's own string table); not yet captured on a device.
  func testLocalizedNoCredentialsCancelIsNoCredentialsAvailable() {
    XCTAssertEqual(mappedType(canceled("Không có sẵn thông tin để đăng nhập."), true), .noCredentialsAvailable)
  }

  func testEnglishNoCredentialsCancelIsNoCredentialsAvailable() {
    XCTAssertEqual(mappedType(canceled("No credentials available for login."), true), .noCredentialsAvailable)
    XCTAssertEqual(mappedType(canceled("No credentials available for login."), false), .noCredentialsAvailable)
  }

  func testRealCancelStaysUserCancelled() {
    XCTAssertEqual(mappedType(canceled(nil), true), .userCancelled)
    XCTAssertEqual(mappedType(canceled(nil), false), .userCancelled)
    XCTAssertEqual(mappedType(canceled(""), true), .userCancelled)
  }

  // Without preferImmediatelyAvailableCredentials the system shows UI, so only the English text counts.
  func testFailureReasonAloneNeedsPreferImmediately() {
    XCTAssertEqual(mappedType(canceled("Không có sẵn thông tin để đăng nhập."), false), .userCancelled)
  }

  // MARK: RequestSlots

  func testRequestSlotsTransitions() {
    var s = RequestSlots()
    XCTAssertEqual(s.beginModal(), .proceed)
    XCTAssertEqual(s.beginModal(), .reject)
    XCTAssertEqual(s.beginBackground(), .reject)
    s.finishModal()
    XCTAssertEqual(s.beginBackground(), .proceed)
    // policy: background during background replaces (matches Android)
    XCTAssertEqual(s.beginBackground(), .cancelBackgroundThenProceed)
    XCTAssertTrue(s.backgroundActive)
    XCTAssertEqual(s.beginModal(), .cancelBackgroundThenProceed)
    XCTAssertTrue(s.modalActive)
    XCTAssertEqual(s.beginBackground(), .reject)
    s.finishBackground()
    XCTAssertFalse(s.backgroundActive)
    s.finishModal()
    XCTAssertEqual(s.beginModal(), .proceed)
    s.finishModal()
    XCTAssertEqual(s.beginBackground(), .proceed)
    s.finishBackground()
    XCTAssertEqual(s.beginBackground(), .proceed)
  }

  // MARK: Authenticator selection (D3)

  func testRegistrationKinds() {
    // security-key-only hint wins over every attachment
    for a in [nil, "platform", "cross-platform"] as [String?] {
      XCTAssertEqual(registrationKinds(attachment: a, hints: ["security-key"]), [.securityKey])
    }
    XCTAssertEqual(registrationKinds(attachment: "platform", hints: []), [.platform])
    XCTAssertEqual(registrationKinds(attachment: "platform", hints: ["security-key", "hybrid"]), [.platform])
    XCTAssertEqual(registrationKinds(attachment: "cross-platform", hints: []), [.platform, .securityKey])
    XCTAssertEqual(registrationKinds(attachment: nil, hints: []), [.platform])
    XCTAssertEqual(registrationKinds(attachment: nil, hints: ["client-device"]), [.platform])
    XCTAssertEqual(registrationKinds(attachment: nil, hints: ["hybrid"]), [.platform])
    XCTAssertEqual(registrationKinds(attachment: nil, hints: ["security-key", "hybrid"]), [.platform, .securityKey])
  }

  func testAssertionKinds() {
    XCTAssertEqual(assertionKinds(hints: [], allowTransports: []), [.platform])
    XCTAssertEqual(assertionKinds(hints: [], allowTransports: ["usb"]), [.platform, .securityKey])
    XCTAssertEqual(assertionKinds(hints: [], allowTransports: ["nfc"]), [.platform, .securityKey])
    XCTAssertEqual(assertionKinds(hints: [], allowTransports: ["ble"]), [.platform, .securityKey])
    XCTAssertEqual(assertionKinds(hints: [], allowTransports: ["internal", "hybrid"]), [.platform])
    XCTAssertEqual(assertionKinds(hints: ["security-key"], allowTransports: []), [.securityKey])
    XCTAssertEqual(assertionKinds(hints: ["security-key"], allowTransports: ["usb"]), [.securityKey])
    XCTAssertEqual(assertionKinds(hints: ["security-key", "hybrid"], allowTransports: []), [.platform, .securityKey])
  }

  func testNormalizedStrings() {
    XCTAssertEqual(normalizedStrings(nil), [])
    XCTAssertEqual(normalizedStrings(["a", nil, "b"]), ["a", "b"])
  }

  func testSecurityKeyTransports() {
    XCTAssertEqual(securityKeyTransports(from: ["usb", "nfc", "ble", "internal"]), [.usb, .nfc, .bluetooth])
    XCTAssertEqual(securityKeyTransports(from: nil), SecurityKeyTransport.allSupported)
    XCTAssertEqual(securityKeyTransports(from: ["internal", "hybrid"]), SecurityKeyTransport.allSupported)
    XCTAssertEqual(transportStrings(from: [.usb, .nfc, .bluetooth]), ["usb", "nfc", "ble"])
  }

  func testSecurityKeyDescriptorsSkipInvalidIds() {
    let d = securityKeyDescriptors(ids: [(id: "AQID", transports: ["nfc"]), (id: "!!!", transports: nil)])
    XCTAssertEqual(d.count, 1)
    XCTAssertEqual(d[0].credentialID, Data([1, 2, 3]))
    XCTAssertEqual(d[0].transports, [.nfc])
  }

  func testResidentKeyPreferenceMapping() {
    XCTAssertEqual(residentKeyPreference(from: "required"), .required)
    XCTAssertEqual(residentKeyPreference(from: "preferred"), .preferred)
    XCTAssertEqual(residentKeyPreference(from: "discouraged"), .discouraged)
    XCTAssertNil(residentKeyPreference(from: nil))
  }

  // MARK: CredentialSignaler

  private func osv(_ a: Int, _ b: Int, _ c: Int) -> OperatingSystemVersion {
    OperatingSystemVersion(majorVersion: a, minorVersion: b, patchVersion: c)
  }

  func testSignalBackendSelection() {
    XCTAssertEqual(CredentialSignaler.backend(for: osv(16, 0, 0)), .unsupported)
    XCTAssertEqual(CredentialSignaler.backend(for: osv(18, 3, 0)), .unsupported)
    XCTAssertEqual(CredentialSignaler.backend(for: osv(25, 9, 0)), .unsupported)
    XCTAssertEqual(CredentialSignaler.backend(for: osv(26, 0, 0)), .updater)
    XCTAssertEqual(CredentialSignaler.backend(for: osv(26, 1, 5)), .updater)
    XCTAssertEqual(CredentialSignaler.backend(for: osv(26, 2, 0)), .dataManager)
    XCTAssertEqual(CredentialSignaler.backend(for: osv(27, 0, 0)), .dataManager)
  }

  func testSignalDecodeIdValid() throws {
    XCTAssertEqual(try CredentialSignaler.decodeId("AQID", field: "credentialId"), Data([1, 2, 3]))
  }

  func testSignalDecodeIdEmptyIsInvalidFormat() {
    XCTAssertThrowsError(try CredentialSignaler.decodeId("", field: "userId")) { error in
      guard let e = error as? SignalArgumentError else { return XCTFail("wrong error \(error)") }
      XCTAssertEqual(e.exception.errorType, .invalidFormat)
      XCTAssertEqual(e.exception.details, "userId")
    }
  }

  func testSignalDecodeIdBadBase64IsInvalidFormat() {
    XCTAssertThrowsError(try CredentialSignaler.decodeId("not base64!", field: "credentialId")) { error in
      guard let e = error as? SignalArgumentError else { return XCTFail("wrong error \(error)") }
      XCTAssertEqual(e.exception.errorType, .invalidFormat)
      XCTAssertEqual(e.exception.details, "credentialId")
    }
  }

  func testSignalDecodeIdListNamesBadIndex() throws {
    XCTAssertEqual(try CredentialSignaler.decodeIds(["AQID", "BAUG"], field: "allAcceptedCredentialIds"),
                   [Data([1, 2, 3]), Data([4, 5, 6])])
    XCTAssertThrowsError(try CredentialSignaler.decodeIds(["AQID", "@@"], field: "allAcceptedCredentialIds")) { error in
      guard let e = error as? SignalArgumentError else { return XCTFail("wrong error \(error)") }
      XCTAssertEqual(e.exception.errorType, .invalidFormat)
      XCTAssertEqual(e.exception.details, "allAcceptedCredentialIds[1]")
    }
  }

  // MARK: Password sign-in / save (P4.4)

  func testSignInRequestKinds() {
    XCTAssertEqual(signInRequestKinds(passkey: nil, password: true), [.password])
    XCTAssertEqual(signInRequestKinds(passkey: SignInPasskeyInputs(hints: [], allowTransports: []), password: false), [.assertion(.platform)])
    XCTAssertEqual(signInRequestKinds(passkey: SignInPasskeyInputs(hints: [], allowTransports: []), password: true), [.password, .assertion(.platform)])
    XCTAssertEqual(
      signInRequestKinds(passkey: SignInPasskeyInputs(hints: ["security-key"], allowTransports: []), password: false),
      [.assertion(.securityKey)])
    XCTAssertEqual(
      signInRequestKinds(passkey: SignInPasskeyInputs(hints: ["security-key", "client-device"], allowTransports: []), password: true),
      [.password, .assertion(.platform), .assertion(.securityKey)])
    XCTAssertEqual(
      signInRequestKinds(passkey: SignInPasskeyInputs(hints: [], allowTransports: ["usb"]), password: false),
      [.assertion(.platform), .assertion(.securityKey)])
    XCTAssertNil(signInRequestKinds(passkey: nil, password: false))
  }

  func testSignInRequestKindsMatchAuthenticateKinds() {
    let inputs = SignInPasskeyInputs(hints: ["hybrid"], allowTransports: ["nfc"])
    let expected = assertionKinds(hints: inputs.hints, allowTransports: inputs.allowTransports).map { SignInRequestKind.assertion($0) }
    XCTAssertEqual(signInRequestKinds(passkey: inputs, password: false), expected)
  }

  func testPasswordCredentialMapping() {
    let cred = ASPasswordCredential(user: "u", password: "p")
    XCTAssertEqual(passwordCredentialData(cred), PasswordCredentialData(username: "u", password: "p"))
    XCTAssertEqual(passwordCredentialData(user: "u", password: "p"), PasswordCredentialData(username: "u", password: "p"))
  }

  func testSavePasswordSupport() {
    func os(_ major: Int, _ minor: Int) -> OperatingSystemVersion {
      OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
    }
    XCTAssertTrue(savePasswordSupported(os: os(26, 2), isMacOS: false))
    XCTAssertTrue(savePasswordSupported(os: os(27, 0), isMacOS: false))
    XCTAssertFalse(savePasswordSupported(os: os(26, 1), isMacOS: false))
    XCTAssertFalse(savePasswordSupported(os: os(18, 0), isMacOS: false))
    XCTAssertFalse(savePasswordSupported(os: os(26, 2), isMacOS: true))
    XCTAssertFalse(savePasswordSupported(os: os(15, 0), isMacOS: true))
  }

}
