import Foundation
import Combine
import CoreBluetooth
import UserNotifications

/// Bluetooth LE transport: central + peripheral, background modes, state
/// restoration, store-and-forward relay for authenticated circle only.
///
/// Dec 18 hardening (FC-02/04/07/11):
/// - Advertisement = service UUID only. No name, no fingerprint, no
///   stable ID anywhere a stranger can read.
/// - Mutual challenge-response hello BEFORE any envelope moves: each
///   side proves possession of its identity private key via HMAC proofs
///   over a fresh nonce using pairwise DH secrets, padded to 12 proofs
///   so circle size isn't leaked. Failure => disconnect + backoff.
///   Unknown advertisers are probed at most once/minute each, max 2
///   concurrent probes — no auto-connect-to-everything harvesting.
/// - Envelopes handed over ONE at a time, next only after transport ack
///   (or timeout). Acks advance state; they never delete the last copy.
/// - Frame/reassembly/queue caps + per-peer rate limits.
/// - Generic notifications: no sender, no message text on lock screen.
/// - Sender signature + circle membership verified before decrypt,
///   relay, or ack handling; seen-marking only after verification.
///
/// iOS realities: background scanning throttled (minutes), background
/// advertising UUID in overflow area, force-quit kills relaunch (TN3115).
final class BLEManager: NSObject, ObservableObject {
    static let shared = BLEManager()

    static let serviceUUID = CBUUID(string: "7A3F1C2E-9B4D-4E8A-A1C5-6D2F0E9B8A71")
    static let helloUUID = CBUUID(string: "7A3F1C2F-9B4D-4E8A-A1C5-6D2F0E9B8A71")
    static let inboxUUID = CBUUID(string: "7A3F1C30-9B4D-4E8A-A1C5-6D2F0E9B8A71")
    static let ackUUID = CBUUID(string: "7A3F1C31-9B4D-4E8A-A1C5-6D2F0E9B8A71")

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var nearbyPeers: [NearbyPeer] = []
    @Published var unknownAppPhonesNearby: Int = 0
    @Published var lastEvent: String = "Bluetooth not started yet"

    private var central: CBCentralManager!
    private var peripheral: CBPeripheralManager!
    private var helloCharacteristic: CBMutableCharacteristic!
    private var inboxCharacteristic: CBMutableCharacteristic!
    private var ackCharacteristic: CBMutableCharacteristic!

    private var connected: [UUID: CBPeripheral] = [:]
    /// peripheralID -> authenticated contact fingerprint (hello passed)
    private var peerFingerprints: [UUID: String] = [:]
    /// centralID -> authenticated contact fingerprint
    private var authenticatedCentrals: [UUID: String] = [:]
    private var pendingCentralNonce: [UUID: Data] = [:]   // nonce we issued
    private var myChallengeNonce: [UUID: Data] = [:]      // nonce we sent as central
    private var lastProbeAt: [UUID: Date] = [:]
    private var probing: Set<UUID> = []
    private var unknownSeenAt: [UUID: Date] = [:]

    // One-envelope-at-a-time sending per peer.
    private var sendQueues: [UUID: [Envelope]] = [:]
    private var currentEnvelope: [UUID: Envelope] = [:]
    private var frameQueues: [UUID: [Data]] = [:]
    private var isWriting: Set<UUID> = []
    private var ackTimeouts: [UUID: Timer] = [:]

    // Reassembly with caps.
    private var incoming: [UUID: [Int: Data]] = [:]
    private var incomingTotals: [UUID: Int] = [:]
    private var incomingBytes: [UUID: Int] = [:]
    private var writeCounts: [UUID: (windowStart: Date, count: Int)] = [:]
    private var helloCounts: [UUID: (windowStart: Date, count: Int)] = [:]

    private let store = AppGroupStore.shared
    private static let maxFrameBytes = 512
    private static let maxChunks = 8192
    private static let maxAssembledBytes = 1_300_000
    private static let maxConcurrentTransfers = 4
    private static let maxWritesPerMinute = 3000
    private static let maxHellosPerMinute = 6

    private override init() { super.init() }

    func start() {
        guard central == nil else { drainOutboxToKnownPeers(); return }
        central = CBCentralManager(delegate: self, queue: nil, options: [
            CBCentralManagerOptionRestoreIdentifierKey: "familycircle.central",
            CBCentralManagerOptionShowPowerAlertKey: true
        ])
        peripheral = CBPeripheralManager(delegate: self, queue: nil, options: [
            CBPeripheralManagerOptionRestoreIdentifierKey: "familycircle.peripheral"
        ])
        store.pruneOutbox()
    }

    // MARK: Hello proofs

    private struct HelloMsg: Codable {
        var step: Int          // 1 challenge, 2 response+challenge, 3 response
        var nonce: Data        // fresh nonce issued by sender of this msg
        var proofs: [Data]     // proofs over peer's previous nonce, padded to 12
    }

    private func proofs(over nonce: Data) -> [Data] {
        var out: [Data] = store.contacts.compactMap {
            IdentityStore.shared.helloProof(with: $0, nonce: nonce)
        }
        while out.count < AppGroupStore.maxCircleSize {
            out.append(Data((0..<16).map { _ in UInt8.random(in: 0...255) }))
        }
        return Array(out.shuffled().prefix(AppGroupStore.maxCircleSize))
    }

    /// Identify which contact produced a proof over our nonce.
    private func identify(proofs: [Data], nonce: Data) -> Contact? {
        for contact in store.contacts where !store.isBlocked(contact.fingerprint) {
            guard let expected = IdentityStore.shared.helloProof(
                with: contact, nonce: nonce) else { continue }
            if proofs.contains(expected) { return contact }
        }
        return nil
    }

    private func randomNonce() -> Data {
        Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    }

    // MARK: Frame chunking

    private struct Frame: Codable {
        var transferID: UUID
        var index: Int
        var total: Int
        var chunk: Data
    }

    private func frames(for envelope: Envelope, mtu: Int) -> [Data] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(envelope) else { return [] }
        let chunkSize = max(80, min(160, mtu - 80))
        let chunks = stride(from: 0, to: data.count, by: chunkSize).map {
            data.subdata(in: $0 ..< min($0 + chunkSize, data.count))
        }
        let transferID = UUID()
        return chunks.enumerated().compactMap { index, chunk in
            try? JSONEncoder().encode(
                Frame(transferID: transferID, index: index,
                      total: chunks.count, chunk: chunk))
        }
    }

    // MARK: Sending (authenticated peers only, one envelope at a time)

    func drainOutboxToKnownPeers() {
        for (peripheralID, peer) in connected {
            guard let fingerprint = peerFingerprints[peripheralID] else { continue }
            sendQueued(to: peer, peerFingerprint: fingerprint)
        }
    }

    private func priority(_ envelope: Envelope) -> Int {
        // Check-ins/text jump voice. Relay envelopes: kind unknown (sealed)
        // => middle priority. Size is a weak proxy, used only for order.
        if let record = store.records.first(where: { $0.id == envelope.id }) {
            return record.kind == .voiceNote ? 2 : 0
        }
        return 1
    }

    private func sendQueued(to peer: CBPeripheral, peerFingerprint: String) {
        let candidates = (store.outbox + store.relayQueue)
            .filter { !$0.isExpired && $0.hopCount <= $0.maxHops }
            .filter { !store.wasHandedOff(envelopeID: $0.id, to: peerFingerprint) }
            .filter { $0.senderFingerprint != peerFingerprint }
        // Direct first, then relay-carry, each priority-ordered.
        let direct = candidates.filter { $0.recipientFingerprint == peerFingerprint }
        let carry = candidates.filter { $0.recipientFingerprint != peerFingerprint }
        let ordered = (direct + carry).sorted {
            (priority($0), $0.createdAt) < (priority($1), $1.createdAt)
        }
        var queue = sendQueues[peer.identifier] ?? []
        for envelope in ordered where !queue.contains(where: { $0.id == envelope.id })
            && currentEnvelope[peer.identifier]?.id != envelope.id {
            queue.append(envelope)
        }
        sendQueues[peer.identifier] = queue
        pumpEnvelope(for: peer)
    }

    private func pumpEnvelope(for peer: CBPeripheral) {
        guard currentEnvelope[peer.identifier] == nil,
              var queue = sendQueues[peer.identifier], !queue.isEmpty else { return }
        let envelope = queue.removeFirst()
        sendQueues[peer.identifier] = queue
        currentEnvelope[peer.identifier] = envelope
        let mtu = peer.maximumWriteValueLength(for: .withResponse)
        frameQueues[peer.identifier] = frames(for: envelope, mtu: mtu)
        lastEvent = "Handing a queued message to an authenticated family phone…"
        ackTimeouts[peer.identifier]?.invalidate()
        ackTimeouts[peer.identifier] = Timer.scheduledTimer(
            withTimeInterval: 60, repeats: false) { [weak self] _ in
            // No transport ack: keep copy, try next envelope later.
            self?.currentEnvelope[peer.identifier] = nil
            self?.frameQueues[peer.identifier] = []
        }
        pumpFrames(for: peer)
    }

    private func pumpFrames(for peer: CBPeripheral) {
        guard !isWriting.contains(peer.identifier),
              var queue = frameQueues[peer.identifier], !queue.isEmpty,
              let inbox = peer.services?
                .first(where: { $0.uuid == Self.serviceUUID })?
                .characteristics?.first(where: { $0.uuid == Self.inboxUUID })
        else { return }
        isWriting.insert(peer.identifier)
        let frame = queue.removeFirst()
        frameQueues[peer.identifier] = queue
        peer.writeValue(frame, for: inbox, type: .withResponse)
    }

    private func transportAckReceived(envelopeID: UUID, from peer: CBPeripheral) {
        guard let fingerprint = peerFingerprints[peer.identifier] else { return }
        store.markHandedOff(envelopeID: envelopeID, to: fingerprint)
        store.updateRecordState(id: envelopeID, state: .handedOff)
        // Copy is KEPT until TTL (ack never deletes last copy).
        if currentEnvelope[peer.identifier]?.id == envelopeID {
            currentEnvelope[peer.identifier] = nil
            ackTimeouts[peer.identifier]?.invalidate()
        }
        lastEvent = "Stored by a family phone. Waiting for delivery confirmation…"
        objectWillChange.send()
        pumpEnvelope(for: peer)
    }

    // MARK: Receiving

    private func rateOK(_ table: inout [UUID: (windowStart: Date, count: Int)],
                        id: UUID, limit: Int) -> Bool {
        let now = Date()
        var entry = table[id] ?? (now, 0)
        if now.timeIntervalSince(entry.windowStart) > 60 { entry = (now, 0) }
        entry.count += 1
        table[id] = entry
        return entry.count <= limit
    }

    private func handleFrameData(_ data: Data, from central: CBCentral) {
        // Only authenticated circle centrals may write envelopes.
        guard authenticatedCentrals[central.identifier] != nil else { return }
        guard data.count <= Self.maxFrameBytes,
              rateOK(&writeCounts, id: central.identifier,
                     limit: Self.maxWritesPerMinute),
              let frame = try? JSONDecoder().decode(Frame.self, from: data),
              frame.total >= 1, frame.total <= Self.maxChunks,
              frame.index >= 0, frame.index < frame.total,
              frame.chunk.count <= 256
        else { return }
        if incoming[frame.transferID] == nil,
           incoming.count >= Self.maxConcurrentTransfers { return }
        var parts = incoming[frame.transferID] ?? [:]
        if parts[frame.index] == nil {
            incomingBytes[frame.transferID, default: 0] += frame.chunk.count
        }
        guard (incomingBytes[frame.transferID] ?? 0) <= Self.maxAssembledBytes
        else {
            incoming[frame.transferID] = nil
            incomingTotals[frame.transferID] = nil
            incomingBytes[frame.transferID] = nil
            return
        }
        parts[frame.index] = frame.chunk
        incoming[frame.transferID] = parts
        incomingTotals[frame.transferID] = frame.total
        guard parts.count == frame.total else { return }
        incoming[frame.transferID] = nil
        incomingTotals[frame.transferID] = nil
        incomingBytes[frame.transferID] = nil
        let assembled = (0..<frame.total).compactMap { parts[$0] }.reduce(Data(), +)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let envelope = try? decoder.decode(Envelope.self, from: assembled)
        else { return }
        if handleEnvelope(envelope) {
            if let ackData = try? JSONEncoder().encode(
                ["envelopeID": envelope.id.uuidString]) {
                peripheral.updateValue(ackData, for: ackCharacteristic,
                                       onSubscribedCentrals: [central])
            }
        }
    }

    /// Returns true if envelope was accepted (stored/decrypted/relayed)
    /// and a transport ack should be sent.
    @discardableResult
    private func handleEnvelope(_ envelope: Envelope) -> Bool {
        guard !store.hasSeen(id: envelope.id) else { return true } // dup: ack, drop
        let myFingerprint = IdentityStore.shared.fingerprint
        // Sender must be a non-blocked circle member with valid signature.
        guard let sender = try? CryptoBox.verifySender(
            envelope: envelope, contacts: store.contacts,
            myFingerprint: myFingerprint) else { return false }

        if envelope.recipientFingerprint == myFingerprint {
            return receiveForMe(envelope, sender: sender)
        }
        // Relay only between circle members, hop-capped.
        guard store.contact(fingerprint: envelope.recipientFingerprint) != nil,
              envelope.hopCount < envelope.maxHops else { return false }
        store.markSeen(id: envelope.id) // only after signature verification
        var forwarded = envelope
        forwarded.hopCount += 1
        store.enqueueRelay(forwarded)
        store.touchContact(fingerprint: sender.fingerprint)
        lastEvent = "Carrying a sealed family message to pass on."
        drainOutboxToKnownPeers()
        return true
    }

    private func receiveForMe(_ envelope: Envelope, sender: Contact) -> Bool {
        guard let payload = try? CryptoBox.open(envelope: envelope) else {
            lastEvent = "Received a message that could not be decrypted."
            return false // not marked seen: a good copy can still arrive
        }
        store.markSeen(id: envelope.id) // only after verify + decrypt
        store.touchContact(fingerprint: sender.fingerprint)

        switch payload.kind {
        case .ack:
            if let ackFor = payload.ackFor {
                store.updateRecordState(id: ackFor, state: .delivered)
                // Keep outbox copy until TTL — ack never deletes last copy.
                lastEvent = "Delivered to \(sender.name)."
            }
        case .seen:
            if let ackFor = payload.ackFor {
                store.updateRecordState(id: ackFor, state: .seen)
            }
        default:
            if let voice = payload.voiceData {
                store.saveVoiceNote(data: voice, messageID: payload.messageID)
            }
            let originNote = payload.origin == .app ? "" : " (\(payload.origin.rawValue))"
            store.upsertRecord(MessageRecord(
                id: payload.messageID,
                contactFingerprint: sender.fingerprint,
                contactName: sender.name,
                kind: payload.kind,
                text: (payload.text ?? (payload.kind == .voiceNote ? nil : payload.kind.rawValue))
                    .map { $0 + originNote },
                hasVoiceNote: payload.voiceData != nil,
                isOutgoing: false, state: .delivered, origin: payload.origin))
            notifyGeneric()
            lastEvent = "Message received from \(sender.name)."
            OutboxService.queueAck(kind: .ack, ackFor: payload.messageID, to: sender)
            drainOutboxToKnownPeers()
        }
        objectWillChange.send()
        return true
    }

    /// Generic notification (FC-11): no sender, no content on lock screen.
    private func notifyGeneric() {
        let content = UNMutableNotificationContent()
        content.title = "Family Circle"
        content.body = "New family message. Open the app to read it."
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString,
                                  content: content, trigger: nil))
    }

    private func upsertNearby(contact: Contact, rssi: Int) {
        store.touchContact(fingerprint: contact.fingerprint)
        if let i = nearbyPeers.firstIndex(where: { $0.fingerprint == contact.fingerprint }) {
            nearbyPeers[i].rssi = rssi
            nearbyPeers[i].lastSeenAt = Date()
            nearbyPeers[i].contactName = contact.name
        } else {
            nearbyPeers.append(NearbyPeer(fingerprint: contact.fingerprint,
                                          contactName: contact.name,
                                          rssi: rssi, lastSeenAt: Date()))
        }
        nearbyPeers.sort { $0.rssi > $1.rssi }
    }

    private func refreshUnknownCount() {
        let cutoff = Date().addingTimeInterval(-15 * 60)
        unknownSeenAt = unknownSeenAt.filter { $0.value > cutoff }
        unknownAppPhonesNearby = unknownSeenAt.count
    }
}

// MARK: - Central

extension BLEManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        if central.state == .poweredOn {
            central.scanForPeripherals(
                withServices: [Self.serviceUUID],
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            lastEvent = "Scanning for family phones…"
            for peer in connected.values
            where peerFingerprints[peer.identifier] != nil {
                central.connect(peer)
            }
        } else {
            lastEvent = "Bluetooth is off or unavailable. Messages stay queued."
        }
    }

    func centralManager(_ central: CBCentralManager,
                        willRestoreState dict: [String: Any]) {
        if let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey]
            as? [CBPeripheral] {
            for peer in peripherals {
                peer.delegate = self
                connected[peer.identifier] = peer
            }
        }
        lastEvent = "Restored Bluetooth session in background."
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        // Throttled probing of unknown advertisers (FC-04): at most once
        // a minute per peripheral, max 2 concurrent, hello or disconnect.
        let known = peerFingerprints[peripheral.identifier] != nil
        if !known {
            if let last = lastProbeAt[peripheral.identifier],
               Date().timeIntervalSince(last) < 60 { return }
            guard probing.count < 2 else { return }
            lastProbeAt[peripheral.identifier] = Date()
            probing.insert(peripheral.identifier)
        }
        peripheral.delegate = self
        connected[peripheral.identifier] = peripheral
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isWriting.remove(peripheral.identifier)
        probing.remove(peripheral.identifier)
        currentEnvelope[peripheral.identifier] = nil
        // Only authenticated peers get an immediate pending reconnect.
        if peerFingerprints[peripheral.identifier] != nil {
            central.connect(peripheral)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(
            where: { $0.uuid == Self.serviceUUID }) else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverCharacteristics(
            [Self.helloUUID, Self.inboxUUID, Self.ackUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] {
            if characteristic.uuid == Self.helloUUID
                || characteristic.uuid == Self.ackUUID {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
        // Hello step 1: fresh challenge nonce, no identity revealed.
        if let hello = service.characteristics?.first(
            where: { $0.uuid == Self.helloUUID }) {
            let nonce = randomNonce()
            myChallengeNonce[peripheral.identifier] = nonce
            let msg = HelloMsg(step: 1, nonce: nonce, proofs: [])
            if let data = try? JSONEncoder().encode(msg) {
                peripheral.writeValue(data, for: hello, type: .withResponse)
            }
        }
        peripheral.readRSSI()
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        if let fingerprint = peerFingerprints[peripheral.identifier],
           let contact = store.contact(fingerprint: fingerprint) {
            upsertNearby(contact: contact, rssi: RSSI.intValue)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        if characteristic.uuid == Self.helloUUID {
            guard let msg = try? JSONDecoder().decode(HelloMsg.self, from: data),
                  msg.step == 2,
                  let myNonce = myChallengeNonce[peripheral.identifier],
                  let contact = identify(proofs: msg.proofs, nonce: myNonce)
            else {
                // Stranger or impersonator: disconnect, backoff, count only.
                unknownSeenAt[peripheral.identifier] = Date()
                refreshUnknownCount()
                probing.remove(peripheral.identifier)
                central.cancelPeripheralConnection(peripheral)
                return
            }
            peerFingerprints[peripheral.identifier] = contact.fingerprint
            probing.remove(peripheral.identifier)
            upsertNearby(contact: contact, rssi: -70)
            peripheral.readRSSI()
            // Hello step 3: prove ourselves over their nonce.
            if let hello = peripheral.services?
                .first(where: { $0.uuid == Self.serviceUUID })?
                .characteristics?.first(where: { $0.uuid == Self.helloUUID }) {
                let reply = HelloMsg(step: 3, nonce: randomNonce(),
                                     proofs: proofs(over: msg.nonce))
                if let replyData = try? JSONEncoder().encode(reply) {
                    peripheral.writeValue(replyData, for: hello, type: .withResponse)
                }
            }
            sendQueued(to: peripheral, peerFingerprint: contact.fingerprint)
        } else if characteristic.uuid == Self.ackUUID {
            if let ack = try? JSONDecoder().decode([String: String].self, from: data),
               let idString = ack["envelopeID"], let id = UUID(uuidString: idString) {
                transportAckReceived(envelopeID: id, from: peripheral)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        isWriting.remove(peripheral.identifier)
        if error == nil, characteristic.uuid == Self.inboxUUID {
            pumpFrames(for: peripheral)
        }
    }
}

// MARK: - Peripheral

extension BLEManager: CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn else { return }
        helloCharacteristic = CBMutableCharacteristic(
            type: Self.helloUUID, properties: [.write, .notify],
            value: nil, permissions: [.writeable])
        inboxCharacteristic = CBMutableCharacteristic(
            type: Self.inboxUUID, properties: [.write],
            value: nil, permissions: [.writeable])
        ackCharacteristic = CBMutableCharacteristic(
            type: Self.ackUUID, properties: [.notify],
            value: nil, permissions: [.readable])
        let service = CBMutableService(type: Self.serviceUUID, primary: true)
        service.characteristics = [helloCharacteristic, inboxCharacteristic,
                                   ackCharacteristic]
        peripheral.add(service)
        peripheral.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [Self.serviceUUID]
            // No local name, no fingerprint, no stable ID. Ever.
        ])
    }

    func peripheralManager(_ peripheral: CBPeripheralManager,
                           willRestoreState dict: [String: Any]) {
        lastEvent = "Restored advertising in background."
    }

    func peripheralManager(_ peripheral: CBPeripheralManager,
                           didReceiveRead request: CBATTRequest) {
        // Nothing is readable. Identity is proven by hello, not read.
        peripheral.respond(to: request, withResult: .requestNotSupported)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager,
                           didReceiveWrite requests: [CBATTRequest]) {
        var result: CBATTError.Code = .success
        for request in requests {
            guard let data = request.value, data.count <= 4096 else {
                result = .invalidAttributeValueLength
                continue
            }
            switch request.characteristic.uuid {
            case Self.helloUUID:
                handleHello(data, from: request.central)
            case Self.inboxUUID:
                handleFrameData(data, from: request.central)
            default:
                result = .requestNotSupported
            }
        }
        if let first = requests.first {
            peripheral.respond(to: first, withResult: result)
        }
    }

    private func handleHello(_ data: Data, from central: CBCentral) {
        guard rateOK(&helloCounts, id: central.identifier,
                     limit: Self.maxHellosPerMinute),
              let msg = try? JSONDecoder().decode(HelloMsg.self, from: data)
        else { return }
        if msg.step == 1 {
            // Respond with proofs over their nonce + our fresh challenge.
            let myNonce = randomNonce()
            pendingCentralNonce[central.identifier] = myNonce
            let reply = HelloMsg(step: 2, nonce: myNonce,
                                 proofs: proofs(over: msg.nonce))
            if let replyData = try? JSONEncoder().encode(reply) {
                peripheral.updateValue(replyData, for: helloCharacteristic,
                                       onSubscribedCentrals: [central])
            }
        } else if msg.step == 3 {
            guard let myNonce = pendingCentralNonce[central.identifier],
                  let contact = identify(proofs: msg.proofs, nonce: myNonce)
            else {
                authenticatedCentrals[central.identifier] = nil
                return
            }
            authenticatedCentrals[central.identifier] = contact.fingerprint
            pendingCentralNonce[central.identifier] = nil
            upsertNearby(contact: contact, rssi: -70)
            lastEvent = "Family phone authenticated nearby."
            drainOutboxToKnownPeers()
        }
    }
}
