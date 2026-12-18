# FamilyCircle — Shared Protocol & Security Design

Version: 0.1 draft, 2026-12-17. Status: **design spec, not audited, not
production security software.** The spike in this repo (`Shared/CryptoBox.swift`)
does not implement this document; §9 is the migration path.

Audience: one developer implementing iOS (Swift/SwiftUI) and Android
(Kotlin/Compose) with a Kotlin Multiplatform (KMP) shared core. Everything
here is platform-neutral unless marked iOS/Android. BLE GATT is the only
transport in v1 — it is the only radio that works iPhone↔Android offline.
No server, no account, no phone number, no third-party API.

Conventions: MUST/SHOULD/MAY per RFC 2119. All multi-byte integers are
big-endian. All hashes SHA-256, all KDFs HKDF-SHA256, all MACs HMAC-SHA256
unless a cited protocol (Signal) says otherwise. Domain-separation strings
are prefixed `FC1-`.

---

## 1. Product boundary (what the protocol must serve)

- Closed circle, ≤12 members, paired in person by QR. No public discovery,
  no strangers, no stranger relay.
- Message types: canned check-ins, short text (≤1,000 chars), voice notes
  (≤60 s), delivery/seen receipts, membership updates. No live calls, no
  photo/file transfer in v1.
- Store-and-forward: a message may sit encrypted on the sender's phone, then
  on circle members' phones, for up to 7 days / 5 hops before delivery.
- Honest delivery states: `queued → handedOff → delivered → seen`, plus
  `expired`. `handedOff` means a circle phone stored it — never "sent".

## 2. Threat model

### 2.1 Assets
Message content (text/voice), who is in the circle, who sent to whom and
when, physical presence/location of members, availability of delivery,
identity keys, message history at rest.

### 2.2 Adversaries
| Adversary | Capability assumed |
|---|---|
| Relay member phone | Honest-but-curious or compromised circle phone carrying sealed envelopes; can read all routing fields, drop/delay/replay/reorder, log timing/size. |
| Nearby scanner | Passive BLE listener, or active: connects to the GATT service, sends crafted frames. Does not know circle secrets. |
| Stranger with the app | Full protocol implementation, no circle membership. Tries to join, inject, enumerate, DoS. |
| Malicious circle member | Valid member, hostile intent: spam, impersonate within UI limits, leak content they legitimately received, refuse relay. |
| Stolen/lost phone | Locked (passcode unknown) or unlocked/coerced. Separate cases — see claims table. |
| Network shutdown / censor | No internet, possibly hostile RF environment, app-store removal. Cannot break BLE locally. |
| Future key compromise | Attacker records ciphertext today, obtains a device key later. |

Out of scope: nation-state RF direction-finding, compromised OS/hardware,
side channels, a member photographing their screen. We do not claim to
resist these; we say so in-app.

### 2.3 Non-goals (explicit)
- Not an emergency service; no SOS-to-911, no location dispatch.
- No anonymity against a nearby observer who can see you physically.
- No protection of content from its intended recipient (they can copy it).
- No delivery guarantee: Bluetooth off, dead battery, force-quit app, or
  nobody in range ⇒ nothing moves. The protocol's job is honesty about
  that, not magic.
- No resistance to a member who is coerced into unlocking their phone.

### 2.4 Honest claims table
| Claim | Protects | Does NOT protect |
|---|---|---|
| Content confidentiality | Relays, scanners, strangers cannot read text/voice | Recipient leaking; unlocked stolen phone |
| Content integrity / no forgery | Relay/scanner cannot modify or forge a message from a member | Malicious member sending as themselves |
| Forward secrecy | Recorded ciphertext stays sealed if keys leak later (production ratchet only — **not spike**) | Spike sealed-box: recipient identity-key leak opens past envelopes |
| Post-compromise security | Session heals after compromise once new ratchet keys flow (production only) | Messages sent before healing |
| Sender/recipient metadata | Strangers/scanners don't learn sender/recipient (authenticated hello, no fingerprint on air) | **Member relays CAN map routing tags/fingerprints to members** — they know the circle secret + all identity keys (FC-20). Sealed sender does NOT hide recipient/sender from member relays; timing/size correlation also remains |
| Presence privacy | Strangers can't enumerate circle members (rotating IDs, encrypted hello) | Anyone can see *a* FamilyCircle phone is nearby; RSSI ≈ distance |
| Availability | Multi-path relay, receipts expose dropping | Relay dropping/delaying; RF jamming; force-quit |
| At-rest | Locked stolen phone: keys + store encrypted | Unlocked/coerced phone; weak passcode + forensic extraction |

Marketing rule: only claims in the left column, only after the production
crypto in §5 ships, and "secure" only after §11 audit. Before that:
"encrypted, no server, paired in person" — factual, narrow.

## 3. Identity and circle membership

### 3.1 Identity keys
Each install generates, on-device, never exported:
- **Identity keypair** `IK`: Curve25519 (X25519 agreement + Ed25519 signing
  via XEdDSA, as libsignal does). Long-lived; this *is* the member.
- **Signed prekey** `SPK` + signature by IK, rotated ≥ every 30 days.
- **One-time prekeys** `OPK[100]`, replenished when peers meet / app opens.
- **Circle secret** `CS`: 32 random bytes per circle, created by organiser,
  shared only inside QR pairing / membership updates (§3.3). Used for
  rotating advertisement IDs and relay admission, **never** for content.

Fingerprint = first 16 bytes of SHA-256(IK public), hex. Safety number =
fingerprint grouped in 4s, plus a word list rendering later for elderly
users (words beat hex; decide in accessibility testing).

### 3.2 QR pairing payload (versioned)
QR content is a URL so a stock camera degrades gracefully:
`familycircle://pair?v=2&d=<base64url(CBOR)>` with CBOR map:
```
{ v:2, name:"Mum", ik:<32B>, spk:<32B>, spk_sig:<64B>, opk:<32B>,
  circle_id:<16B>, cs:<32B>, epoch:1, exp:<unix, +10 min> }
```
Rules: `exp` ≤10 min (a photographed QR must go stale); pairing is mutual —
both phones scan each other, or one scan + BLE confirmation exchange (§6.3)
completes the reverse direction; UI MUST show safety numbers and require
explicit "matches" tap before first message. Spike v1 payload
(`PairingPayload` JSON, name+key+fingerprint) is accepted only in spike
builds; production MUST reject v1 (no expiry, no prekeys, leaks name).

### 3.3 Membership, epochs, revocation
- Circle state = signed member list: `{circle_id, epoch, members:[{ik,
  name, role}], removed:[ik…]}` signed by organiser IK (Ed25519). Epoch
  increments on every add/remove/rotate.
- Membership updates travel as a special envelope type (§6.4) to all
  members, relayed like messages. Members accept only higher epochs with a
  valid organiser signature; conflicts (two organisers) are out of scope —
  one organiser per circle in v1, transfer is a signed epoch update.
- **Revocation** (lost phone, member leaves): organiser issues epoch+1
  without them and rotates `CS`. Remaining members stop relaying for,
  accepting from, and advertising-recognising the removed IK. The removed
  phone keeps old history — say so plainly; revocation is prospective.
- Cap 12 enforced at pairing and in epoch validation.

### 3.4 Social recovery / device replacement
No server ⇒ no password reset. New phone = new IK. Recovery is
**re-admission**: 2 existing members (or organiser + 1) scan the new
phone's QR in person and co-sign a recovery attestation
`{old_ik, new_ik, circle_id, epoch}`; organiser folds it into next epoch.
History is **not** restored and old ratchet sessions do not transfer —
peers start fresh sessions to the new IK. UI copy must state this before
disaster, on the printed family plan card. A single member alone MUST NOT
be able to re-admit (that is an impersonation path).

## 4. (Reserved — transport is §6; crypto first because it constrains it)

## 5. Cryptography

### 5.1 Production target: Signal Protocol via libsignal
Use **libsignal** (official, audited; Swift + Kotlin bindings exist) —
do not implement the ratchet ourselves. Sessions are pairwise between
circle members. X3DH (PQXDH where libsignal supports it on both platforms;
else X3DH — decide at integration, record in §12) establishes sessions;
Double Ratchet gives per-message keys, forward secrecy, post-compromise
security. This replaces spike `CryptoBox` wholesale (§9).

### 5.2 Prekeys without a server
Signal normally fetches prekey bundles from a server. Here bundles move
by hand:
- QR carries IK + SPK + one OPK (§3.2) — enough to start a session offline.
- On every BLE meeting, peers exchange a **prekey refresh** envelope:
  current SPK + up to 20 fresh OPKs, signed by IK. Store per-contact.
- If OPKs run out, X3DH proceeds without OPK (protocol allows; slightly
  weaker initial forward secrecy — log it, replenish at next meeting).
- SPK rotation: new SPK signed and gossiped via refresh envelopes; keep
  previous SPK private key 30 days for in-flight first messages.

### 5.3 Group messaging for ≤12: pairwise fan-out (recommended)
Send one ratchet-encrypted envelope per recipient (spike already fans out).
- Pros: reuses pairwise sessions, per-recipient receipts, removal = stop
  sending, no group-key distribution problem, ≤11 envelopes is cheap.
- Cons: 11× ciphertext on the wire (fine for text/check-ins; voice notes
  are the cost — see §5.5), no single group transcript ordering.
- Sender Keys (Signal groups) rejected for v1: distribution/revocation
  complexity, weaker removal semantics, library support varies.
Revisit only if circle cap grows beyond ~20.

### 5.4 Sealed sender envelope
Relay-visible routing must not name sender or recipient:
- Outer envelope (§6.4) carries only: version, type, random envelope ID,
  **routing tag** = first 8 bytes of HMAC(CS, recipient_ik ‖ epoch),
  hop count, TTL expiry, padded ciphertext.
- Inside the ratchet ciphertext: sender IK, message ID, kind, body,
  sent-at, ack-for. Recipient learns sender only after decrypting.
- Relay admission: relay accepts only envelopes whose routing tag matches
  a current member (it can compute tags for its circle) and type is known.
  Strangers' envelopes are dropped silently — no error oracle.
- **Limit, corrected Dec 18, 2026 (audit FC-20):** a member relay knows
  CS and every member's IK, so it can compute every member's routing tag
  and therefore map tag -> recipient (and, with timing/fan-out, usually
  sender). Sealed sender hides parties from strangers/scanners only; it
  does NOT hide sender/recipient from member relays. Never claim
  otherwise in UI, store copy, or the claims table. Rotating tag per day
  limits cross-day linking by outsiders who later obtain CS, nothing more.
- Interim wire v2 (Dec 18 build) carries sender/recipient fingerprints
  visible to member relays and Ed25519 sender signatures; same honest
  limit applies.

### 5.5 Voice notes, check-ins, padding
- Voice: record Opus ~12 kbps mono (AAC acceptable iOS-spike), ≤60 s
  (≈90 KB). Encrypt as file: random 32B file key, ChaCha20-Poly1305 over
  audio; file key + hash + duration inside ratchet message. Fan-out sends
  the same encrypted blob with per-recipient wrapped keys — relay stores
  one blob per envelope regardless; dedup by blob hash at relay (§6.5).
- Canned check-ins are 1-byte kind codes inside ciphertext — on the wire
  indistinguishable from short text after padding.
- Padding: plaintext padded to buckets 256/512/1K/2K/4K/8K/16K, then
  64K/256K/1M for voice (spike buckets retained). Length prefix inside
  padding. Relays learn bucket only.

### 5.6 Replay, dedup, ordering
- Envelope ID: 16 random bytes. Every phone keeps a seen-ID cache
  (≥10,000 entries, persisted) — duplicates dropped before decrypt.
- Ratchet itself rejects replayed message keys. Receipts reference
  message ID inside ciphertext; a replayed receipt is idempotent.
- No global ordering; UI orders by sender sent-at + local receive time,
  labelled approximate. Clocks in a blackout drift — never trust peer time
  for security decisions (TTL uses local receipt + max age, §6.5).

### 5.7 Key storage
- iOS: Keychain, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`
  (locked emergency send must encrypt; `WhenUnlocked` silently breaks it).
  Ratchet state in encrypted store (SQLCipher or CryptoKit-wrapped file),
  key in Keychain, file protection `completeUntilFirstUserAuthentication`.
- Android: Keystore (StrongBox where available) wrapping store key;
  `setUnlockedDeviceRequired(false)` equivalent decision documented —
  same locked-send requirement, same trade-off, state it in UI copy.
- No cloud backup of keys/sessions in v1. OS backup MUST exclude them
  (iOS backup exclusion flag; Android `allowBackup=false` for store).


## 6. Wire protocol (BLE GATT)

### 6.1 Service and characteristics
One primary service. Spike UUIDs are retained so spike builds keep talking
during migration; production keeps them (UUIDs are not secrets):
| Role | UUID | Properties |
|---|---|---|
| Service | `7A3F1C2E-9B4D-4E8A-A1C5-6D2F0E9B8A71` | primary |
| Hello | `7A3F1C2F-9B4D-4E8A-A1C5-6D2F0E9B8A71` | read/write (encrypted hello, §6.3) |
| Inbox | `7A3F1C30-9B4D-4E8A-A1C5-6D2F0E9B8A71` | write with response (frames, §6.6) |
| Ack | `7A3F1C31-9B4D-4E8A-A1C5-6D2F0E9B8A71` | notify (transport ack, §6.5) |

Every phone is simultaneously central and peripheral. Scan filter is the
service UUID only (required for iOS background scanning anyway). Generic
Bluetooth devices are never counted or shown.

### 6.2 Advertisement + rotating anonymous ID
Advertisement contains service UUID only — no local name, no fingerprint
(spike identity characteristic leaking fingerprint is a known spike flaw,
removed by §6.3). Rotating ID, where a platform allows service data:
`rotID = HMAC-SHA256(CS, "FC1-adv" ‖ epoch_counter)[0..8]`,
`epoch_counter = floor(unix_time / 900)` (15 min). Circle members can
recognise "one of ours, epoch e" without learning who; strangers see
unlinkable noise. iOS background advertising drops service data / moves
UUID to overflow area — design must not depend on rotID being present;
it is an optimisation, hello (§6.3) is the truth.

### 6.3 Encrypted hello (no fingerprint exposure)
On connect, before any envelope moves, peers run a 2-message hello:
1. Initiator → responder: ephemeral X25519 public + nonce + proof =
   HMAC(CS, "FC1-hello" ‖ ephemeral ‖ nonce)[0..16].
2. Responder verifies proof (proves circle membership, reveals nothing),
   replies with own ephemeral + nonce + proof, then both derive
   `hello_key = HKDF(X25519(eph,eph), "FC1-hello-key")` and exchange,
   encrypted under hello_key: IK fingerprint, epoch, capability flags
   (protocol version, voice, max envelope), prekey refresh (§5.2).
Failure at any step: disconnect silently, exponential backoff per
peripheral ID, no UI surface. A scanner learns only that a FamilyCircle
phone exists — the honest presence limit in §2.4.

### 6.4 Envelope binary format
```
offset size field
0      1    version (=1)
1      1    type: 1=message 2=receipt 3=membership 4=prekey-refresh
2      16   envelope ID (random)
18     8    routing tag (§5.4)
26     1    hop count (incremented by relay)
27     1    max hops (=5)
28     4    created-at unix (sender clock; advisory only)
32     4    expires-at unix (created + 7d; advisory, §6.5)
36     2    ciphertext length
38     n    ciphertext (ratchet message, padded per §5.5)
```
Header is 38 bytes, unauthenticated by design (relays must read it) but
bound into the ratchet ciphertext as associated data where libsignal
allows, else hashed into plaintext preamble — tampering with routing tag
or hop count then fails decrypt or admission, never silently succeeds.

### 6.5 Relay rules
- Accept only: known type, routing tag matches a current-epoch member,
  hop < max, not expired by local clock + 24 h grace, envelope ID unseen,
  size ≤ 1 MiB. Else drop silently.
- Store sealed; forward on meeting any circle phone, direct recipient
  first, then relay carriers, oldest first, per-peer byte budget
  (default 2 MiB/meeting) so one voice note can't starve check-ins.
  Check-ins/text always jump the queue ahead of voice blobs.
- Transport ack (Ack characteristic): `{envelope_id}` = "stored here".
  Sender UI: `handedOff`. Delivered/seen are sealed receipt envelopes
  (type 2) from recipient — only they advance state to delivered/seen.
- Dedup cache persisted across launches; relay copy deleted on delivered
  receipt overheard, TTL expiry, or hop exhaustion.
- Rate limits: per-peer frame rate, per-envelope reassembly cap, global
  relay store cap (default 50 MiB, oldest voice blobs evicted first).
  A malicious member can still spam their own circle — UI block/mute per
  member is the remedy, not protocol policing.

### 6.6 Fragmentation / reassembly
BLE ATT payload varies (23–512 B). Frame format on Inbox writes:
```
0  1  frame version (=1)
1  16 transfer ID (= envelope ID)
17 2  frame index
19 2  frame total
21 n  chunk of envelope bytes
```
Chunk size = negotiated MTU − 24, min 64 B payload guarantee. Receiver
reassembles by transfer ID, caps total frames (≤16,384), times out
partial transfers after 120 s, ignores duplicate frames. Voice note
90 KB at ~200 B/frame ≈ 450 frames — seconds-to-minutes; UI must show
progress and allow check-ins to interleave between transfers.

### 6.7 Nearby scan / proximity
From advertisements + hello: circle members shown by name with proximity
bucket from RSSI (≥−55 very close, −75…−55 nearby, <−75 far; spike
thresholds retained, calibrate in field tests), last-seen timestamp.
Strangers with the app: aggregate count only, never listed, never named.
No distance in metres — RSSI does not support it honestly.

### 6.8 Versioning / backward compatibility
- Envelope version, QR version, hello capability flags negotiate down:
  peers use min(common) features; unknown type/version ⇒ drop, never crash.
- v1 MUST read v1 forever within a circle epoch; breaking change requires
  new service UUID + migration epoch + in-app drill prompt. Families will
  have one phone that never updates — design for it.

### 6.9 Test vectors (illustrative, deterministic)
Computed with the formulas above; ciphertext bytes are zero-filled
placeholders — these test header/ID derivation, not crypto.
1. Rotating ID, CS = 32 zero bytes: epoch 0 → `dc9fe739afeef57a`;
   epoch 1 → `0521410aab9d94dc`.
2. Fingerprint, IK public = bytes `00 01 … 1f` →
   `630dcd2966c4336691125448bbb25b4f`.
3. Envelope header: v1, type 1, ID `00112233…ccddeeff`, routing tag
   `aabbccddeeff0011`, hop 0/5, created 1766000000, expires 1766604800,
   ciphertext 256 B →
   `010100112233445566778899aabbccddeeffaabbccddeeff0011000569430580694c40000100`
   (38 bytes), full envelope base64 begins `AQEAESIzRFVmd4iZqrvM3e7/…`.
Production MUST publish real vectors (hello, envelope, ratchet session)
generated by the KMP core and consumed by both platform test suites —
cross-platform byte-compatibility is tested, never assumed.

## 7. Background operation and battery

- **iOS:** `bluetooth-central` + `bluetooth-peripheral` background modes,
  state restoration identifiers at every launch, pending `connect()` to
  known circle peripherals (never times out — the store-and-forward
  engine). Background scan throttled/coalesced; delivery is minutes-scale.
  Force-quit = no relaunch (Apple TN3115); Control/Siri intent tap queues
  to App Group outbox and is the recovery path. Lock Screen widget buttons
  are inactive while locked — emergency entry is iOS 18 Control / Action
  button / Siri, per spike spec.
- **Android:** foreground service with persistent notification ("Family
  check-in ready"), BLE scan/advertise with duty cycling, exact-alarm-free
  design, OEM battery-killer guidance in onboarding (Xiaomi/Samsung etc.).
  Android member = best relay; say so in family setup.
- **Duty cycling:** scan windows adapt to state — aggressive when outbox
  non-empty or drill/check-in window, sparse when idle; relay budget per
  hour; in-app battery meter from measured field data, not estimates.
- Local notifications on receipt only; no push infrastructure exists.

## 8. Metadata discipline
Rotating advertisement IDs (§6.2), sealed sender (§5.4), padded sizes
(§5.5), no analytics/ads/crash SDKs phoning home, no location permission,
no contact-book access. Stated limits: nearby presence is visible, timing
correlation by a relay/scanner is possible, routing tag links a
recipient's envelopes within an epoch. Anyone promising more over BLE is
lying; we publish this section in-app in plain language.

## 9. Migration: spike CryptoBox → production
1. Spike pairing (v1 QR, X25519 identity) is throwaway: production pairing
   is v2 QR (§3.2) with libsignal IK. Same phone can keep display name;
   keys regenerate. Families re-pair in person — acceptable pre-launch,
   never acceptable silently post-launch.
2. Envelope header (§6.4) and BLE UUIDs (§6.1) carry over; spike JSON
   envelope/frames are replaced by binary format behind version byte.
3. `CryptoBox.seal/open` call sites map 1:1 to libsignal session
   encrypt/decrypt in KMP core; OutboxService fan-out unchanged.
4. Spike builds MUST keep the "not production security" banner until
   steps 1–3 + §11 audit gate pass.

## 10. Implementation split (KMP)
Shared core (Kotlin Multiplatform): envelope codec, hello, relay/dedup/
queue logic, membership/epoch validation, libsignal session management,
padding, test vectors. Platform shells: BLE stack, Keychain/Keystore,
UI/accessibility, intents/controls/widgets, notifications, voice record/
playback + transcription. Rule: if it touches bytes on the wire or keys,
it lives in core and has cross-platform tests.

## 11. Audit and disclosure plan
- Before public launch: independent audit of (a) protocol design (this
  doc), (b) KMP core + libsignal integration, (c) BLE attack surface
  (crafted frames fuzzing). Publish report + fixes.
- Claims gate: pre-audit = factual narrow claims only (§2.4); post-audit
  = claims table as written; never "military-grade", never "unhackable",
  never SOS/emergency-service language.
- Open-source decision: protocol spec + KMP core open (trust, NIW/PhD
  evidence, community review) vs closed (copying). Recommendation: open
  core + spec, closed UI/brand. Decide before audit so auditors see the
  real tree. Responsible disclosure: security@ address, 90-day policy,
  no bug bounty until revenue exists — say so honestly.

## 12. Open questions / decisions for Koushik
1. PQXDH vs X3DH at libsignal integration (platform support check)?
2. Routing-tag daily rotation in v1 or v1.1 (§5.4)?
3. Open-source core + spec, or fully closed (§11)?
4. Voice codec: Opus everywhere (needs encoder lib) vs AAC iOS / Opus
   Android with transcode-on-receive complexity?
5. Organiser-only membership signing vs any-member-add with organiser
   veto (family politics vs security)?
6. Safety number as words for elderly users — which word list/languages
   first (English/Bengali)?
7. Relay byte/store budgets (§6.5) — tune after field tests, defaults OK?
8. Name: FamilyCircle is working title only — trademark/App Store check
   before branding spend.
