import XCTest
import CryptoKit
@testable import FamilyCircle

final class CryptoBoxTests: XCTestCase {
    private func selfContact() throws -> Contact {
        let identity = IdentityStore.shared
        return Contact(
            name: "Me",
            publicKey: try identity.publicKey().rawRepresentation,
            signingPublicKey: try identity.signingPublicKey().rawRepresentation,
            fingerprint: identity.fingerprint)
    }

    func testSealOpenRoundTripAndTamperTag() throws {
        let me = try selfContact()
        let payload = MessagePayload(kind: .imOK, senderName: "Me")
        let envelope = try CryptoBox.seal(payload: payload, to: me)
        XCTAssertEqual(envelope.version, 2)
        XCTAssertFalse(envelope.signature.isEmpty)
        XCTAssertFalse(String(decoding: envelope.sealedBox, as: UTF8.self)
            .contains("I'm OK"))
        XCTAssertGreaterThanOrEqual(envelope.sealedBox.count, 256)
        let opened = try CryptoBox.open(envelope: envelope)
        XCTAssertEqual(opened.kind, .imOK)
        XCTAssertEqual(opened.messageID, payload.messageID)
        // Tamper: flip a ciphertext/tag byte — ChaChaPoly must reject.
        // (Previous version opened with the wrong identity and never
        // actually tested the tag — audit FC-27.)
        var tampered = envelope
        tampered.sealedBox[tampered.sealedBox.count - 1] ^= 0xFF
        XCTAssertThrowsError(try CryptoBox.open(envelope: tampered))
    }

    func testForgedSenderRejected() throws {
        let me = try selfContact()
        let payload = MessagePayload(kind: .imOK, senderName: "Attacker")
        var envelope = try CryptoBox.seal(payload: payload, to: me)
        // Attacker re-signs with their own key, claiming my fingerprint.
        let attacker = Curve25519.Signing.PrivateKey()
        envelope.signature = try attacker.signature(for: envelope.signedBytes())
        // Contact on file has the real signing key => must reject.
        XCTAssertThrowsError(try CryptoBox.verifySender(
            envelope: envelope, contacts: [me],
            myFingerprint: "someone-else"))
        // Unknown sender (not in circle) => must reject.
        XCTAssertThrowsError(try CryptoBox.verifySender(
            envelope: envelope, contacts: [],
            myFingerprint: "someone-else"))
    }

    func testPairingPayloadRoundTripAndExpiry() throws {
        let agreement = Curve25519.KeyAgreement.PrivateKey()
        let signing = Curve25519.Signing.PrivateKey()
        let fp = IdentityStore.fingerprint(
            of: agreement.publicKey.rawRepresentation,
            signing: signing.publicKey.rawRepresentation)
        let payload = PairingPayload(
            name: "Jayanti",
            publicKey: agreement.publicKey.rawRepresentation,
            signingPublicKey: signing.publicKey.rawRepresentation,
            fingerprint: fp)
        let decoded = PairingPayload.fromQRString(try payload.qrString())
        XCTAssertEqual(decoded?.name, "Jayanti")
        XCTAssertEqual(decoded?.fingerprint, fp)
        XCTAssertEqual(decoded?.version, 2)
        XCTAssertFalse(decoded?.isExpired ?? true)
        let expired = PairingPayload(
            name: "Old",
            publicKey: agreement.publicKey.rawRepresentation,
            signingPublicKey: signing.publicKey.rawRepresentation,
            fingerprint: fp,
            issuedAt: Date().addingTimeInterval(-3600), ttl: 600)
        XCTAssertTrue(expired.isExpired)
    }

    func testProximityBuckets() {
        XCTAssertEqual(Proximity.from(rssi: -40), .veryClose)
        XCTAssertEqual(Proximity.from(rssi: -65), .nearby)
        XCTAssertEqual(Proximity.from(rssi: -90), .far)
    }
}
