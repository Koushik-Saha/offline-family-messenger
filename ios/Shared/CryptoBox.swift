import Foundation
import CryptoKit

/// Interim sealed + signed envelope encryption (text + voice notes).
///
/// Dec 18 hardening: per-envelope ephemeral X25519 -> HKDF -> ChaChaPoly
/// of padded payload, PLUS Ed25519 sender signature over header+ciphertext
/// verified against the paired contact's signing key before decrypt,
/// relay, or ack handling (FC-01/09). Unknown/non-circle senders and
/// replays are rejected by callers using verifySender + seen cache.
///
/// ⚠️ NOT PRODUCTION — do not market as "secure":
/// - No forward secrecy / post-compromise security (no double ratchet);
///   recipient identity-key leak opens recorded envelopes (FC-03).
/// - Member relays can map sender/recipient fingerprints (FC-20).
/// Production: libsignal behind this same seal/open/verify interface,
/// gated on the AGPL/licence decision (Prompt 00, ADR-002), then an
/// independent audit. Do not embed libsignal before that decision.
public enum CryptoBox {

    private static let info = Data("FamilyCircleEnvelopeV2".utf8)
    public static let maxSealedBoxBytes = 1_048_576
    public static let maxVoiceBytes = 512 * 1024
    public static let maxTextBytes = 16 * 1024

    public enum CryptoError: Error {
        case badPadding, unknownSender, badSignature, replayWindow, tooLarge
    }

    static func padded(_ data: Data) -> Data {
        let buckets = [256, 512, 1024, 2048, 4096, 8192, 16384, 65536, 262144, 1048576]
        let target = buckets.first { $0 >= data.count + 4 } ?? (data.count + 4)
        var out = Data()
        var length = UInt32(data.count).bigEndian
        out.append(Data(bytes: &length, count: 4))
        out.append(data)
        if out.count < target { out.append(Data(count: target - out.count)) }
        return out
    }

    static func unpadded(_ data: Data) -> Data? {
        guard data.count >= 4 else { return nil }
        let b = [UInt8](data.prefix(4))
        let length = (UInt32(b[0]) << 24) | (UInt32(b[1]) << 16) | (UInt32(b[2]) << 8) | UInt32(b[3])
        guard data.count >= 4 + Int(length) else { return nil }
        return data.subdata(in: 4 ..< 4 + Int(length))
    }

    public static func seal(payload: MessagePayload,
                            to recipient: Contact,
                            identity: IdentityStore = .shared) throws -> Envelope {
        if let voice = payload.voiceData, voice.count > maxVoiceBytes {
            throw CryptoError.tooLarge
        }
        if let text = payload.text, text.utf8.count > maxTextBytes {
            throw CryptoError.tooLarge
        }
        let recipientKey = try Curve25519.KeyAgreement.PublicKey(
            rawRepresentation: recipient.publicKey)
        let ephemeral = Curve25519.KeyAgreement.PrivateKey()
        let shared = try ephemeral.sharedSecretFromKeyAgreement(with: recipientKey)
        let key = shared.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: ephemeral.publicKey.rawRepresentation + recipient.publicKey,
            sharedInfo: info, outputByteCount: 32)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let plaintext = padded(try encoder.encode(payload))
        let sealed = try ChaChaPoly.seal(plaintext, using: key)
        var envelope = Envelope(
            id: payload.messageID,
            senderFingerprint: identity.fingerprint,
            recipientFingerprint: recipient.fingerprint,
            createdAt: payload.sentAt,
            ephemeralPublicKey: ephemeral.publicKey.rawRepresentation,
            sealedBox: sealed.combined,
            signature: Data())
        envelope.signature = try identity.signingPrivateKey()
            .signature(for: envelope.signedBytes())
        return envelope
    }

    /// Verify sender is a known circle contact and signature is valid.
    /// Call BEFORE decrypt/relay/ack. Returns the verified contact.
    @discardableResult
    public static func verifySender(envelope: Envelope,
                                    contacts: [Contact],
                                    myFingerprint: String) throws -> Contact {
        guard envelope.version == Envelope.wireVersion,
              envelope.sealedBox.count <= maxSealedBoxBytes,
              envelope.hopCount >= 0, envelope.hopCount <= envelope.maxHops,
              envelope.maxHops <= 5, !envelope.isExpired,
              // Clock skew tolerance: reject far-future, allow old queued
              // envelopes up to TTL (store-and-forward can take days).
              envelope.createdAt.timeIntervalSinceNow < 24 * 3600
        else { throw CryptoError.badSignature }
        // Self-sent loopback is not a valid inbound envelope.
        guard envelope.senderFingerprint != myFingerprint,
              let sender = contacts.first(where: {
                  $0.fingerprint == envelope.senderFingerprint })
        else { throw CryptoError.unknownSender }
        let signingKey = try Curve25519.Signing.PublicKey(
            rawRepresentation: sender.signingPublicKey)
        guard signingKey.isValidSignature(envelope.signature,
                                          for: envelope.signedBytes())
        else { throw CryptoError.badSignature }
        return sender
    }

    /// Open after verifySender. Also enforces payload/envelope binding
    /// and replay window on payload timestamp.
    public static func open(envelope: Envelope,
                            with identity: IdentityStore = .shared) throws -> MessagePayload {
        let myKey = try identity.privateKey()
        let ephemeralPub = try Curve25519.KeyAgreement.PublicKey(
            rawRepresentation: envelope.ephemeralPublicKey)
        let shared = try myKey.sharedSecretFromKeyAgreement(with: ephemeralPub)
        let key = shared.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: envelope.ephemeralPublicKey + myKey.publicKey.rawRepresentation,
            sharedInfo: info, outputByteCount: 32)
        let box = try ChaChaPoly.SealedBox(combined: envelope.sealedBox)
        let paddedPlain = try ChaChaPoly.open(box, using: key)
        guard let plain = unpadded(paddedPlain) else { throw CryptoError.badPadding }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let payload = try decoder.decode(MessagePayload.self, from: plain)
        guard payload.messageID == envelope.id else { throw CryptoError.badSignature }
        // Payload sentAt must roughly match signed envelope createdAt.
        guard abs(payload.sentAt.timeIntervalSince(envelope.createdAt)) < 24 * 3600
        else { throw CryptoError.replayWindow }
        if let voice = payload.voiceData, voice.count > maxVoiceBytes {
            throw CryptoError.tooLarge
        }
        return payload
    }
}
