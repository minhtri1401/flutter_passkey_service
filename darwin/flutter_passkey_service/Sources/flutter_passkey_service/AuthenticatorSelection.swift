import AuthenticationServices
import Foundation

/// Which kind of AuthenticationServices request to issue.
enum AuthenticatorKind: Equatable {
    case platform
    case securityKey
}

/// Drops nil entries from a Pigeon `[String?]?` list.
func normalizedStrings(_ raw: [String?]?) -> [String] {
    (raw ?? []).compactMap { $0 }
}

/// Registration: which request kinds to build (decision D3).
/// - `hints == ["security-key"]` only: security key, whatever the attachment.
/// - `platform`: platform only. `cross-platform`: platform (covers hybrid/QR) + security key.
/// - no attachment: platform + security key when `security-key` is among several hints, else platform.
func registrationKinds(attachment: String?, hints: [String]) -> [AuthenticatorKind] {
    if !hints.isEmpty && Set(hints) == ["security-key"] { return [.securityKey] }
    switch attachment {
    case "platform":
        return [.platform]
    case "cross-platform":
        return [.platform, .securityKey]
    default:
        return hints.contains("security-key") ? [.platform, .securityKey] : [.platform]
    }
}

/// Assertion: platform only unless hints or USB/NFC/BLE transports ask for more.
func assertionKinds(hints: [String], allowTransports: [String]) -> [AuthenticatorKind] {
    if !hints.isEmpty && Set(hints) == ["security-key"] { return [.securityKey] }
    let securityTransports: Set<String> = ["usb", "nfc", "ble"]
    let wantsSecurityKey = !hints.isEmpty || allowTransports.contains { securityTransports.contains($0) }
    return wantsSecurityKey ? [.platform, .securityKey] : [.platform]
}

typealias SecurityKeyTransport = ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport

/// Maps WebAuthn transport strings (usb/nfc/ble) to security-key transports.
/// Unknown values (internal, hybrid, ...) are dropped; with nothing left it falls back to every
/// transport the device supports.
@available(iOS 16.0, macOS 13.0, *)
func securityKeyTransports(from raw: [String]?) -> [SecurityKeyTransport] {
    let mapped: [SecurityKeyTransport] = (raw ?? []).compactMap {
        switch $0 {
        case "usb": return .usb
        case "nfc": return .nfc
        case "ble": return .bluetooth
        default: return nil
        }
    }
    return mapped.isEmpty ? SecurityKeyTransport.allSupported : mapped
}

/// Maps security-key transports back to WebAuthn strings.
@available(iOS 16.0, macOS 13.0, *)
func transportStrings(from transports: [SecurityKeyTransport]) -> [String] {
    transports.compactMap {
        switch $0 {
        case .usb: return "usb"
        case .nfc: return "nfc"
        case .bluetooth: return "ble"
        default: return nil
        }
    }
}

/// Maps a WebAuthn `residentKey` string to the security-key preference (nil for unknown values).
@available(iOS 16.0, macOS 13.0, *)
func residentKeyPreference(from raw: String?) -> ASAuthorizationPublicKeyCredentialResidentKeyPreference? {
    switch raw {
    case "required": return .required
    case "preferred": return .preferred
    case "discouraged": return .discouraged
    default: return nil
    }
}

@available(iOS 16.0, macOS 13.0, *)
func securityKeyDescriptors(ids: [(id: String, transports: [String]?)]) -> [ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor] {
    ids.compactMap { item in
        Data.fromBase64Url(item.id).map {
            ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor(credentialID: $0, transports: securityKeyTransports(from: item.transports))
        }
    }
}
