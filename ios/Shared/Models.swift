import Foundation

// MARK: - Core models (shared by app + widget/control extension)
//
// CODENAME build (Dec 18, 2026): "FamilyCircle" is an internal codename
// only — trademark risk, rename before any branding/store/domain use.
// Crypto is interim sealed-box + Ed25519 sender signatures, clearly NOT
// production. libsignal integration is behind CryptoBox's interface and
// gated on the licence decision (Prompt 00 / ADR-002); do not embed it
// or choose a licence without the owner's decision.

public enum MessageKind: String, Codable, CaseIterable {
    case imOK = "I'm OK"
    case needHelp = "Need help"
    case needMedicine = "Need medicine"
    case meetAtPlanPoint = "Meet at plan point"
    case text = "Text"
    case voiceNote = "Voice note"
    case ack = "Acknowledgement"
    case seen = "Seen"
    public var isCheckIn: Bool {
        switch self {
        case .imOK, .needHelp, .needMedicine, .meetAtPlanPoint: return true
        default: return false
        }
    }
}

/// Where a check-in was triggered. Shown to recipients so a lock-screen
/// send is never silently indistinguishable from an in-app send (FC-05).
public enum SendOrigin: String, Codable {
    case app = "in app"
    case lockScreenControl = "from Lock Screen"
    case siri = "via Siri"
    case widget = "from widget"
    case drill = "drill"
}

/// Honest delivery states. Never show "sent" for "queued".
public enum DeliveryState: String, Codable {
    case queued
    case handedOff   // stored by an authenticated circle phone — NOT delivered
    case delivered   // recipient acknowledged receipt (signed ack)
    case seen
    case failed
}

public struct Contact: Codable, Identifiable, Equatable {
    public var id: String { fingerprint }
    public var name: String
    public var publicKey: Data          // X25519 agreement public key
    public var signingPublicKey: Data   // Ed25519 signing public key (FC-01)
    /// SHA-256 hex of (publicKey || signingPublicKey), first 32 chars.
    /// Local identifier only — never advertised/sent to strangers.
    public var fingerprint: String
    public var addedAt: Date
    public var lastSeenAt: Date?

    public init(name: String, publicKey: Data, signingPublicKey: Data,
                fingerprint: String, addedAt: Date = Date(),
                lastSeenAt: Date? = nil) {
        self.name = name
        self.publicKey = publicKey
        self.signingPublicKey = signingPublicKey
        self.fingerprint = fingerprint
        self.addedAt = addedAt
        self.lastSeenAt = lastSeenAt
    }
}

/// What gets encrypted. Relays never see this.
public struct MessagePayload: Codable {
    public var messageID: UUID
    public var kind: MessageKind
    public var text: String?
    public var voiceData: Data?
    public var senderName: String
    public var sentAt: Date
    public var nonce: Data
    public var origin: SendOrigin
    public var ackFor: UUID?

    public init(messageID: UUID = UUID(), kind: MessageKind, text: String? = nil,
                voiceData: Data? = nil, senderName: String, sentAt: Date = Date(),
                nonce: Data = Data((0..<16).map { _ in UInt8.random(in: 0...255) }),
                origin: SendOrigin = .app, ackFor: UUID? = nil) {
        self.messageID = messageID
        self.kind = kind
        self.text = text
        self.voiceData = voiceData
        self.senderName = senderName
        self.sentAt = sentAt
        self.nonce = nonce
        self.origin = origin
        self.ackFor = ackFor
    }
}

/// Sealed, signed envelope (wire v2). Routing fingerprints are visible to
/// circle-member relays: a member relay CAN map sender/recipient —
/// sealed-sender recipient-hiding does not hold against member relays
/// (FC-20, spec §5.4 corrected). Strangers never receive envelopes:
/// authenticated hello first, no fingerprint in advertising (FC-02/04).
public struct Envelope: Codable, Identifiable {
    public static let wireVersion = 2
    public var version: Int = Envelope.wireVersion
    public var id: UUID
    public var senderFingerprint: String
    public var recipientFingerprint: String
    public var createdAt: Date
    public var expiresAt: Date
    public var hopCount: Int
    public var maxHops: Int
    public var ephemeralPublicKey: Data
    public var sealedBox: Data
    /// Ed25519 signature over signedBytes(), verified against the paired
    /// contact's signing key before decrypt/relay/ack. Forged => drop.
    public var signature: Data

    public init(id: UUID, senderFingerprint: String, recipientFingerprint: String,
                createdAt: Date = Date(), ttl: TimeInterval = 7 * 24 * 3600,
                hopCount: Int = 0, maxHops: Int = 5,
                ephemeralPublicKey: Data, sealedBox: Data, signature: Data) {
        self.id = id
        self.senderFingerprint = senderFingerprint
        self.recipientFingerprint = recipientFingerprint
        self.createdAt = createdAt
        self.expiresAt = createdAt.addingTimeInterval(ttl)
        self.hopCount = hopCount
        self.maxHops = maxHops
        self.ephemeralPublicKey = ephemeralPublicKey
        self.sealedBox = sealedBox
        self.signature = signature
    }

    public var isExpired: Bool { Date() > expiresAt }

    /// Signature coverage: everything except hopCount (relays increment
    /// it; separately capped at maxHops and checked on receipt).
    public func signedBytes() -> Data {
        var out = Data("FamilyCircleEnvelopeV2".utf8)
        out.append(Data([UInt8(version)]))
        out.append(Data(id.uuidString.utf8))
        out.append(Data(senderFingerprint.utf8))
        out.append(Data(recipientFingerprint.utf8))
        var created = Int64(createdAt.timeIntervalSince1970).bigEndian
        var expires = Int64(expiresAt.timeIntervalSince1970).bigEndian
        out.append(Data(bytes: &created, count: 8))
        out.append(Data(bytes: &expires, count: 8))
        out.append(ephemeralPublicKey)
        out.append(sealedBox)
        return out
    }
}

public struct MessageRecord: Codable, Identifiable {
    public var id: UUID
    public var contactFingerprint: String
    public var contactName: String
    public var kind: MessageKind
    public var text: String?
    public var hasVoiceNote: Bool
    public var isOutgoing: Bool
    public var state: DeliveryState
    public var origin: SendOrigin
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID, contactFingerprint: String, contactName: String,
                kind: MessageKind, text: String?, hasVoiceNote: Bool,
                isOutgoing: Bool, state: DeliveryState,
                origin: SendOrigin = .app,
                createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.contactFingerprint = contactFingerprint
        self.contactName = contactName
        self.kind = kind
        self.text = text
        self.hasVoiceNote = hasVoiceNote
        self.isOutgoing = isOutgoing
        self.state = state
        self.origin = origin
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// QR pairing payload v2, expires in 10 minutes (FC-08).
public struct PairingPayload: Codable {
    public var version: Int = 2
    public var name: String
    public var publicKey: Data
    public var signingPublicKey: Data
    public var fingerprint: String
    public var issuedAt: Date
    public var expiresAt: Date
    public var nonce: Data

    public init(name: String, publicKey: Data, signingPublicKey: Data,
                fingerprint: String, issuedAt: Date = Date(),
                ttl: TimeInterval = 10 * 60,
                nonce: Data = Data((0..<16).map { _ in UInt8.random(in: 0...255) })) {
        self.name = name
        self.publicKey = publicKey
        self.signingPublicKey = signingPublicKey
        self.fingerprint = fingerprint
        self.issuedAt = issuedAt
        self.expiresAt = issuedAt.addingTimeInterval(ttl)
        self.nonce = nonce
    }

    public var isExpired: Bool { Date() > expiresAt }

    public func qrString() throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(self)
        return "familycircle://pair?d=" + data.base64EncodedString()
    }

    public static func fromQRString(_ string: String) -> PairingPayload? {
        guard let range = string.range(of: "d=") else { return nil }
        let b64 = String(string[range.upperBound...])
        guard let data = Data(base64Encoded: b64) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(PairingPayload.self, from: data)
    }
}

public struct FamilyPlan: Codable {
    public var meetingPoint: String = ""
    public var backupMeetingPoint: String = ""
    public var outOfTownContact: String = ""
    public var checkInTimes: String = ""
    public init() {}
}

public enum Proximity: String {
    case veryClose = "Very close"
    case nearby = "Nearby"
    case far = "Far / weak signal"
    case unknown = "Unknown distance"

    public static func from(rssi: Int) -> Proximity {
        switch rssi {
        case -55...0: return .veryClose
        case -75 ..< -55: return .nearby
        case -110 ..< -75: return .far
        default: return .unknown
        }
    }
}

/// Only authenticated circle peers are listed (FC-02/04).
public struct NearbyPeer: Identifiable {
    public var id: String { fingerprint }
    public var fingerprint: String
    public var contactName: String
    public var rssi: Int
    public var lastSeenAt: Date
    public var proximity: Proximity { Proximity.from(rssi: rssi) }
}
