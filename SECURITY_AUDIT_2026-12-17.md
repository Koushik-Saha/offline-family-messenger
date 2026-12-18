# FamilyCircle — Pre-Build Security Audit

**Date:** 2026-12-17 · **Auditor role:** senior security engineer (design + code review)
**Scope:** everything in this repo at audit time — `ios/App/*.swift`,
`ios/Shared/*.swift`, `ios/Widget/*.swift`, `ios/project.yml`, entitlements,
`shared/kmp-core` Kotlin, `shared/envelope.schema.json`, Android skeleton,
`PROTOCOL_AND_SECURITY.md`, `CONCEPT.md`, `ROADMAP.md`, `docs/*`, `SECURITY.md`.
**Method:** manual review only. Nothing was compiled or run (no Xcode/Android
toolchain in the audit environment), no BLE traffic was captured, no fuzzing
was performed. Findings are therefore *design/code* findings; a clean bill
here would not have meant the running app is safe, and several findings below
need on-device confirmation.
**No code was changed by this audit.**

Severity scale: **Critical** = breaks a core promise (forgery, impersonation,
false safety signal, silent message loss) with a realistic attacker.
**High** = serious confidentiality/availability/tracking failure.
**Medium** = real weakness, bounded impact or harder to exploit.
**Low** = hygiene, defence-in-depth, compliance.

Phase tags: **[F]** must-fix before family test (Phase 0 with real family
phones / real messages) · **[B]** before public beta (TestFlight/Play,
Phase 5) · **[L]** before launch / any "secure" claim (Phase 6).
"Family test" means: your own two phones, drill messages, no reliance.
The moment a relative *relies* on it, [B] items become [F].

---

## 1. Executive verdict

| Gate | Verdict |
|---|---|
| Two-phone spike test (you + second phone, drill only) | **GO**, with the [F] warnings below understood. This is what the spike is for. |
| Family test (relatives install it, real check-ins) | **NO-GO as-is.** Sender forgery (FC-01), BLE peer impersonation/blackhole (FC-02), and lock-screen false check-ins (FC-05) can each produce a false "I'm OK" / false "delivered" — the one failure this product must never have. Fix the [F] list first; it is short. |
| Public beta | **NO-GO.** Requires production crypto (libsignal), encrypted hello, encrypted at-rest store, relay admission/rate limits, revocation. That is ROADMAP Phases 2–3, correctly sequenced. |
| Marketing "secure / most encrypted" | **NO-GO, hard.** Current claims discipline in `SECURITY.md` / spec §2.4 is correct; keep it until libsignal + independent audit. Anyone marketing this spike as secure would be repeating Bridgefy's mistake with better intentions. |

**The one-sentence version:** the *design* (spec) is unusually honest and
mostly right; the *spike code* authenticates almost nothing — not the sender,
not the BLE peer, not the ack, not the header — so today it provides
confidentiality against a passive listener and very little else. That is
acceptable for a range/background spike and unacceptable for a family relying
on it in a disaster.

### Top 5 weak points, ranked

1. **No sender authentication anywhere (FC-01, Critical).** `CryptoBox.seal`
   encrypts *to* the recipient; nothing proves who sent it.
   `envelope.senderFingerprint` and `payload.senderName` are unauthenticated
   claims, and `BLEManager.receiveForMe` trusts them — it does not even check
   the sender is in your circle. Anyone who has ever seen a recipient's
   public key (a photographed pairing QR never expires, FC-08) or any circle
   member can forge "I'm OK", "Need help", or a fake delivered/seen ack that
   deletes the real message from the sender's outbox.
2. **BLE peer identity is a self-declared string (FC-02, Critical).** The
   identity characteristic is world-readable and contains the *stable*
   fingerprint; `didUpdateValueFor` believes whatever fingerprint a peer
   claims and immediately hands it the entire outbox + relay queue
   (`sendQueued`). A stranger in a shelter claims to be Jayanti, harvests
   every sealed envelope (ciphertext + full metadata, decryptable later if a
   key ever leaks — no forward secrecy, FC-03), acks them, and drops them.
   Sender sees "Handed to family phone." That is a blackhole with a reassuring UI.
3. **Permanent tracking identifier broadcast to anyone who connects
   (FC-04, High).** The 15-minute rotating ID is sent *next to* the stable
   fingerprint, so rotation buys nothing. Any scanner that connects learns a
   lifelong ID for that phone; the app also auto-connects to every discovered
   FamilyCircle phone (`didDiscover` → `connect`, reconnect on disconnect),
   making harvesting reliable and draining battery.
4. **Anyone holding the locked phone can send a check-in (FC-05, High).**
   Control/Siri send has no authentication, no undo window, no rate limit.
   In the exact disaster scenario — phone in someone else's hands, child
   playing, pocket/Action-button press, a voice across the room triggering
   Siri — family can receive a false "I'm OK" (stops searching) or false
   "Need help" (starts a dangerous search). This is a deliberate usability
   trade-off, but currently it is *unbounded and undisclosed in the flow*.
5. **Plaintext history at rest (FC-06, High).** Message text, contacts,
   family plan (meeting points!), and decrypted voice notes sit as JSON/.m4a
   in the App Group container, protected only until first unlock, with no
   backup exclusion. An unlocked/coerced phone — explicitly in the threat
   model — gives up everything, including where the family plans to meet.

Honourable mention: **availability attacks are trivial** (FC-07): unauthenticated
GATT writes with no size/count/rate caps anywhere in frame reassembly, relay
queue, seen-cache, or voice-note receipt. In a disaster, battery and storage
*are* safety.

---

## 2. Findings

### Critical

#### FC-01 — No sender authentication; forged messages and forged acks accepted
- **Area:** crypto / message authenticity · **Phase:** [F] mitigate, [B] fix properly (libsignal)
- **Evidence:** `ios/Shared/CryptoBox.swift:47-65` (`seal` uses only the
  recipient key + ephemeral; sender fingerprint is a caller-supplied string);
  `CryptoBox.open:67-85` verifies nothing about the sender;
  `ios/App/BLEManager.swift:184-224` (`receiveForMe` trusts
  `envelope.senderFingerprint` / `payload.senderName`, no circle-membership
  check on the sender; `.ack`/`.seen` branches call `removeFromOutbox`);
  `ios/Shared/Models.swift:51-72` (`senderName` inside payload, unauthenticated).
- **Exploit, plainly:** Attacker obtains Mum's public key once (photograph her
  pairing QR — it never expires, FC-08 — or be a current/ex circle member who
  paired with her). From any phone, seal a payload `{kind: imOK,
  senderName: "Mum"}` to Dad with `senderFingerprint = Mum's`. Dad's phone
  decrypts, displays "From Mum: I'm OK", notifies, and auto-acks. Worse:
  forge an `.ack` for a real message ID the attacker observed as a relay
  (IDs are plaintext in the envelope) → sender's phone marks **Delivered**
  and deletes the only copy from the outbox. Message silently never arrives.
- **Impact:** false reassurance, false alarm, silent message loss. Breaks
  spec §2.4 "no forgery" claim in the spike (spec knows production fixes
  this; the spike UI does not warn about it).
- **Fix:** Production: libsignal sessions (sender identity is cryptographic).
  Spike mitigation before family test: (a) reject envelopes whose
  `senderFingerprint` is not a current contact in `receiveForMe`;
  (b) never let an ack delete the outbox copy on its own in the spike —
  mark state but keep copy until TTL, or require ack sender == original
  recipient *and* display "unverified ack" in drill builds;
  (c) banner in-app: "Spike build: sender identity is not verified."
  Note (a) does **not** stop a member/ex-member forging another member.
- **Effort:** (a)-(c) hours. Real fix = Phase 2 libsignal, weeks.

#### FC-02 — BLE peer impersonation → envelope harvest + blackhole + fake handoff
- **Area:** BLE transport / relay admission · **Phase:** [F] mitigate, [B] fix (encrypted hello, spec §6.3)
- **Evidence:** `BLEManager.swift:388-396` characteristics are
  `.readable`/`.writeable` with no encryption/authentication requirement;
  `:344-359` identity read → `peerFingerprints[...] = fingerprint` believed
  as-is → `sendQueued` if it matches a contact; `:109-131` `sendQueued`
  sends **all** outbox + relay envelopes to that peer, not just theirs;
  `:361-370` transport ack believed → `handedOff` + `removeFromRelay`.
- **Exploit:** In a shelter/station, attacker advertises the service UUID,
  answers identity reads with Jayanti's fingerprint (harvested earlier via
  FC-04 — it never changes). Victim's phone connects (it auto-connects to
  everything, FC-04), uploads its whole queue, attacker acks each envelope
  and drops them. Victim UI: "Handed to family phone." Family never gets
  the "Need help". Attacker also keeps the ciphertext forever (see FC-03).
- **Impact:** targeted message suppression with a reassuring UI; bulk
  ciphertext/metadata harvest. This is the single most dangerous transport flaw.
- **Fix:** Spec §6.3 encrypted hello with proof of circle membership *and*
  proof of possession of the identity key before any envelope moves; send a
  peer only envelopes addressed to them plus a bounded relay budget, never
  "everything"; transport ack must be authenticated (inside hello session)
  and must never delete the sender's last copy (only a recipient sealed
  receipt may). Spike mitigation: label `handedOff` in UI as
  "Handed to a phone *claiming* to be family (spike)" and keep outbox copies.
- **Effort:** hello = days in KMP core (Phase 2). UI honesty = minutes.

#### FC-03 — No forward secrecy / post-compromise security in spike (known, but consequence understated)
- **Area:** crypto · **Phase:** [B] (libsignal); [F] disclosure
- **Evidence:** `CryptoBox.swift:11-18` (honestly documented);
  recipient identity key is long-lived (`IdentityStore.swift:29-36`).
- **Exploit:** Record/harvest envelopes today (FC-02 makes this easy), obtain
  the recipient's identity private key any time later (stolen unlocked phone,
  forensic extraction, backup — FC-06/FC-13) → decrypt the entire recorded
  history addressed to them. Ephemeral sender keys do not help; the
  recipient side is static.
- **Impact:** "harvest now, decrypt later" against exactly the long-lived
  family history this app creates.
- **Fix:** libsignal Double Ratchet (spec §5.1). Until then: do not let
  family send anything in the spike they would mind being read later, and
  say so in the drill script.
- **Effort:** Phase 2.

### High

#### FC-04 — Stable fingerprint exposed to any connecting stranger; rotating ID is theatre; auto-connect to all
- **Area:** BLE privacy / tracking / battery · **Phase:** [F] (stop exposing fingerprint), [B] (hello)
- **Evidence:** `BLEManager.swift:240-248` identity payload =
  `{fingerprint, rotatingID}`; `:413-422` served to any central that reads;
  `:295-303` `didDiscover` connects to every advertiser of the service UUID;
  `:309-314` reconnects on disconnect unconditionally; `rotatingID` is a
  random UUID unlinked to anything (`:55`, `:69-72`) and is never verified
  by the peer — it authenticates nothing and anonymises nothing.
- **Exploit:** Passive/active scanner in a mall, protest, shelter, or abusive
  ex-partner's pocket logs fingerprint + RSSI + time. Same fingerprint next
  week across town = same person. Presence/absence at home, shelter, clinic
  is inferable. Auto-connect also lets a stranger keep the phone's BLE radio
  busy (connection-slot exhaustion → real family phones can't connect;
  battery drain during a blackout).
- **Impact:** lifelong tracking ID for a product whose users may be
  vulnerable people in a disaster; availability/battery harm.
- **Fix:** Spike: remove `fingerprint` from identity characteristic entirely
  (accept that spike peer recognition breaks — or gate identity read behind
  a challenge the spike can't do yet, and recognise peers only after hello).
  Production: spec §6.2/§6.3 (rotating HMAC ID + encrypted hello). Also:
  cap concurrent connections, exponential backoff, don't reconnect to
  non-circle peripherals, duty-cycle scanning (spec §7).
- **Effort:** removing fingerprint = minutes (breaks spike recognition —
  decide consciously); proper hello = Phase 2.

#### FC-05 — Unauthenticated lock-screen/Siri check-in: false "I'm OK" / false "Need help"
- **Area:** intents / safety UX · **Phase:** [F] design decision + mitigations
- **Evidence:** `ios/Shared/CheckInIntents.swift:44-64` — no
  `authenticationPolicy`, no confirmation, no rate limit, no undo;
  `ios/Widget/FamilyCircleWidgets.swift:23-45` Controls run without unlock
  (by design); Siri phrases `:66-85` triggerable by any voice in earshot,
  including a recording/TV.
- **Exploit:** Lost/stolen/found phone, child, pocket press, bystander:
  one tap sends "I'm OK" → family stands down a search. Or repeated
  "Need help" → family enters a dangerous area / stops trusting real ones.
  There is no way for recipients to distinguish owner-sent from
  holder-sent — cryptographically it *is* the owner.
- **Impact:** the product's core safety signal can be forged by physical
  possession alone, no passcode needed. Note the tension: requiring unlock
  kills the injured/elderly use case. This must be an explicit, disclosed
  trade-off, not an accident.
- **Fix options (pick deliberately, test with family):** keep no-auth for
  "Need help" (false alarm < missed alarm) but require auth *or* a
  press-and-hold/double-tap pattern for "I'm OK" (false reassurance is the
  killer); add 10-second undo window with haptic countdown before queueing;
  rate-limit identical check-ins; recipients' UI shows "sent from locked
  phone" provenance if the platform lets you know; drill script teaches
  family: locked-phone "I'm OK" is weaker evidence. Document in residual risk (§7).
- **Effort:** hours–days. Decision is the hard part.

#### FC-06 — Plaintext at rest: messages, voice notes, contacts, family plan; no backup exclusion
- **Area:** storage · **Phase:** [B] encrypted store; [F] backup exclusion + disclosure
- **Evidence:** `ios/Shared/AppGroupStore.swift:44-49` JSON written with
  `.completeFileProtectionUntilFirstUserAuthentication` (readable after first
  unlock, i.e. effectively always on a phone in use); `records.json`
  contains message text (`Models.swift:109-136`); `plan.json` meeting points
  (`Models.swift:164-170`); decrypted voice files `:172-176`;
  no `isExcludedFromBackup` anywhere; display name in App Group defaults
  (`IdentityStore.swift:22-25`).
- **Exploit:** Unlocked/coerced phone, forensic extraction after first
  unlock, or an iCloud/Finder backup of the App Group container → full
  history, circle membership, meeting points, voice recordings. Meeting
  points are physical-safety data.
- **Impact:** total history + plan disclosure; contradicts spec §5.7
  ("OS backup MUST exclude") in the spike.
- **Fix:** Encrypted store (SQLCipher/CryptoKit-wrapped) with Keychain-held
  key (spec §5.7); exclude container from backup now (one resource value);
  auto-delete/retention policy; consider `completeFileProtection` for
  history/plan (accepting locked-receive writes queue elsewhere).
- **Effort:** backup exclusion minutes; encrypted store days (Phase 2).

#### FC-07 — Unauthenticated GATT write + unbounded reassembly/queues = trivial DoS & battery drain
- **Area:** BLE robustness / availability · **Phase:** [F] caps, [B] admission + fuzzing
- **Evidence:** `BLEManager.swift:424-434` any central may write inbox;
  `:148-163` `handleFrameData` — no cap on `frame.total`, `index`, chunk
  size, number of concurrent `transferID`s, or assembled size; buffers never
  time out; JSON decode of attacker-controlled data; `AppGroupStore`
  outbox/relay/records/seen have no size caps (`:86-138`); relay admission
  checks only plaintext fingerprint fields (`BLEManager.swift:172-173`),
  which anyone can spoof (FC-01) to fill a victim's relay queue with junk
  addressed to their family; `receiveForMe` saves attacker-sized
  `voiceData` to disk (`:205-207`); seen-cache is 2,000 entries with FIFO
  eviction (`AppGroupStore.swift:126-138`) — flood 2,000 junk envelopes to
  evict real IDs, then replay old envelopes; spec §6.5/§6.6 caps (1 MiB,
  50 MiB store, frame caps, 120 s timeout, rate limits) are **not implemented**.
- **Exploit:** Stranger with the app (or a BLE dev board) in a shelter fills
  phones' storage, exhausts memory with partial transfers, drains battery
  with connection/write churn — during the blackout when battery is life.
  Targeted variant: pre-poison `markSeen` — observe an envelope ID as relay,
  inject a garbage envelope with the same ID to the recipient first
  (`handleEnvelope:166-167` marks seen *before* decrypt/authentication);
  the real envelope is then dropped as a duplicate.
- **Impact:** availability failure of a safety tool; silent message loss via
  seen-poisoning.
- **Fix:** Implement spec §6.5/§6.6 caps now (they're already written):
  max envelope/frame/total sizes, reassembly timeout + concurrency cap,
  relay store cap with eviction, per-peer rate limits, mark seen only after
  successful decrypt (or keep a separate "seen-but-unverified" set), silent
  drop + backoff for offenders. Fuzz the frame parser before beta.
- **Effort:** caps = a day; fuzzing harness = days.

#### FC-08 — Pairing QR never expires, is always on screen, and scan = instant trust
- **Area:** identity/pairing · **Phase:** [F]
- **Evidence:** `Models.swift:139-162` v1 payload: name + public key +
  fingerprint, no expiry, no nonce, `version` field never checked on scan;
  `ContentView.swift` CircleView shows the QR whenever the Family tab opens
  and `handleScan` adds the contact immediately — safety number is displayed
  as small text with an instruction to compare, but nothing *gates* on it;
  `AppGroupStore.addContact:59-70` silently renames an existing contact if
  the fingerprint matches (name spoofing on re-scan).
- **Exploit:** Photograph/screenshot someone's QR (shoulder-surf, photo
  library, video call background) → forever able to send them forged
  messages (FC-01), spam them, and recognise their phone by fingerprint
  (FC-04). Social variant: attacker shows *their* QR labelled with a family
  member's name; elderly user scans, never compares the 32-char hex safety
  number (nobody will — see FC-24), attacker is now "family", receives
  every fan-out check-in and voice note legitimately.
- **Impact:** impersonation and circle infiltration at the trust root.
- **Fix:** Spec §3.2 v2 QR (10-min expiry, prekeys, mutual confirmation,
  explicit safety-number "matches" gate before first message) for
  production. Spike/family-test minimum: QR behind a "Show pairing code"
  button with auto-hide, confirmation screen after scan showing name +
  safety words with "This is really [name], I compared" tap, reject
  unknown payload versions, never silently rename.
- **Effort:** UI gating hours; v2 payload Phase 2.

#### FC-09 — Envelope header unauthenticated and mutable by relays
- **Area:** crypto/protocol · **Phase:** [B]
- **Evidence:** `Models.swift:77-106` sender/recipient fingerprints,
  created/expires, hopCount/maxHops are plaintext JSON outside the sealed
  box; `CryptoBox` uses no associated data. Relay checks trust these fields
  (`BLEManager.swift:166`).
- **Exploit:** Relay (or anyone) resets `hopCount` to 0 and extends
  `expiresAt` → envelope circulates forever (relay-loop battery drain,
  replay after seen-cache eviction, FC-07). Swap recipient fingerprint →
  misdelivery confusion/DoS. Backdate/forward-date → UI ordering lies.
- **Impact:** replay, loops, metadata tampering; undermines TTL/hop safety valves.
- **Fix:** Bind header into ciphertext as AAD / signed preamble (spec §6.4
  already calls for this — note libsignal does not offer arbitrary AAD, so
  the "hash into plaintext preamble" fallback must be designed properly,
  not hand-waved; see FC-21). Hop count specifically cannot be fully
  authenticated if relays must increment it — use a relay-appended,
  per-hop attestation or accept hop count as advisory and enforce TTL +
  dedup + store caps as the real limits.
- **Effort:** design + Phase 2 implementation.

#### FC-10 — Metadata: fan-out + plaintext routing reveals circle size, relationships, timing
- **Area:** metadata · **Phase:** [B] sealed sender; [F] disclosure
- **Evidence:** Envelope carries both fingerprints in clear
  (`Models.swift:79-80`); `OutboxService.sendToCircle:20-36` creates one
  envelope per member back-to-back; `sendQueued` dumps all of them to one
  peer (FC-02). Padding buckets exist (`CryptoBox.swift:26-37`) but JSON +
  base64 framing means wire size still distinguishes check-in vs text vs
  voice (voice is 10–100× larger; buckets up to 1 MiB).
- **Exploit:** Any relay/scanner who connects learns: who talks to whom
  (fingerprint graph), circle size (fan-out count), when someone checks in,
  and roughly what kind of message. Over days in a shelter, that's a family
  structure + routine map.
- **Impact:** relationship/presence metadata — often more sensitive than content.
- **Fix:** Spec §5.4 sealed sender + routing tags — with the correction in
  FC-20 (member relays can still map tags). Reduce spike harm: send peer
  only their envelopes + bounded relay subset; jitter fan-out timing is
  cosmetic, don't bother.
- **Effort:** Phase 2.

### Medium

#### FC-11 — Lock-screen notifications leak sender + message text
- **Evidence:** `BLEManager.swift:217-219, 228-236` notification title =
  sender name (spoofable, FC-01), body = full text / check-in kind; no
  `UNNotificationContent` privacy handling, no generic-body option.
- **Impact:** Anyone seeing the locked phone reads "Need medicine" /
  message content; abusive household member monitoring is a realistic
  family-app threat. **Fix:** default body generic ("Family check-in
  received"), content only after unlock / opt-in per user; never put
  custom text in notification. **Phase:** [F] (minutes). **Effort:** trivial.

#### FC-12 — Key storage: exportable raw key, no Secure Enclave, widget keychain-access question
- **Evidence:** `IdentityStore.swift:71-101` private key stored as generic
  password item, raw representation, `AfterFirstUnlockThisDeviceOnly`
  (correct choice for locked send, but: any process with keychain access
  to that item can export the key; no `SecAccessControl`, no biometric gate
  — deliberate for locked send, must be disclosed); X25519 keys cannot live
  in Secure Enclave (P-256 only), so "Secure Enclave" language in
  `CONCEPT.md` overstates spike reality. **Functional-security risk:**
  entitlements declare only the App Group, no
  `keychain-access-groups`; the widget/control extension (different bundle
  ID) may therefore *not* share the app's keychain item and may silently
  generate a **second identity** — locked check-ins would carry an unknown
  sender fingerprint. Verify on device before family test; add shared
  keychain access group if needed.
- **Phase:** [F] verify + fix access group; [B] key-management design with libsignal.
- **Effort:** hours + device test.

#### FC-13 — No revocation, removal is cosmetic; ex-members keep working
- **Evidence:** `ContentView` swipe-delete only edits local `contacts.json`;
  `receiveForMe` accepts direct messages from non-contacts anyway (FC-01);
  no epochs/circle secret in spike (spec §3.3 is production design).
  Deleted/abusive ex-member can still send, still recognise phones (FC-04),
  still forge (FC-01). Their phone keeps all history (true even in spec —
  disclosed there, not in spike UI).
- **Fix:** Production epochs + CS rotation (spec §3.3). Family-test minimum:
  reject non-contact senders (FC-01a) so delete at least stops direct
  messages; UI copy: "Removing stops new messages on this phone only; they
  keep old messages and can still see your phone nearby in spike builds."
- **Phase:** [F] partial, [B] full. **Effort:** hours / Phase 2–3.

#### FC-14 — Presence surveillance inside the family (coercive-control surface)
- **Evidence:** Nearby list with name + proximity + last-seen
  (`ContentView` Home/Circle, `AppGroupStore.touchContact`), automatic
  seen receipts on message view (`ContentView` MessagesView `onAppear`),
  delivered/seen states, last-seen timestamps persisted in contacts.
- **Risk:** The same features that reassure ("Mum's phone was nearby 10 min
  ago") enable monitoring: abusive partner/parent checks proximity,
  last-seen, whether a message was read and when. No pause/invisible mode,
  no per-member sharing controls, seen receipts cannot be turned off.
- **Fix:** Per-member controls (share proximity? send seen receipts?),
  a discreet pause, and honest onboarding copy. Treat as safety feature,
  not settings polish. **Phase:** [B], design in Phase 4 field testing.
- **Effort:** days.

#### FC-15 — Voice notes: plaintext temp file never deleted, no receive-side caps, parser exposure
- **Evidence:** `VoiceNote.swift:33-39` records to a temp `.m4a`, `stop()`
  returns data but never deletes the file; outgoing voice saved plaintext
  in App Group (`OutboxService.swift:37-39` — also under the *original*
  payload ID while per-recipient records use different IDs, so sender-side
  playback lookup likely misses: correctness bug with a plaintext-copy
  side effect); incoming voice saved plaintext (FC-06), no size/duration/
  format validation before `AVAudioPlayer` parses attacker-controlled AAC
  (`ContentView` MessagesView). iOS shows a mic indicator while recording —
  good — but there is no in-app recording consent/retention UX, and no
  transcription (so no transcript leak — credit; when transcription arrives
  it must be on-device only, spec §10 implies this, state it as MUST).
- **Fix:** Delete temp file in `stop()`; cap receive size/duration; validate
  container before playback; retention/auto-delete for voice files.
- **Phase:** [F] temp delete + caps. **Effort:** hours.

#### FC-16 — App Group store races and silent data loss
- **Evidence:** `AppGroupStore.swift` `NSLock` is per-process; app and
  widget/control extension load-modify-save whole JSON files concurrently
  (locked Control tap while app drains outbox) → lost updates (a queued
  "Need help" overwritten). Corrupt/partial JSON → `load` returns fallback
  empty → contacts/outbox silently wiped. All save errors swallowed
  (`try?`). `SendCheckInIntent.perform` also swallows errors into
  "queued 0" messaging that may mislead (`CheckInIntents.swift:58-62`).
- **Impact:** silent loss of emergency messages — availability/integrity.
- **Fix:** Single-writer design or file coordination (`NSFileCoordinator`),
  append-only outbox log, corruption quarantine + user-visible error,
  never silently fall back to empty for contacts/outbox.
- **Phase:** [F] for outbox path. **Effort:** days.

#### FC-17 — Spec: circle secret in QR is a skeleton key
- **Evidence:** Spec §3.1/§3.2 — QR carries `cs` (circle secret) used for
  hello proof, routing tags, rotating IDs. 10-min expiry helps, but a photo
  taken inside the window compromises hello admission + tag mapping +
  rotID recognition until CS rotation (which only happens on revocation).
- **Fix:** Per-pairing ephemeral wrapping of CS (encrypt CS to the scanner's
  ephemeral key shown in a return QR / BLE confirmation), CS rotation on
  every membership change (not just removal), and treat CS compromise as a
  first-class incident in the drill/plan card. **Phase:** [B] design freeze.
- **Effort:** design days.

#### FC-18 — Spec: social recovery / organiser single point of failure
- **Evidence:** Spec §3.3–§3.4 — one organiser signs epochs; recovery needs
  2 members co-signing but organiser folds it in; attestation has no
  expiry/nonce specified (replayable); organiser phone lost/coerced =
  circle cannot revoke/recover (or attacker with organiser phone can
  re-admit anyone, remove everyone).
- **Fix:** Attestation expiry + epoch binding + nonce; organiser-transfer
  and organiser-loss procedure rehearsed in drill; consider 2-of-n epoch
  signing for removal/recovery. State plainly: organiser is a trusted role.
- **Phase:** [B]. **Effort:** design days.

#### FC-19 — Spec: prekey exhaustion / rollback without a server
- **Evidence:** Spec §5.2 — OPKs distributed by QR/BLE refresh; a member (or
  CS holder, FC-17) can burn a victim's OPKs by initiating sessions, forcing
  weaker no-OPK X3DH; refresh envelopes need monotonic versioning or an old
  signed SPK bundle can be replayed (rollback). SPK private retention 30
  days widens compromise window — necessary, but bound it.
- **Fix:** OPK replenishment + exhaustion telemetry in UI ("security
  reduced, meet to refresh"), refresh sequence numbers, reject stale SPK.
- **Phase:** [B]. **Effort:** days in Phase 2.

#### FC-20 — Spec overclaim: sealed-sender routing tag does not hide recipient from member relays
- **Evidence:** Spec §5.4 — `routing tag = HMAC(CS, recipient_ik ‖ epoch)`;
  every member knows CS and every member's IK, so every member relay can
  compute all tags and map tag → recipient exactly. Sender is hidden only
  until timing/source-peer correlation (relay knows which phone handed it
  the envelope). Spec §2.4 "relays don't learn sender/recipient" is
  therefore **false against member relays** (true only against strangers,
  who can't relay anyway). Daily tag rotation (§5.4 v1.1) does not fix
  member mapping.
- **Fix:** Correct the claims table now (honesty is the brand); if recipient
  hiding from members is actually wanted, it needs per-recipient rotating
  tags derived from a secret the relay doesn't have — which breaks relay
  admission filtering; that trade-off must be chosen explicitly. My
  recommendation: accept member-relays-know-recipient, disclose it, spend
  effort elsewhere.
- **Phase:** [F] doc correction (minutes). **Effort:** trivial; do it before anyone quotes the table.

#### FC-21 — libsignal integration risks: licensing, bindings, AAD, versioning
- **Evidence:** ADR-002/spec §5.1 assume Swift+Kotlin libsignal bindings in
  a KMP core. Risks to verify *before* Phase 2 commits: **libsignal is
  AGPL-3.0** — a closed-source paid app using it has real licence
  obligations (this interacts directly with spec §12.3 open-core decision;
  get advice, don't discover it at launch); KMP/iOS binding maturity
  (official Swift package exists; Kotlin Multiplatform wrapping is your
  own work — native interop + memory safety at the boundary); no arbitrary
  AAD (FC-09); session state storage format/migration across libsignal
  upgrades; PQXDH availability parity iOS/Android (spec §12.1).
  Supply chain generally: pin versions, verify checksums/signatures,
  reproducible builds where feasible, SBOM; XcodeGen/Gradle plugin
  provenance; no analytics/ads SDKs (already policy — keep it, it is a
  genuine security feature).
- **Phase:** [B], licence decision before Phase 2 code. **Effort:** days of verification + legal advice.

#### FC-22 — Android skeleton gaps (future, but cheap to note now)
- **Evidence:** `android/app/src/main/AndroidManifest.xml` — foreground
  service declared without `foregroundServiceType` (required Android 14+;
  connectedDevice type + `FOREGROUND_SERVICE_CONNECTED_DEVICE` permission),
  so the always-on relay will crash/be rejected as-is; `BLUETOOTH_SCAN`
  with `neverForLocation` while the app derives proximity/presence — Play
  policy + honesty issue if presence is used as location; permissions
  requested as a block (mic/camera) instead of just-in-time; `allowBackup=false`
  is correct; no network permission is correct and worth advertising.
  Android lock-screen shortcuts need the same FC-05 analysis; Keystore
  `setUnlockedDeviceRequired(false)` decision (spec §5.7) must be explicit.
- **Phase:** [B] Phase 3. **Effort:** hours once building.

#### FC-23 — iOS platform/compliance traps
- **Evidence:** `ios/project.yml` — `audio` background mode declared
  (voice-note playback does not need it; unjustified background modes are
  an App Store rejection risk and a privacy-review flag); no privacy
  manifest (`PrivacyInfo.xcprivacy`) yet; no
  `ITSAppUsesNonExemptEncryption` export-compliance declaration (required;
  standard encryption exemption paperwork, also for other jurisdictions);
  iOS 18 minimum excludes older phones elderly relatives actually own —
  security vs reach decision, make it consciously; free-Apple-ID signing
  expires in 7 days — a family test that silently stops working after a
  week is a safety hazard, not just inconvenience (TestFlight/paid program
  before relatives depend on it).
- **Phase:** [F] signing-expiry warning; [B] the rest. **Effort:** hours.

#### FC-24 — Accessibility vs security: safety-number fatigue will defeat pairing verification
- **Evidence:** 32-char hex safety number (`IdentityStore.swift:53-60`),
  displayed small, comparison optional in flow (FC-08); docs/accessibility.md
  correctly flags words-vs-hex as unresolved. Elderly/blind users — the
  headline audience — are the *least* able to compare hex and the *most*
  likely to tap through. A verification step everyone skips is not a control.
- **Fix:** Word-list safety phrases (English/Bengali decision, spec §12.6),
  spoken comparison mode with its own risk note, mutual-scan as the primary
  control (both phones present = strong), safety check as secondary.
  Test pairing with a real 70-year-old before beta (ROADMAP Phase 4 exit
  criterion already says this — hold the line).
- **Phase:** [B]. **Effort:** design + field testing.

### Low

#### FC-25 — Version fields ignored; downgrade/confusion surface
QR `version`, envelope (spike has none), schema `version:1` vs spike JSON
envelope vs spec binary envelope — three formats already, parsers accept
whatever decodes. Unknown version/type must drop, never best-effort parse
(spec §6.8 says this; spike doesn't). **Phase:** [B]. **Effort:** hours.

#### FC-26 — KMP core / schema drift from spec and iOS
`shared/kmp-core` padding buckets differ from iOS (256/1K/4K/16K/64K vs
256…1M) — cross-platform size fingerprinting + interop bug;
`DedupCache` 2,000 vs spec ≥10,000; `RelayRules` expiry uses sender
created-at with no grace (spec §6.5 local-clock + 24 h); Kotlin
`Envelope`/`CircleMember` data classes with `ByteArray` (broken
equals/hashCode, mutable shared arrays); envelope schema requires fields
spike doesn't emit. None exploitable today (core unused), all will bite at
integration. Single source of truth + test vectors before Phase 2.
**Phase:** [B]. **Effort:** hours.

#### FC-27 — Testing gaps
3 unit tests (`ios/Tests/CryptoBoxTests.swift`); the tamper test opens with
the *wrong identity* (test harness key ≠ recipient), so it passes even if
tag verification were broken — it does not test what its comment claims.
No tests for: sender forgery, replay, seen-poisoning, frame-parser fuzzing,
reassembly caps, QR parsing fuzzing, ack forgery, store corruption/races.
Test vectors in spec §6.9 are illustrative with zero-filled ciphertext.
No formal verification (fine — libsignal carries that burden; your
*integration* and BLE parser are what need fuzzing). **Phase:** [F] fix
tamper test; [B] fuzzing. **Effort:** hours–days.

#### FC-28 — Operational: key loss = identity loss; no update/downgrade story
No backup (deliberate), so lost phone = new identity + re-pair everyone +
history gone — disclosed in spec §3.4, must be on the printed plan card and
drill, or families will discover it mid-disaster. No in-app update
mechanism beyond stores; a circle with one never-updated phone (spec §6.8)
means old vulnerable versions stay in the trust circle indefinitely —
minimum-version epoch policy needed. Crash logs/support: no telemetry is
good for privacy, bad for diagnosing field failures; plan opt-in,
user-sent diagnostics. **Phase:** [B]. **Effort:** design days.

#### FC-29 — Legal/privacy framing
Presence/proximity/last-seen is personal data (GDPR etc.) even with no
server — "no data collected" privacy label needs care (data is processed
on-device and shared with circle by design). Emergency-adjacent marketing
copy is a liability surface (spec/ROADMAP already disciplined — keep
"not an emergency service" everywhere, including store listing and
Control descriptions, which the spike does well). Children in circles,
location inference, and crypto export rules (FC-23) need a pre-launch
legal pass. **Phase:** [L]. **Effort:** advice, days.

#### FC-30 — Small stuff, collected
Display-name spoofing/homographs (name is self-asserted, shown as identity
in notifications/UI — always pair name display with verified-contact state);
`fingerprint` truncated to 128 bits (fine) but safety number shows only
that truncation (fine — say so); zero padding instead of random (fine
inside AEAD); HKDF salt construction acceptable for spike; ChaChaPoly
nonce random via CryptoKit (fine); `Timer`-based rotating ID won't fire
reliably in background (moot, FC-04); drill "I'm OK" is a real check-in
indistinguishable from a real one (accessibility doc says drill messages
must be marked — spike doesn't); badge count not managed; Siri dialog
speaks check-in content aloud (shoulder-surfing by ear). **Phase:** [F]/[B]
mixed. **Effort:** hours total.

### Counts

| Severity | Count | IDs |
|---|---|---|
| Critical | 3 | FC-01, FC-02, FC-03* |
| High | 7 | FC-04 – FC-10 |
| Medium | 14 | FC-11 – FC-24 |
| Low | 6 | FC-25 – FC-30 |
| **Total** | **30** | |

*FC-03 is Critical for reliance, known/documented for spike.

---

## 3. Weak-point map — where the system is weakest

1. **Authentication of everything that isn't content.** Content encryption
   (even spike) is the strongest part. Sender, peer, ack, header, pairing
   name, notification identity — all unauthenticated claims. Every Critical
   finding lives here. Production design fixes most of it (libsignal +
   hello); until then the app is a confidential pipe that believes anyone.
2. **The pairing moment.** Trust root is a non-expiring QR, shown casually,
   scanned into instant trust, verified by a hex string nobody will compare.
   Compromise here is silent and permanent. Families will pair once, in a
   kitchen, distracted — design for that kitchen.
3. **The locked phone as a signing oracle.** AfterFirstUnlock keys + no-auth
   Controls mean physical possession = ability to send authenticated
   check-ins. Necessary for the use case, dangerous if undisclosed (FC-05).
4. **Endpoint / unlocked phone.** Plaintext history + plan + voice (FC-06),
   exportable identity key (FC-12), presence surveillance features (FC-14).
   The threat model names coercion; the spike does nothing to limit its blast radius.
5. **Metadata and presence.** Stable fingerprint (FC-04), plaintext routing
   graph (FC-10), fan-out counting, RSSI proximity, last-seen. In a disaster
   shelter, "who is with whom, who is alone, who just checked in" is
   operationally sensitive.
6. **Availability under hostile/bored strangers.** No caps anywhere (FC-07).
   Safety tools fail by being dead/flat/full at the wrong moment.
7. **Unaudited crypto + integration.** Spike crypto is throwaway (known);
   the risk is *schedule* — libsignal licence/binding surprises (FC-21)
   discovered after the family UX is built on top.

What is **not** a weak point: the absence of a server (removes whole attack
classes), the honest-states UX, the claims discipline, circle-only relay
intent, padding buckets, dedup intent, no analytics/ads, no location
permission. The bones are good.

---

## 4. Attack trees — three disaster-scenario walkthroughs

### Attack A — "False all-clear" (forgery, FC-01 + FC-08)
Goal: stop family searching for Mum.
1. Before disaster: attacker photographs Mum's pairing QR at a family
   gathering (it's on her Family tab), or is an ex-member who paired with
   the family last year. QR never expires; public key obtained.
2. Earthquake, networks down. Mum is trapped, phone dead.
3. Attacker (looter, abusive ex, or just a troll with the app) seals
   `{imOK, senderName:"Mum"}` to Dad, `senderFingerprint` = Mum's.
4. Dad's phone: decrypts, shows "From Mum: I'm OK", lock-screen
   notification (FC-11), auto-acks. Dad stands down, tells others.
5. Variant: attacker instead forges the *ack* for Dad's real "Where are
   you?" — Dad sees Delivered, stops retrying, copy deleted.
**Breaks at:** libsignal sender authentication; spike mitigation FC-01(a)
only helps if attacker was never a contact.

### Attack B — "Shelter blackhole" (impersonation + harvest, FC-02/03/04/07)
Goal: suppress + surveil a family's messages in a relief shelter.
1. Attacker scans BLE, connects to each FamilyCircle phone (app
   auto-connects back), reads stable fingerprints, builds family graph
   from envelope routing fields over an evening.
2. Attacker advertises as Jayanti (her fingerprint). Koushik's phone hands
   over its entire queue: "Need help, medicine" envelopes for the circle.
3. Attacker acks each → UI "Handed to family phone"; drops all.
4. Attacker keeps ciphertext. Months later a family phone is stolen
   unlocked / backed up (FC-06) → identity key → decrypt harvested history
   (FC-03). Voice notes included.
5. Optional: flood junk frames to drain batteries before nightfall (FC-07).
**Breaks at:** encrypted hello with key-possession proof (FC-02 fix),
forward secrecy (FC-03), caps (FC-07).

### Attack C — "Helpful stranger with the locked phone" (FC-05 + FC-11 + FC-14)
Goal: misdirect family using the victim's own phone.
1. Elderly father's phone is found/lost/taken in an evacuation; locked.
2. Holder taps the Lock Screen "I'm OK" Control (or says the Siri phrase).
   No passcode, no undo. Family receives a genuine, correctly-signed
   check-in. Search called off; father is elsewhere, phoneless.
3. Holder also reads lock-screen notifications as family replies arrive
   (FC-11): meeting point, who is where, "we're at the school gym".
4. If holder later gets the phone unlocked (weak passcode, coercion,
   family member who knows it): full history, plan card, nearby-family
   proximity to walk toward/away from them (FC-06/FC-14).
**Breaks at:** FC-05 mitigations (auth/pattern for "I'm OK", undo,
provenance), generic notifications (FC-11), encrypted store (FC-06).
Note: no cryptography fixes a holder-sent check-in; only UX/provenance does.

---

## 5. Prioritized fix roadmap (mapped to ROADMAP phases)

### Before family test — Phase 0 exit additions [F]
Acceptance: each item demonstrable on two real phones.
1. Reject non-contact senders in `receiveForMe`; acks never delete the
   sender's last copy in spike; in-app banner "spike: sender not verified"
   (FC-01). *Test:* forged envelope from unpaired phone is dropped + logged.
2. `handedOff` UI wording honest ("handed to a phone claiming to be
   family — spike"); keep outbox copy until recipient receipt or TTL (FC-02).
3. Remove stable fingerprint from identity characteristic *or* accept and
   document tracking risk for the test only — decision recorded (FC-04).
4. FC-05 decision: "I'm OK" gets auth/pattern/undo; "Need help" stays
   one-tap; rate limit; drill script explains locked-phone provenance.
   *Test:* pocket/child simulation cannot send "I'm OK" accidentally.
5. Generic notification body by default (FC-11). Backup exclusion on App
   Group container (FC-06 partial). Delete voice temp file; receive caps (FC-15).
6. Frame/envelope/queue caps + reassembly timeout; mark-seen after decrypt
   (FC-07 partial). *Test:* junk-flood script for 10 min — app alive,
   battery sane, real check-in still delivers.
7. QR behind button + auto-hide; post-scan confirmation with safety words;
   no silent rename; reject unknown QR version (FC-08 partial).
8. Verify widget/control shares identity keychain item on device (FC-12);
   warn family testers about 7-day free-signing expiry (FC-23).
9. Correct spec §2.4/§5.4 recipient-hiding claim (FC-20); fix tamper test (FC-27).

### Before public beta — Phases 2–5 [B]
1. libsignal integration (licence decision first, FC-21) + sealed sender +
   header binding design (FC-09) + prekey lifecycle (FC-19).
2. Encrypted hello, rotating IDs that mean something, connection caps/
   backoff/duty cycling (FC-02/04/07 full).
3. Encrypted at-rest store, retention/auto-delete, key management (FC-06/12).
4. Membership epochs, revocation, CS rotation, recovery hardening
   (FC-13/17/18). Presence/seen-receipt controls (FC-14).
5. BLE parser + QR parser fuzzing; real cross-platform test vectors;
   KMP/iOS constant drift eliminated (FC-26/27).
6. Safety-word pairing tested with elderly/blind users (FC-24);
   Android foreground-service type + permission UX (FC-22);
   privacy manifest, background-mode justification, export compliance (FC-23).
   *Beta exit addition:* independent review of hello + relay admission,
   even if full audit waits for Phase 6.

### Before launch / "secure" claims — Phase 6 [L]
Independent audit (design + core + BLE fuzzing, spec §11) published with
fixes; claims table re-verified line by line against shipped code; legal
pass (FC-29); minimum-version policy (FC-28); security@ + disclosure live.

---

## 6. What is already strong (credit where due)

- **Honest-states UX** — queued ≠ sent, handedOff ≠ delivered. Most mesh
  apps lie here; this one was designed not to. Keep it under schedule pressure.
- **Claims discipline** — `SECURITY.md`, spec §2.4/§11, "not an emergency
  service" in UI, Control descriptions, and docs. This is rare and valuable.
- **No server / no account / no phone number / no analytics / no ads /
  no location permission** — entire attack and subpoena classes deleted.
- **Closed circle + in-person QR trust root** as a concept; fan-out for
  ≤12 is the right simplicity call (ADR-003).
- **Spike crypto choices within its limits** — CryptoKit primitives,
  ephemeral X25519, HKDF, ChaChaPoly, padding buckets, tamper-evident
  ciphertext; limitations documented in-code where a future maintainer
  will see them.
- **AfterFirstUnlock reasoning** — the locked-send key-accessibility trap
  is identified and handled deliberately, not discovered in production.
- **Spec quality** — threat model, relay caps, hello design, migration
  path, audit gate. Most findings above are "spike doesn't implement the
  spec yet" or "spec overclaims in one table cell" (FC-20), not "spec is naive".
- **Drill-mode / kill-criteria culture** — Phase 0 gate and pocketed-delivery
  kill criterion are exactly how a safety product should be sequenced.

---

## 7. Residual risk statement (honest version for family / users)

> FamilyCircle encrypts check-ins, texts, and voice notes on your phone and
> delivers them over Bluetooth through your family's phones — no internet,
> no account, no server. People outside your circle cannot read your
> messages.
>
> What it cannot do: it is **not an emergency service** and cannot call for
> help. Delivery needs a family phone in Bluetooth range — usually minutes,
> sometimes never. Bluetooth off, a dead battery, or swiping the app away
> can stop messages until the app is opened or the lock-screen button is tapped.
>
> Anyone holding your locked phone can tap "I'm OK" or "Need help" — treat a
> check-in as strong evidence, not proof, especially if the phone was lost.
> Anyone nearby can tell a FamilyCircle phone is present, and family phones
> carrying your messages can see that a message passed and delay or drop it
> (delivery receipts show this; they cannot read or change it). If someone
> unlocks your phone, they can read your history — use a strong passcode.
> If you lose your phone, your history is gone and family must re-pair the
> new phone in person; anyone removed from the circle keeps messages they
> already received.
>
> Pre-audit builds (spike/beta) additionally do not yet verify sender
> identity cryptographically or protect old messages if a phone key is
> later stolen. Do not rely on those builds for real emergencies.

---

*Audit ends. Recommended next step: fix the Phase 0 [F] list (days, not
weeks), re-run the two-phone drill including a deliberate forgery/blackhole
attempt, then proceed to Phase 1/2 as roadmapped. Do not put relatives on
the current spike.*
