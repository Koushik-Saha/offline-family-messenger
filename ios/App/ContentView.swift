import SwiftUI

/// Accessibility-first home: giant check-in buttons, honest delivery
/// states, nearby family, drill mode. VoiceOver + Dynamic Type friendly.
struct ContentView: View {
    @EnvironmentObject var ble: BLEManager
    @State private var refresh = 0

    var body: some View {
        TabView {
            HomeView(refresh: $refresh)
                .tabItem { Label("Check in", systemImage: "checkmark.circle") }
            CircleView(refresh: $refresh)
                .tabItem { Label("Family", systemImage: "person.3") }
            MessagesView(refresh: $refresh)
                .tabItem { Label("Messages", systemImage: "message") }
            DrillView(refresh: $refresh)
                .tabItem { Label("Drill", systemImage: "airplane") }
        }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            refresh += 1
        }
    }
}

// MARK: - Home / check-in

struct HomeView: View {
    @EnvironmentObject var ble: BLEManager
    @Binding var refresh: Int
    @State private var statusLine = ""
    @State private var customText = ""
    @State private var confirmImOK = false
    @State private var undoIDs: [UUID] = []
    @State private var undoDeadline: Date?
    @StateObject private var recorder = VoiceRecorder()

    private var store: AppGroupStore { .shared }
    private var nearbyFamily: [NearbyPeer] {
        ble.nearbyPeers
    }
    private var strangerCount: Int {
        ble.unknownAppPhonesNearby
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    honestBanner
                    if store.contacts.isEmpty {
                        Text("No family circle yet. Go to the Family tab and pair by QR code in person.")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                    }
                    checkInButton(.imOK, color: .green, icon: "checkmark.circle.fill")
                    checkInButton(.needHelp, color: .red, icon: "exclamationmark.triangle.fill")
                    HStack {
                        checkInButton(.needMedicine, color: .orange, icon: "cross.case.fill")
                        checkInButton(.meetAtPlanPoint, color: .blue, icon: "mappin.circle.fill")
                    }
                    voiceSection
                    customSection
                    nearbySection
                    if !statusLine.isEmpty {
                        Text(statusLine).font(.footnote).foregroundStyle(.secondary)
                    }
                    if !undoIDs.isEmpty {
                        Button("Undo I'm OK (not handed off yet)") {
                            let removed = OutboxService.undoQueued(ids: undoIDs)
                            statusLine = removed > 0 ? "I'm OK withdrawn." : "Already handed to a family phone — cannot undo."
                            undoIDs = []
                            refresh += 1
                        }
                        .buttonStyle(.bordered)
                    }
                    Text(ble.lastEvent).font(.footnote).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Family Circle")
            .confirmationDialog("Send I'm OK to your family circle?",
                                isPresented: $confirmImOK, titleVisibility: .visible) {
                Button("Yes, I'm OK — send") { send(kind: .imOK) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("A false all-clear can stop people searching for you. Only send if it's really you and you're really OK.")
            }
            .id(refresh)
        }
    }

    private var honestBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Works without internet, nearby only. Test build — codename, not production security.")
                .font(.headline)
            Text("Messages queue encrypted and deliver when a family phone is in Bluetooth range — usually minutes, not seconds. This is not an emergency service. For far away, use iPhone satellite or call emergency services.")
                .font(.subheadline)
        }
        .padding()
        .background(Color.yellow.opacity(0.2))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func checkInButton(_ kind: MessageKind, color: Color, icon: String) -> some View {
        Button {
            // Asymmetric protection (FC-05): I'm OK needs confirmation;
            // Need help is always one tap.
            if kind == .imOK { confirmImOK = true } else { send(kind: kind) }
        } label: {
            Label(kind.rawValue, systemImage: icon)
                .font(.title2.bold())
                .frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(.borderedProminent)
        .tint(color)
        .accessibilityHint("Queues an encrypted \(kind.rawValue) check-in for your family circle")
    }

    private var voiceSection: some View {
        VStack(spacing: 8) {
            Button {
                if recorder.isRecording {
                    if let data = recorder.stop() {
                        send(kind: .voiceNote, voiceData: data)
                    }
                } else {
                    recorder.start()
                }
            } label: {
                Label(recorder.isRecording
                      ? "Stop & queue voice note (\(recorder.seconds)s)"
                      : "Record voice note (max 30s)",
                      systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered)
            .tint(recorder.isRecording ? .red : .accentColor)
        }
    }

    private var customSection: some View {
        HStack {
            TextField("Custom message", text: $customText)
                .textFieldStyle(.roundedBorder)
            Button("Queue") {
                let text = customText.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { return }
                send(kind: .text, text: text)
                customText = ""
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nearby family phones").font(.headline)
            if nearbyFamily.isEmpty {
                Text("None in Bluetooth range right now. Queued messages will deliver automatically when one appears.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(nearbyFamily) { peer in
                    HStack {
                        Image(systemName: "iphone.radiowaves.left.and.right")
                        VStack(alignment: .leading) {
                            Text(peer.contactName).font(.headline)
                            Text("\(peer.proximity.rawValue) · last seen \(peer.lastSeenAt.formatted(date: .omitted, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(peer.rssi) dBm").font(.caption.monospaced())
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if strangerCount > 0 {
                Text("\(strangerCount) other app phone(s) nearby — not in your circle, ignored. We never count generic Bluetooth devices.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Tip: 50 m is the edge. Indoors through walls Bluetooth often dies at 10–30 m — move closer if it says Far.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func send(kind: MessageKind, text: String? = nil, voiceData: Data? = nil) {
        do {
            let result = try OutboxService.sendToCircle(kind: kind, text: text, voiceData: voiceData)
            if result.cooldownSeconds > 0 {
                statusLine = "\(kind.rawValue) already sent recently — wait \(Int(result.cooldownSeconds / 60) + 1) min."
            } else {
                statusLine = result.queued == 0
                    ? "No family circle yet — pair first."
                    : "Queued encrypted for \(result.queued) family member(s). Not delivered yet."
            }
            undoIDs = kind == .imOK ? result.envelopeIDs : []
            ble.drainOutboxToKnownPeers()
            refresh += 1
        } catch {
            statusLine = "Could not queue: \(error.localizedDescription)"
        }
    }
}

// MARK: - Circle / pairing / plan

struct CircleView: View {
    @Binding var refresh: Int
    @State private var myName = IdentityStore.shared.displayName
    @State private var showScanner = false
    @State private var scanMessage = ""
    @State private var plan = AppGroupStore.shared.familyPlan
    @State private var showMyQR = false
    @State private var qrShownAt: Date?
    @State private var pendingPairing: PairingPayload?

    private var store: AppGroupStore { .shared }

    var body: some View {
        NavigationStack {
            List {
                Section("You") {
                    TextField("Your name", text: $myName)
                        .onSubmit { IdentityStore.shared.displayName = myName }
                    if showMyQR, let payload = try? IdentityStore.shared.pairingPayload(),
                       let qr = try? payload.qrString() {
                        QRCodeImageView(string: qr)
                            .frame(height: 220)
                        Text("This code expires in 10 minutes and hides in 60 seconds. Only show it in person.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Hide my QR code") { showMyQR = false }
                    } else {
                        Button("Show my pairing QR code") {
                            showMyQR = true
                            qrShownAt = Date()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
                                showMyQR = false
                            }
                        }
                    }
                    Text("Safety number: \(IdentityStore.shared.safetyNumber)")
                        .font(.caption.monospaced())
                    Text("Ask family to scan this in person, then scan theirs. Compare safety numbers out loud.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Scan family QR code") { showScanner = true }
                    if !scanMessage.isEmpty { Text(scanMessage).font(.footnote) }
                }
                Section("Family circle (\(store.contacts.count)/\(AppGroupStore.maxCircleSize))") {
                    if store.contacts.isEmpty {
                        Text("Empty. Pair in person by QR — no account, no phone number, no server.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.contacts) { contact in
                        VStack(alignment: .leading) {
                            Text(contact.name).font(.headline)
                            Text(contact.lastSeenAt.map {
                                "Last seen \($0.formatted(date: .abbreviated, time: .shortened))"
                            } ?? "Never seen nearby yet")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { offsets in
                        // Removal = revocation on this phone: their future
                        // messages/hello are rejected. It cannot recall
                        // history they already received.
                        for i in offsets {
                            store.removeContact(fingerprint: store.contacts[i].fingerprint)
                        }
                        scanMessage = "Removed and blocked on this phone. Re-pair in person to undo."
                        refresh += 1
                    }
                }
                Section("Family plan card (works offline)") {
                    TextField("Meeting point", text: $plan.meetingPoint)
                    TextField("Backup meeting point", text: $plan.backupMeetingPoint)
                    TextField("Out-of-town contact", text: $plan.outOfTownContact)
                    TextField("Check-in times", text: $plan.checkInTimes)
                    Button("Save plan") {
                        store.familyPlan = plan
                        scanMessage = "Plan saved on this phone."
                    }
                }
                Section {
                    Text("Please don't swipe this app away. Force-quit stops background Bluetooth until you tap the Lock Screen control, use Siri, or open the app again.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Family")
            .id(refresh)
            .sheet(isPresented: $showScanner) {
                QRScannerView { value in
                    showScanner = false
                    handleScan(value)
                }
            }
            .sheet(item: Binding(
                get: { pendingPairing.map { PairingSheet(payload: $0) } },
                set: { if $0 == nil { pendingPairing = nil } })) { sheet in
                VStack(spacing: 16) {
                    Text("Add \(sheet.payload.name) to your family circle?")
                        .font(.title2.bold())
                    Text("Safety number: \(IdentityStore.safetyNumber(fingerprint: sheet.payload.fingerprint))")
                        .font(.caption.monospaced())
                    Text("Compare this out loud with their phone. Only add people physically with you.")
                        .multilineTextAlignment(.center)
                    Button("Add to circle") {
                        confirmPairing(sheet.payload)
                        pendingPairing = nil
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Cancel", role: .cancel) { pendingPairing = nil }
                }
                .padding()
            }
        }
    }

    private func handleScan(_ value: String) {
        guard let payload = PairingPayload.fromQRString(value) else {
            scanMessage = "That QR code is not a Family Circle pairing code."
            return
        }
        guard payload.version == 2 else {
            scanMessage = "Old pairing code version — ask them to show a fresh code."
            return
        }
        guard !payload.isExpired else {
            scanMessage = "That pairing code expired. Ask them to show a fresh code."
            return
        }
        guard payload.fingerprint == IdentityStore.fingerprint(
            of: payload.publicKey, signing: payload.signingPublicKey) else {
            scanMessage = "Pairing code failed verification. Try again in person."
            return
        }
        pendingPairing = payload // explicit confirmation, no instant trust
    }

    private func confirmPairing(_ payload: PairingPayload) {
        let contact = Contact(name: payload.name, publicKey: payload.publicKey,
                              signingPublicKey: payload.signingPublicKey,
                              fingerprint: payload.fingerprint)
        switch store.addContact(contact) {
        case .added:
            scanMessage = "Added \(payload.name). Now let them scan your QR code too."
        case .alreadyMember:
            scanMessage = "\(payload.name) is already in your circle. Name unchanged."
        case .circleFull:
            scanMessage = "Circle is full (max \(AppGroupStore.maxCircleSize))."
        case .blocked:
            scanMessage = "That person is blocked on this phone."
        }
        refresh += 1
    }
}

struct PairingSheet: Identifiable {
    var id: String { payload.fingerprint }
    var payload: PairingPayload
}

// MARK: - Messages

struct MessagesView: View {
    @Binding var refresh: Int
    @StateObject private var player = VoicePlayer()

    private var records: [MessageRecord] { AppGroupStore.shared.records.reversed() }

    var body: some View {
        NavigationStack {
            List {
                if records.isEmpty {
                    Text("No messages yet. Send an I'm OK from the Check in tab.")
                        .foregroundStyle(.secondary)
                }
                ForEach(records) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(record.isOutgoing ? "To \(record.contactName)" : "From \(record.contactName)")
                                .font(.headline)
                            Spacer()
                            stateBadge(record.state, outgoing: record.isOutgoing)
                        }
                        if let text = record.text {
                            Text(text).font(.body)
                        }
                        if record.hasVoiceNote {
                            Button {
                                if let url = AppGroupStore.shared.decryptedVoiceNoteTempURL(messageID: record.id) {
                                    player.play(url: url, id: record.id)
                                }
                            } label: {
                                Label(player.playingID == record.id ? "Playing…" : "Play voice note",
                                      systemImage: "play.circle.fill")
                            }
                        }
                        Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                    .onAppear {
                        // Seen receipt for incoming messages.
                        if !record.isOutgoing, record.state == .delivered,
                           let contact = AppGroupStore.shared.contact(
                            fingerprint: record.contactFingerprint) {
                            AppGroupStore.shared.updateRecordState(id: record.id, state: .seen)
                            OutboxService.queueAck(kind: .seen, ackFor: record.id, to: contact)
                        }
                    }
                }
            }
            .navigationTitle("Messages")
            .id(refresh)
        }
    }

    private func stateBadge(_ state: DeliveryState, outgoing: Bool) -> some View {
        let label: String
        switch state {
        case .queued: label = "Queued"
        case .handedOff: label = "Handed to family phone"
        case .delivered: label = outgoing ? "Delivered" : "Received"
        case .seen: label = "Seen"
        case .failed: label = "Failed"
        }
        return Text(label)
            .font(.caption.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.secondary.opacity(0.15))
            .clipShape(Capsule())
    }
}

// MARK: - Drill mode

struct DrillView: View {
    @EnvironmentObject var ble: BLEManager
    @Binding var refresh: Int
    @State private var drillStartedAt: Date?
    @State private var drillLog: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Section("Airplane-mode drill") {
                    Text("Practice before a real blackout. Both phones: airplane mode ON, Bluetooth ON.")
                    step(1, "Pair by QR in person (Family tab, both directions).")
                    step(2, "Send I'm OK from the Check in tab. Watch Queued → Handed to family phone → Delivered.")
                    step(3, "Lock both phones, pocket them, walk 25 m indoors. Send Need help from the Lock Screen control or Siri. Time it.")
                    step(4, "Try 50 m indoors and 50 m outdoors line-of-sight. Note where it fails — that's your real range.")
                    step(5, "Force-quit the app, then tap the Lock Screen control. Does it queue and send, or only queue?")
                    step(6, "Record a voice note and confirm it arrives and plays.")
                }
                Section("Drill timer") {
                    if let start = drillStartedAt {
                        Text("Started \(start.formatted(date: .omitted, time: .standard))")
                        Button("Stop drill") {
                            let elapsed = Int(Date().timeIntervalSince(start))
                            drillLog.append("Drill: \(elapsed)s elapsed. Last event: \(ble.lastEvent)")
                            drillStartedAt = nil
                        }
                    } else {
                        Button("Start drill + send test I'm OK") {
                            drillStartedAt = Date()
                            _ = try? OutboxService.sendToCircle(kind: .imOK, origin: .drill)
                            ble.drainOutboxToKnownPeers()
                            refresh += 1
                        }
                    }
                    ForEach(drillLog, id: \.self) { Text($0).font(.footnote) }
                }
                Section("Kill criteria") {
                    Text("If pocketed, locked delivery median is over 15 minutes in your tests, reposition around agreed check-in windows — do not promise instant chat.")
                        .font(.footnote)
                    Text("Never swipe the app away. Bluetooth off, dead phone, or force-quit with no Control/Siri tap = nothing can send.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Drill")
            .id(refresh)
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top) {
            Text("\(n).").bold()
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}
