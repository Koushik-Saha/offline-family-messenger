import Foundation
import CryptoKit
import Security

/// On-device identity: X25519 agreement key + Ed25519 signing key,
/// generated on the phone, never exported, Keychain
/// AfterFirstUnlockThisDeviceOnly so locked emergency sends can encrypt
/// and sign (WhenUnlocked keys silently break locked sends).
/// Shared keychain access group (entitlements) so app + widget/control
/// extension use the SAME identity — verify on device (audit FC-12);
/// if the group is unavailable we fall back to the default group and
/// the device-test checklist flags identity mismatch between targets.
///
/// INTERIM, NOT PRODUCTION: no ratchet/forward secrecy. Production is
/// libsignal behind CryptoBox, gated on licence decision (Prompt 00).
public final class IdentityStore {
    public static let shared = IdentityStore()
    private init() {}

    private let agreementTag = "dev.koushiksaha.familycircle.identity.x25519.v2"
    private let signingTag = "dev.koushiksaha.familycircle.identity.ed25519.v2"
    private let storeKeyTag = "dev.koushiksaha.familycircle.storekey.v2"
    private let nameKey = "displayName"

    public var displayName: String {
        get { AppGroupStore.shared.defaults.string(forKey: nameKey) ?? "Me" }
        set { AppGroupStore.shared.defaults.set(newValue, forKey: nameKey) }
    }

    // MARK: Keys

    public func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        if let data = try keychainLoad(tag: agreementTag) {
            return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)
        }
        let key = Curve25519.KeyAgreement.PrivateKey()
        try keychainSave(tag: agreementTag, data: key.rawRepresentation)
        return key
    }

    public func signingPrivateKey() throws -> Curve25519.Signing.PrivateKey {
        if let data = try keychainLoad(tag: signingTag) {
            return try Curve25519.Signing.PrivateKey(rawRepresentation: data)
        }
        let key = Curve25519.Signing.PrivateKey()
        try keychainSave(tag: signingTag, data: key.rawRepresentation)
        return key
    }

    public func publicKey() throws -> Curve25519.KeyAgreement.PublicKey {
        try privateKey().publicKey
    }

    public func signingPublicKey() throws -> Curve25519.Signing.PublicKey {
        try signingPrivateKey().publicKey
    }

    /// Symmetric key wrapping the encrypted-at-rest store (FC-06).
    public func storeKey() throws -> SymmetricKey {
        if let data = try keychainLoad(tag: storeKeyTag), data.count == 32 {
            return SymmetricKey(data: data)
        }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        try keychainSave(tag: storeKeyTag, data: raw)
        return key
    }

    public var fingerprint: String {
        guard let pub = try? publicKey(),
              let sign = try? signingPublicKey() else { return "unknown" }
        return Self.fingerprint(of: pub.rawRepresentation,
                                signing: sign.rawRepresentation)
    }

    public static func fingerprint(of publicKeyData: Data, signing: Data) -> String {
        let digest = SHA256.hash(data: publicKeyData + signing)
        return digest.map { String(format: "%02x", $0) }.joined().prefix(32).description
    }

    public var safetyNumber: String {
        Self.safetyNumber(fingerprint: fingerprint)
    }

    public static func safetyNumber(fingerprint: String) -> String {
        let fp = fingerprint.uppercased()
        return stride(from: 0, to: fp.count, by: 4).map { i in
            let start = fp.index(fp.startIndex, offsetBy: i)
            let end = fp.index(start, offsetBy: min(4, fp.count - i))
            return String(fp[start..<end])
        }.joined(separator: " ")
    }

    public func pairingPayload() throws -> PairingPayload {
        PairingPayload(name: displayName,
                       publicKey: try publicKey().rawRepresentation,
                       signingPublicKey: try signingPublicKey().rawRepresentation,
                       fingerprint: fingerprint)
    }

    // MARK: Pairwise secret + rotating IDs (FC-02/04)
    //
    // Pairwise secret = HKDF(X25519(myPrivate, theirPublic)). Only a
    // holder of one side's private key can compute it, so an HMAC proof
    // over a fresh nonce proves key possession without revealing any
    // stable identifier to strangers.

    public func pairwiseSecret(with contact: Contact) -> Data? {
        guard let myKey = try? privateKey(),
              let theirPub = try? Curve25519.KeyAgreement.PublicKey(
                rawRepresentation: contact.publicKey),
              let shared = try? myKey.sharedSecretFromKeyAgreement(with: theirPub)
        else { return nil }
        let key = shared.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data("FamilyCirclePairwiseV2".utf8),
            sharedInfo: Data("hello+rotating".utf8), outputByteCount: 32)
        return key.withUnsafeBytes { Data($0) }
    }

    /// Rotating anonymous ID for a pair, 15-minute epoch. Family can
    /// recognise it; strangers see unlinkable noise. Never a fingerprint.
    public func rotatingID(with contact: Contact, at date: Date = Date()) -> String? {
        guard let secret = pairwiseSecret(with: contact) else { return nil }
        let epoch = Int64(date.timeIntervalSince1970) / 900
        var epochBE = epoch.bigEndian
        var msg = Data("FC2-rot".utf8)
        msg.append(Data(bytes: &epochBE, count: 8))
        let mac = HMAC<SHA256>.authenticationCode(
            for: msg, using: SymmetricKey(data: secret))
        return Data(mac).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// Hello proof: HMAC(pairwiseSecret, "FC2-hello" || nonce), 16 bytes.
    public func helloProof(with contact: Contact, nonce: Data) -> Data? {
        guard let secret = pairwiseSecret(with: contact) else { return nil }
        var msg = Data("FC2-hello".utf8)
        msg.append(nonce)
        let mac = HMAC<SHA256>.authenticationCode(
            for: msg, using: SymmetricKey(data: secret))
        return Data(mac).prefix(16)
    }

    // MARK: Keychain

    private func keychainSave(tag: String, data: Data) throws {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        if let group = Self.keychainAccessGroup {
            query[kSecAttrAccessGroup as String] = group
        }
        SecItemDelete(query as CFDictionary)
        var status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess, Self.keychainAccessGroup != nil {
            // Access group not provisioned (free signing): retry default.
            query.removeValue(forKey: kSecAttrAccessGroup as String)
            SecItemDelete(query as CFDictionary)
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw NSError(domain: "Keychain", code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "Keychain save failed (\(status))"])
        }
    }

    private func keychainLoad(tag: String) throws -> Data? {
        func load(group: String?) -> (OSStatus, Data?) {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: tag,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            if let group { query[kSecAttrAccessGroup as String] = group }
            var item: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &item)
            return (status, item as? Data)
        }
        if let group = Self.keychainAccessGroup {
            let (status, data) = load(group: group)
            if status == errSecSuccess, let data { return data }
        }
        let (status, data) = load(group: nil)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw NSError(domain: "Keychain", code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "Keychain load failed (\(status))"])
        }
        return data
    }

    /// "$(AppIdentifierPrefix)dev.koushiksaha.familycircle.shared" from
    /// entitlements; resolved at runtime from the bundle where possible.
    static var keychainAccessGroup: String? {
        // The access group string in entitlements uses the team prefix
        // placeholder; iOS expands it. We cannot read the expanded value
        // reliably pre-device-test, so try the suffix form via bundle id
        // team lookup is not available — return nil and rely on the
        // default group being shared when both targets have the same
        // keychain-access-groups entitlement with the same group.
        // DEVICE TEST (FC-12): pair, lock, send from Control, confirm
        // recipient sees same sender; if identity differs, set this to
        // the expanded group from Xcode Signing & Capabilities.
        return nil
    }
}
