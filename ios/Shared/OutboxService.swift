import Foundation

/// Encrypt + queue. App, Control, widget and Siri all only write sealed,
/// signed envelopes into the shared outbox fast; the app owns Bluetooth.
/// Rate limits + origin tagging here so every entry point inherits them.
public enum OutboxService {

    public struct SendResult {
        public var queued: Int
        public var envelopeIDs: [UUID]
        public var cooldownSeconds: TimeInterval
    }

    /// Fan-out: one sealed+signed envelope per circle member (≤12).
    @discardableResult
    public static func sendToCircle(kind: MessageKind,
                                    text: String? = nil,
                                    voiceData: Data? = nil,
                                    origin: SendOrigin = .app) throws -> SendResult {
        let store = AppGroupStore.shared
        let cooldown = store.checkInCooldown(kind: kind)
        if cooldown > 0 {
            return SendResult(queued: 0, envelopeIDs: [], cooldownSeconds: cooldown)
        }
        let identity = IdentityStore.shared
        var ids: [UUID] = []
        var firstPayloadID: UUID?
        for contact in store.contacts {
            let payload = MessagePayload(kind: kind, text: text,
                                         voiceData: voiceData,
                                         senderName: identity.displayName,
                                         origin: origin)
            if firstPayloadID == nil { firstPayloadID = payload.messageID }
            let envelope = try CryptoBox.seal(payload: payload, to: contact,
                                              identity: identity)
            guard store.enqueue(envelope) else { continue }
            store.upsertRecord(MessageRecord(
                id: payload.messageID,
                contactFingerprint: contact.fingerprint,
                contactName: contact.name,
                kind: kind,
                text: text ?? (kind == .voiceNote ? nil : kind.rawValue),
                hasVoiceNote: voiceData != nil,
                isOutgoing: true, state: .queued, origin: origin))
            if let voiceData {
                store.saveVoiceNote(data: voiceData, messageID: payload.messageID)
            }
            ids.append(payload.messageID)
        }
        if !ids.isEmpty { store.recordCheckIn(kind: kind) }
        return SendResult(queued: ids.count, envelopeIDs: ids, cooldownSeconds: 0)
    }

    @discardableResult
    public static func send(kind: MessageKind, text: String? = nil,
                            voiceData: Data? = nil, to contact: Contact,
                            origin: SendOrigin = .app) throws -> UUID {
        let store = AppGroupStore.shared
        let identity = IdentityStore.shared
        let payload = MessagePayload(kind: kind, text: text,
                                     voiceData: voiceData,
                                     senderName: identity.displayName,
                                     origin: origin)
        let envelope = try CryptoBox.seal(payload: payload, to: contact,
                                          identity: identity)
        store.enqueue(envelope)
        store.upsertRecord(MessageRecord(
            id: payload.messageID,
            contactFingerprint: contact.fingerprint,
            contactName: contact.name,
            kind: kind,
            text: text ?? (kind == .voiceNote ? nil : kind.rawValue),
            hasVoiceNote: voiceData != nil,
            isOutgoing: true, state: .queued, origin: origin))
        if let voiceData {
            store.saveVoiceNote(data: voiceData, messageID: payload.messageID)
        }
        return payload.messageID
    }

    /// Signed ack/seen back to original sender. Acks advance state only;
    /// they never delete the sender's last copy (handled in BLEManager).
    public static func queueAck(kind: MessageKind, ackFor: UUID, to contact: Contact) {
        let identity = IdentityStore.shared
        let payload = MessagePayload(kind: kind, senderName: identity.displayName,
                                     origin: .app, ackFor: ackFor)
        if let envelope = try? CryptoBox.seal(payload: payload, to: contact,
                                              identity: identity) {
            AppGroupStore.shared.enqueue(envelope)
        }
    }

    /// In-app undo (I'm OK confirmation window): removes queued copies
    /// only if not yet handed off. Returns how many were withdrawn.
    @discardableResult
    public static func undoQueued(ids: [UUID]) -> Int {
        let store = AppGroupStore.shared
        var removed = 0
        for id in ids {
            let handed = store.handedOff[id.uuidString]?.isEmpty == false
            if !handed {
                store.removeFromOutbox(id: id)
                store.updateRecordState(id: id, state: .failed)
                removed += 1
            }
        }
        return removed
    }
}
