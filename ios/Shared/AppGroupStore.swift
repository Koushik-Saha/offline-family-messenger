import Foundation
import CryptoKit

/// Shared on-device store in the App Group container (widget/control
/// queue while locked; app drains over Bluetooth).
///
/// Dec 18 hardening (FC-06/07/13): every JSON file is ChaChaPoly-encrypted
/// with a Keychain-held store key, excluded from backup, file protection
/// until-first-unlock (locked sends must work). Plaintext files from the
/// earlier spike are migrated on first read, then overwritten encrypted.
/// Caps everywhere; removed members are blocklisted so deletion actually
/// stops acceptance (revocation limits documented in README).
public final class AppGroupStore {
    public static let shared = AppGroupStore()
    public static let appGroupID = "group.dev.koushiksaha.familycircle"
    public static let maxCircleSize = 12
    public static let maxOutbox = 200
    public static let maxRelay = 200
    public static let maxRecords = 1000
    public static let maxSeen = 4000

    private let lock = NSLock()

    public var defaults: UserDefaults {
        UserDefaults(suiteName: Self.appGroupID) ?? .standard
    }

    private var containerURL: URL {
        if let url = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupID) {
            return url
        }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func fileURL(_ name: String) -> URL {
        containerURL.appendingPathComponent(name)
    }

    private func excludeFromBackup(_ url: URL) {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    // MARK: Encrypted file IO

    private func load<T: Decodable>(_ type: T.Type, from name: String, fallback: T) -> T {
        lock.lock(); defer { lock.unlock() }
        let url = fileURL(name)
        guard let raw = try? Data(contentsOf: url) else { return fallback }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        // Encrypted form: ChaChaPoly combined box.
        if let key = try? IdentityStore.shared.storeKey(),
           let box = try? ChaChaPoly.SealedBox(combined: raw),
           let plain = try? ChaChaPoly.open(box, using: key),
           let value = try? decoder.decode(T.self, from: plain) {
            return value
        }
        // Legacy plaintext spike file: decode, then migrate to encrypted.
        if let value = try? decoder.decode(T.self, from: raw) {
            saveLocked(value, to: name)
            return value
        }
        return fallback
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        lock.lock(); defer { lock.unlock() }
        saveLocked(value, to: name)
    }

    private func saveLocked<T: Encodable>(_ value: T, to name: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let plain = try? encoder.encode(value),
              let key = try? IdentityStore.shared.storeKey(),
              let sealed = try? ChaChaPoly.seal(plain, using: key) else { return }
        let url = fileURL(name)
        try? sealed.combined.write(
            to: url,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        excludeFromBackup(url)
        excludeFromBackup(containerURL)
    }

    // MARK: Contacts / circle / blocklist (revocation)

    public var contacts: [Contact] {
        get { load([Contact].self, from: "contacts.enc", fallback: []) }
        set { save(Array(newValue.prefix(Self.maxCircleSize)), to: "contacts.enc") }
    }

    public var blockedFingerprints: [String] {
        get { load([String].self, from: "blocked.enc", fallback: []) }
        set { save(Array(newValue.suffix(100)), to: "blocked.enc") }
    }

    public func isBlocked(_ fingerprint: String) -> Bool {
        blockedFingerprints.contains(fingerprint)
    }

    /// Add only after explicit user confirmation in UI. No silent rename:
    /// existing contact returns .alreadyMember and name is untouched.
    public enum AddResult { case added, alreadyMember, circleFull, blocked }
    @discardableResult
    public func addContact(_ contact: Contact) -> AddResult {
        if isBlocked(contact.fingerprint) {
            // Explicit re-pair in person clears the block.
            blockedFingerprints = blockedFingerprints.filter { $0 != contact.fingerprint }
        }
        var all = contacts
        if all.contains(where: { $0.fingerprint == contact.fingerprint }) {
            return .alreadyMember
        }
        guard all.count < Self.maxCircleSize else { return .circleFull }
        all.append(contact)
        contacts = all
        return .added
    }

    /// Removal = revocation on this phone: future envelopes/hello from
    /// them are rejected. It cannot recall history they already received
    /// or force their phone to forget keys — stated in UI/README.
    public func removeContact(fingerprint: String) {
        contacts = contacts.filter { $0.fingerprint != fingerprint }
        var blocked = blockedFingerprints
        if !blocked.contains(fingerprint) { blocked.append(fingerprint) }
        blockedFingerprints = blocked
        relayQueue = relayQueue.filter {
            $0.senderFingerprint != fingerprint && $0.recipientFingerprint != fingerprint
        }
    }

    public func contact(fingerprint: String) -> Contact? {
        guard !isBlocked(fingerprint) else { return nil }
        return contacts.first { $0.fingerprint == fingerprint }
    }

    public func touchContact(fingerprint: String, at date: Date = Date()) {
        var all = contacts
        if let i = all.firstIndex(where: { $0.fingerprint == fingerprint }) {
            all[i].lastSeenAt = date
            contacts = all
        }
    }

    // MARK: Outbox (ack never deletes last copy — FC-01/02)

    public var outbox: [Envelope] {
        get { load([Envelope].self, from: "outbox.enc", fallback: []) }
        set { save(Array(newValue.suffix(Self.maxOutbox)), to: "outbox.enc") }
    }

    @discardableResult
    public func enqueue(_ envelope: Envelope) -> Bool {
        var all = outbox.filter { !$0.isExpired }
        guard !all.contains(where: { $0.id == envelope.id }),
              all.count < Self.maxOutbox else { return false }
        all.append(envelope)
        outbox = all
        return true
    }

    /// Explicit user undo only (in-app I'm OK undo window). Acks must
    /// never call this — delivered copies stay until TTL expiry so a
    /// forged/lost ack cannot destroy the only copy.
    public func removeFromOutbox(id: UUID) {
        outbox = outbox.filter { $0.id != id }
    }

    public func pruneOutbox() {
        outbox = outbox.filter { !$0.isExpired && $0.hopCount <= $0.maxHops }
        relayQueue = relayQueue.filter { !$0.isExpired && $0.hopCount <= $0.maxHops }
    }

    // MARK: Handed-off tracking (avoid resending same envelope to same peer)

    public var handedOff: [String: [String]] {
        get { load([String: [String]].self, from: "handedoff.enc", fallback: [:]) }
        set { save(newValue, to: "handedoff.enc") }
    }

    public func markHandedOff(envelopeID: UUID, to fingerprint: String) {
        var map = handedOff
        var list = map[envelopeID.uuidString] ?? []
        if !list.contains(fingerprint) { list.append(fingerprint) }
        map[envelopeID.uuidString] = list
        // Bound growth: drop entries for envelopes no longer queued.
        let live = Set((outbox + relayQueue).map { $0.id.uuidString })
        handedOff = map.filter { live.contains($0.key) }
    }

    public func wasHandedOff(envelopeID: UUID, to fingerprint: String) -> Bool {
        handedOff[envelopeID.uuidString]?.contains(fingerprint) ?? false
    }

    // MARK: Relay queue

    public var relayQueue: [Envelope] {
        get { load([Envelope].self, from: "relay.enc", fallback: []) }
        set { save(Array(newValue.suffix(Self.maxRelay)), to: "relay.enc") }
    }

    @discardableResult
    public func enqueueRelay(_ envelope: Envelope) -> Bool {
        var all = relayQueue.filter { !$0.isExpired }
        guard !all.contains(where: { $0.id == envelope.id }),
              all.count < Self.maxRelay else { return false }
        all.append(envelope)
        relayQueue = all
        return true
    }

    public func removeFromRelay(id: UUID) {
        relayQueue = relayQueue.filter { $0.id != id }
    }

    // MARK: Seen IDs — check first, mark only after verify+decrypt

    public var seenEnvelopeIDs: [String] {
        get { load([String].self, from: "seen.enc", fallback: []) }
        set { save(Array(newValue.suffix(Self.maxSeen)), to: "seen.enc") }
    }

    public func hasSeen(id: UUID) -> Bool {
        seenEnvelopeIDs.contains(id.uuidString)
    }

    @discardableResult
    public func markSeen(id: UUID) -> Bool {
        var all = seenEnvelopeIDs
        if all.contains(id.uuidString) { return false }
        all.append(id.uuidString)
        seenEnvelopeIDs = all
        return true
    }

    // MARK: Check-in rate limiting (FC-05)

    public var lastCheckInAt: [String: Date] {
        get { load([String: Date].self, from: "checkin-times.enc", fallback: [:]) }
        set { save(newValue, to: "checkin-times.enc") }
    }

    /// I'm OK: max 1 per 5 min from any origin (false all-clear harm).
    /// Need help: max 1 per 60 s (false alarm is cheaper; still anti-spam).
    /// Other check-ins: 1 per 60 s. Returns seconds to wait, 0 = allowed.
    public func checkInCooldown(kind: MessageKind, now: Date = Date()) -> TimeInterval {
        guard kind.isCheckIn, let last = lastCheckInAt[kind.rawValue] else { return 0 }
        let interval: TimeInterval = kind == .imOK ? 300 : 60
        let elapsed = now.timeIntervalSince(last)
        return elapsed >= interval ? 0 : interval - elapsed
    }

    public func recordCheckIn(kind: MessageKind, at date: Date = Date()) {
        guard kind.isCheckIn else { return }
        var map = lastCheckInAt
        map[kind.rawValue] = date
        lastCheckInAt = map
    }

    // MARK: Records

    public var records: [MessageRecord] {
        get { load([MessageRecord].self, from: "records.enc", fallback: []) }
        set { save(Array(newValue.suffix(Self.maxRecords)), to: "records.enc") }
    }

    public func upsertRecord(_ record: MessageRecord) {
        var all = records
        if let i = all.firstIndex(where: { $0.id == record.id }) {
            all[i] = record
        } else {
            all.append(record)
        }
        records = all.sorted { $0.createdAt < $1.createdAt }
    }

    public func updateRecordState(id: UUID, state: DeliveryState) {
        var all = records
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        let order: [DeliveryState] = [.queued, .handedOff, .delivered, .seen, .failed]
        let current = order.firstIndex(of: all[i].state) ?? 0
        let next = order.firstIndex(of: state) ?? 0
        guard next >= current || state == .failed else { return }
        all[i].state = state
        all[i].updatedAt = Date()
        records = all
    }

    // MARK: Voice notes encrypted at rest (FC-06/15)

    public func saveVoiceNote(data: Data, messageID: UUID) {
        guard data.count <= CryptoBox.maxVoiceBytes,
              let key = try? IdentityStore.shared.storeKey(),
              let sealed = try? ChaChaPoly.seal(data, using: key) else { return }
        let url = fileURL("voice-\(messageID.uuidString).enc")
        try? sealed.combined.write(
            to: url,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        excludeFromBackup(url)
    }

    /// Decrypt to a temp file for playback; caller must delete after.
    public func decryptedVoiceNoteTempURL(messageID: UUID) -> URL? {
        let url = fileURL("voice-\(messageID.uuidString).enc")
        guard let raw = try? Data(contentsOf: url),
              let key = try? IdentityStore.shared.storeKey(),
              let box = try? ChaChaPoly.SealedBox(combined: raw),
              let plain = try? ChaChaPoly.open(box, using: key) else { return nil }
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("play-\(messageID.uuidString).m4a")
        try? plain.write(to: temp,
                         options: [.atomic, .completeFileProtection])
        return temp
    }

    public func hasVoiceNote(messageID: UUID) -> Bool {
        FileManager.default.fileExists(
            atPath: fileURL("voice-\(messageID.uuidString).enc").path)
    }

    // MARK: Family plan

    public var familyPlan: FamilyPlan {
        get { load(FamilyPlan.self, from: "plan.enc", fallback: FamilyPlan()) }
        set { save(newValue, to: "plan.enc") }
    }
}
