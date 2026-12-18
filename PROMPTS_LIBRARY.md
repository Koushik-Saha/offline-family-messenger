# Prompts Library — Offline Encrypted Family/Emergency Messenger

Copy-paste prompts to build the whole app with any coding agent (Claude Code, Cursor, Codex, etc.), in any codebase. Based on `PROTOCOL_AND_SECURITY.md`, `SECURITY_AUDIT_2026-12-17.md` (findings FC-01…FC-30), `ROADMAP.md`, `CONCEPT.md`, and `docs/decisions/ADR-001…005`.

**Product in one line:** closed circle (≤12) of pre-paired family/crew, QR-paired in person, no server, no central database, no account, no phone number; Bluetooth LE store-and-forward; encrypted text + voice notes + canned check-ins; honest delivery states; iOS first, shared Kotlin Multiplatform core, Android later.

> Naming: "FamilyCircle" is an internal codename only (trademark risk — see Prompt 00). Replace `[APP_NAME]` before branding, store listing, or domain purchase.

---

## Usage guide

1. **Order matters.** Run prompts in numbered order. Each lists dependencies. Do not skip security prompts to build UI first.
2. **Paste the Master Security Prompt (below) first in every session**, then one numbered prompt. One prompt = one session = one commit/PR.
3. **Fill variables** (next section) once, find-replace in each prompt before pasting.
4. **Review every diff yourself.** Reject changes that: add a server/account/analytics/ads SDK, invent custom cryptography, log keys/plaintext, weaken a security rule "for simplicity," or claim "secure/military-grade/unhackable."
5. **Never paste secrets** — no private keys, QR payloads from real devices, tokens, or family data into any agent.
6. **Stop conditions:** stop and rethink if a prompt result (a) requires internet for core messaging, (b) trusts a self-declared identity string, (c) deletes the last copy of a message on an unauthenticated ack, (d) exposes a stable identifier over Bluetooth, or (e) stores plaintext messages/voice/plan on disk.
7. **Acceptance criteria** under each prompt are build criteria for you to verify in the diff/app — this library intentionally contains no testing prompts (separate library).
8. If starting from the existing spike in this repo, tell the agent the repo path; prompts say "adapt paths to this repo" so they also work in a fresh codebase.

## Variables — set once

```
[APP_NAME]        = FamilyCircle (codename only until rename decision)
[REPO_PATH]       = ~/workspace/offline-family-messenger  (or your repo)
[IOS_MIN]         = iOS 18
[ANDROID_MIN_SDK] = 26
[MAX_CIRCLE]      = 12
[BLE_SERVICE_UUID]= <generate once, freeze in protocol spec, never change silently>
[CRYPTO_TARGET]   = libsignal (Signal Protocol) — pending AGPL decision in Prompt 00
[LICENSE_MODEL]   = undecided (open-core AGPL vs permissive alternative) — Prompt 00
```

---

## MASTER SECURITY PROMPT — paste before every numbered prompt

```text
You are a senior security engineer + senior mobile engineer building [APP_NAME],
an offline, end-to-end encrypted family/emergency messenger. Security is the
top priority, above features, speed, and convenience.

NON-NEGOTIABLE ARCHITECTURE
- No server, no central database, no account, no phone number, no analytics,
  no ads SDKs, no third-party APIs. Core messaging works in airplane mode.
- Closed circle only: max [MAX_CIRCLE] members, paired in person by QR.
  No public/stranger messaging, no discovery directory, no username search.
- Transport is Bluetooth LE (GATT) store-and-forward relay between circle
  phones. No MultipeerConnectivity / Wi-Fi Direct (they do not cross
  iPhone<->Android). Local encrypted store only, on each device.
- iOS first (SwiftUI, [IOS_MIN]+), shared Kotlin Multiplatform core for
  protocol/crypto-interfaces/relay logic, Android later (Compose +
  foreground service). Wire format must be platform-neutral and versioned.
- Never invent cryptography. Production target is the Signal Protocol
  (double ratchet) via an audited library ([CRYPTO_TARGET], subject to the
  licence decision). Any interim/spike crypto must be labelled in code and UI
  as NOT production-secure, with the migration path documented.

SECURITY RULES (from pre-build audit FC-01..FC-30 — every change must obey)
1. Sender authentication: every message/check-in/ack is authenticated to a
   circle member's identity key. Reject non-contact senders. A public key
   alone must never be enough to forge a message.
2. Acks never delete the last copy of a message; they only change state.
   Only authenticated acks change state.
3. BLE peer identity is never a self-declared string/fingerprint. A peer
   must prove possession of its identity private key (challenge-response /
   encrypted hello) before receiving any envelope. Hand over envelopes one
   at a time, never the whole outbox/relay queue at once.
4. No stable identifier is ever advertised or readable over BLE. Advertise
   only a rotating ID (HMAC of circle secret + time window, ~15 min).
   Never auto-connect to every advertiser; connect only to recognised
   rotating IDs.
5. Forward secrecy + post-compromise security via double ratchet in
   production. Interim code must state plainly that it has neither.
6. Locked-phone check-ins are asymmetric: "Need help" = one tap, no auth,
   rate-limited. "I'm OK" = Face ID/passcode OR press-and-hold + undo
   window + rate limit, because a false all-clear can stop a search.
   Mark lock-screen-originated check-ins as such to recipients.
7. Encrypted at rest: messages, voice notes, contacts, family plan.
   Keys in iOS Keychain / Android Keystore, AfterFirstUnlock where locked
   send requires it. Exclude sensitive store from cloud backup.
8. Generic notifications: no sender name, no message text on lock screen.
9. Pairing QR expires (~10 min), hidden behind a button, auto-hides;
   scanning shows a confirmation (name + safety words) before trust.
   No silent contact rename/overwrite.
10. All BLE writes/frames/queues have size caps, count caps, timeouts and
    rate limits (DoS + battery). Mark an envelope "seen" only after
    successful authentication/decryption, never before.
11. Replay protection: nonce/ratchet counters + timestamp window + dedup
    cache that cannot be poisoned by unauthenticated junk.
12. Envelope header is authenticated (AAD) except hop count, whose limits
    are documented. Padding to size buckets; metadata discipline: rotating
    IDs, no plaintext routing names, honest statement that member relays
    can map routing tags (do not overclaim sealed sender).
13. Revocation actually works: removing a member rotates circle secret /
    membership epoch; ex-members cannot send, relay, or recognise phones.
14. No secrets/plaintext in logs, crashes, or analytics. No key export.
15. Honest UI copy: delivery states Queued -> Handed to family phone ->
    Delivered -> Seen; never "sent" for queued; "not an emergency service";
    minutes-not-seconds background delivery; satellite/911 for far/urgent.

WORKING RULES
- Adapt file paths to this repo: [REPO_PATH]. Show the plan, then the diff.
- Small, reviewable change for this prompt only. Do not refactor unrelated code.
- If a requirement conflicts with a security rule above, stop and explain
  instead of weakening the rule.
- End with: files changed, security rules touched, known limitations,
  and what the next prompt should do.
```

---

## Prompt 00 — Decisions gate: licence, name, crypto library

**Purpose:** settle decisions that change architecture before code hardens. **When:** first. **Depends on:** nothing. **Security notes:** libsignal is AGPLv3 and Signal states use outside Signal is unsupported; a fully closed-source app cannot simply embed it. FamilyCircle name has trademark risk (family/elder-care app filing) — codename only.

```text
[Paste Master Security Prompt first]

Task: produce a decision document (no app code) at docs/decisions/DECISIONS-GATE.md
in [REPO_PATH] covering, with options, trade-offs, and a recommendation each:
1. Crypto library + licence: libsignal (AGPLv3, unsupported outside Signal)
   under open-core AGPL vs legal advice on structure vs a permissively
   licensed Signal-protocol/Noise alternative. State what each choice forces
   (open-sourcing scope, app-store distribution, future monetisation).
2. App name: [APP_NAME] is codename-only due to trademark risk. Propose a
   rename shortlist (check obvious app-store/trademark collisions, note this
   is not legal advice) and what must change on rename (bundle ID, BLE UUID
   is NOT name-derived, QR payload app tag).
3. Open-source scope: spec+core open / UI+brand closed vs fully closed vs
   fully open, and how it interacts with (1).
4. Safety-number words language(s) first (e.g. English, Bengali), organiser-
   only member-add vs any-member-add, voice codec (Opus everywhere vs
   AAC/Opus split), routing-tag rotation in v1 or v1.1, PQXDH vs X3DH.
End with a one-page "decisions needed from owner" checklist. Do not choose
the licence or name for the owner; recommend and flag risks.
```

**Acceptance:** decision doc exists; no code depends on an unmade licence/name choice; AGPL implication stated plainly.

## Prompt 01 — Monorepo structure

**Purpose:** whole project skeleton, iOS focus, Android-ready. **Depends on:** 00 (can start before final name). **Security notes:** .gitignore secrets; no keys in repo.

```text
[Paste Master Security Prompt first]

Task: create/verify monorepo structure in [REPO_PATH]:
ios/ (SwiftUI app, widget/control extension, shared Swift, project.yml for
XcodeGen), shared/ (Kotlin Multiplatform core, envelope schema, test-vector
folder), android/ (Compose skeleton, manifest with BLE/foreground-service/
notification/mic/camera permissions, README with build order), docs/
(architecture, ADRs, accessibility, threat model), tools/ (project-gen and
tree-check scripts), root README with structure map + how to run iOS now /
Android later, SECURITY.md (responsible disclosure, no "secure" claims
pre-audit), CONTRIBUTING.md, LICENSE-NOTE.md (undecided, per Prompt 00),
.gitignore (Xcode, Gradle, Android, macOS, *.key, .env, secrets).
Label clearly what is working spike vs skeleton. Do not add a backend,
database server, or CI that uploads secrets. Verify every README path exists.
```

**Acceptance:** tree matches README; iOS generates/opens; Android/shared labelled skeleton; no secrets tracked.

## Prompt 02 — Protocol + security spec freeze

**Purpose:** one platform-neutral spec both platforms implement. **Depends on:** 00. **Security notes:** correct sealed-sender overclaim (FC-20); honest claims table.

```text
[Paste Master Security Prompt first]

Task: write/freeze PROTOCOL_AND_SECURITY.md in [REPO_PATH]: product boundary,
threat model (relay phone, nearby scanner, stranger with app, malicious
member, stolen locked/unlocked phone, coercion, shutdown, future key
compromise), non-goals, honest protects/does-not-protect table (explicitly:
member relays CAN map routing tags; relays can drop/delay; metadata/timing
visible; unlocked stolen phone is game over for history on that device),
identity keys, versioned QR payload with expiry + prekeys, safety numbers,
membership epochs + revocation + circle-secret rotation, 2-member social
recovery (history NOT restored), Signal double-ratchet design with prekey
bundles exchanged by QR/BLE (no server), pairwise fan-out for <=[MAX_CIRCLE]
vs sender-keys trade-off, sealed envelope, voice/check-in encryption,
padding buckets, replay/dedup, key storage, BLE GATT UUIDs, rotating-ID
derivation, encrypted hello, binary envelope format, fragmentation,
relay rules (circle-only, hop cap 5, TTL 7 days, byte budgets, check-ins
jump voice queue), nearby scan, versioning/back-compat, background/battery,
metadata discipline, audit plan + claims gate, open questions.
Mark version "frozen v1" with a change-log section; future changes need an ADR.
```

**Acceptance:** spec is implementable without chat context; claims table has no overclaims; UUIDs/format frozen.

## Prompt 03 — Identity + secure key storage (iOS)

**Purpose:** on-device identity, no account. **Depends on:** 02. **Security notes:** FC-12 — no exportable raw key in plaintext files; widget/app keychain sharing verified.

```text
[Paste Master Security Prompt first]

Task (iOS, adapt paths): implement identity generation + storage.
- Generate identity keypair on-device (per spec Prompt 02); private key in
  Keychain with AfterFirstUnlockThisDeviceOnly (locked emergency send must
  work; document the trade-off vs stricter accessibility).
- App + widget/control extension share ONE identity via keychain access
  group + App Group; prove in code/comments there is no second identity.
- No key export, no key in UserDefaults/files/logs/backup. Public key +
  safety-number derivation exposed read-only.
- Handle: first launch, key already exists, Keychain error (fail closed,
  honest error UI, never silently regenerate identity).
- Document Secure Enclave limits for the chosen key type honestly.
Deliverable: IdentityStore + minimal UI showing safety words. No messaging yet.
```

**Acceptance:** one identity across app/widget; locked send path can access key after first unlock; no plaintext key anywhere.

## Prompt 04 — QR pairing + circle membership

**Purpose:** in-person trust establishment. **Depends on:** 03. **Security notes:** FC-08, FC-13, FC-17, FC-24.

```text
[Paste Master Security Prompt first]

Task (iOS): QR pairing + circle management (max [MAX_CIRCLE]).
- Show-QR: behind a button, payload = versioned spec format (identity public
  key, prekey bundle ref, display name, expiry ~10 min, nonce), auto-hide,
  screen-brightness/privacy handling, never always-on-screen.
- Scan-QR: camera permission copy, parse + validate version/expiry, then a
  confirmation screen (name + safety words, large type, VoiceOver) that must
  be explicitly confirmed before trust. No silent add, no silent rename/
  overwrite of an existing contact; duplicate/conflict flow explained.
- Circle secret: do NOT put a long-lived skeleton-key secret in QR (FC-17);
  derive/rotate per spec, membership epoch increments on add/remove.
- Remove member = revocation: rotate circle secret/epoch, reject future
  envelopes from removed identity, UI states history on their phone remains.
- Accessibility: safety-word comparison must be usable by elderly/low-vision
  users (big words, read-aloud), not a hex string (FC-24).
```

**Acceptance:** expired QR rejected; scan≠trust without confirmation; removal revokes; circle cap enforced.

## Prompt 05 — Crypto layer: production target + labelled interim

**Purpose:** authenticated encryption with forward secrecy path. **Depends on:** 00, 02, 03, 04. **Security notes:** FC-01, FC-03, FC-09, FC-19, FC-21 — the heart.

```text
[Paste Master Security Prompt first]

Task: implement the crypto layer behind interfaces (shared core + iOS binding),
adapt paths to [REPO_PATH].
- Interfaces: IdentityStore, RatchetSession (encrypt/decrypt), SealedEnvelope.
- If licence decision (Prompt 00) allows: integrate [CRYPTO_TARGET] double
  ratchet; prekey bundles via QR/BLE, one-time-prekey exhaustion/rollback
  handling without a server (FC-19); session-state storage encrypted;
  envelope header as AAD (FC-09); version fields checked, downgrade rejected.
- If not yet allowed/available: interim sealed-box ONLY with sender signature
  inside the box, receiver verifies signature + circle membership + replay
  window, and code+UI banners: "spike crypto — no forward secrecy, do not
  rely for sensitive content", plus written migration plan to ratchet
  keeping BLE UUIDs/envelope header stable.
- Pairwise fan-out for group/check-in messages (one envelope per recipient).
- Padding to size buckets before encryption; constant-shape check-ins.
- Never log plaintext/keys; zero sensitive buffers where the platform allows.
State clearly in your summary which mode you implemented and its limits.
```

**Acceptance:** forged/non-contact envelopes rejected; replay rejected; interim mode labelled everywhere; no custom crypto primitives.

## Prompt 06 — Envelope + wire format

**Purpose:** identical bytes iPhone↔Android. **Depends on:** 02, 05. **Security notes:** FC-09, FC-10, FC-25, FC-26.

```text
[Paste Master Security Prompt first]

Task: implement envelope encode/decode exactly per frozen spec (Prompt 02) in
shared core + iOS: version, type (checkin/text/voice/ack/seen/hello),
envelope ID, routing tag, hop count, created-at, TTL, ciphertext; header
authenticated as AAD except hop count (document why + limits); strict
parsing (reject unknown version/type, oversize, malformed lengths — no
crashes, no partial trust); JSON schema in shared/ kept in sync; deterministic
example envelopes documented as illustrative until ratchet vectors replace them.
No plaintext sender/recipient names in header. Schema/spec/code drift = bug:
update all three in this change or flag it.
```

**Acceptance:** malformed/unknown-version envelopes rejected safely; iOS and shared definitions match spec byte-for-byte.

## Prompt 07 — BLE transport (iOS) with challenge-response hello

**Purpose:** move envelopes without impersonation/blackhole. **Depends on:** 04, 05, 06. **Security notes:** FC-02, FC-04, FC-07.

```text
[Paste Master Security Prompt first]

Task (iOS CoreBluetooth, central+peripheral): BLE transport per spec.
- Advertise ONLY rotating ID (Prompt 08); no stable fingerprint in
  advertisement or any readable characteristic.
- Encrypted hello / challenge-response: peer proves identity-key possession
  (sign fresh nonce / ratchet hello) before any envelope handover; failure =
  stranger, disconnect, no data, rate-limited retries.
- Connect only to recognised rotating IDs; never auto-connect to all
  advertisers. One envelope at a time with authenticated ack per envelope;
  never dump whole outbox/relay queue to a newly met peer.
- GATT writes: auth required for envelope characteristic, frame size/count
  caps, reassembly caps + timeout, per-peer rate limits, queue caps,
  battery-aware duty cycling (FC-07).
- Fragmentation/reassembly for voice-size envelopes with strict bounds.
- Background modes bluetooth-central/peripheral + state restoration;
  force-quit reality documented in code comments + UI copy.
```

**Acceptance:** impersonator without private key receives nothing; flood writes capped; no stable ID observable.

## Prompt 08 — Nearby scan + rotating IDs + presence privacy

**Purpose:** "who of my circle is near" without tracking. **Depends on:** 04, 07. **Security notes:** FC-04, FC-14.

```text
[Paste Master Security Prompt first]

Task: nearby scan feature. Rotating ID = HMAC(circle secret, time window)
truncated per spec, rotates ~15 min, unlinkable across windows to strangers.
UI shows only circle members: name, proximity bucket (Very close/Nearby/Far
from RSSI, labelled rough), last-seen time. Strangers counted anonymously
at most, never identified; generic Bluetooth devices never counted.
Presence privacy (FC-14): per-member visibility toggle, no location history
stored, no "last seen" export, coercive-control risk noted in UI copy;
scanning duty-cycled for battery; background scan limits stated honestly.
Delivery hook: when a recognised member appears, trigger outbox flush
(Prompt 09) — scan is the delivery engine, not a people-radar.
```

**Acceptance:** stranger cannot track a phone across rotations; only circle shown; no location history persisted.

## Prompt 09 — Outbox, relay, dedup, delivery states

**Purpose:** store-and-forward that cannot fake delivery. **Depends on:** 05, 06, 07. **Security notes:** FC-01, FC-07, FC-09.

```text
[Paste Master Security Prompt first]

Task: encrypted outbox + relay engine (shared logic, iOS storage).
- States: Queued -> Handed to family phone -> Delivered -> Seen, plus
  Expired. "Handed" wording honest (relay receipt != recipient delivery).
- Ack/seen envelopes authenticated (Prompt 05); ack changes state only,
  NEVER deletes last copy; retention until TTL/seen+expiry policy in spec.
- Relay rules: circle-only, hop cap 5, TTL 7 days, byte budgets, check-ins
  prioritised over voice, dedup cache marked seen ONLY after successful
  auth/decrypt, cache cannot be poisoned by junk, replay after eviction
  still rejected by ratchet/nonce window.
- Queue caps + backpressure; a spoofed flood cannot fill relay queue or
  drain battery. App Group store access serialised (no races/silent loss,
  FC-16): atomic writes, corruption handling fails honest, not silent.
```

**Acceptance:** forged ack cannot delete/advance a message; junk flood capped; states never overclaim.

## Prompt 10 — Check-ins + text UI (accessibility-first)

**Purpose:** usable by elderly/blind/stressed users. **Depends on:** 04, 09. **Security notes:** FC-05, FC-14, FC-24.

```text
[Paste Master Security Prompt first]

Task (iOS SwiftUI): home + conversation UI.
- Giant check-in buttons: I'm OK / Need help / Need medicine / Meet at plan
  point + custom text; VoiceOver labels, Dynamic Type, high contrast,
  one-hand reach, works with tremor (large targets, no tiny gestures).
- Every message shows honest delivery state + time; queued is visibly queued.
- Honest banner: not an emergency service, background delivery minutes not
  seconds, use 911/satellite for far/urgent, don't force-quit the app.
- No read-receipt pressure features, no typing indicators, no online status
  beyond nearby scan (Prompt 08) — presence is a safety surface (FC-14).
- Drill-mode entry point (Prompt 15) visually distinct from real check-ins.
```

**Acceptance:** check-in sendable in ≤2 taps unlocked; states honest; VoiceOver complete.

## Prompt 11 — Voice notes, encrypted end-to-end

**Purpose:** voice for users who cannot type. **Depends on:** 05, 09, 10. **Security notes:** FC-15, FC-06.

```text
[Paste Master Security Prompt first]

Task: voice notes (≤30s) iOS first, format shared with Android.
- Record with clear indicator + mic permission copy; compress (codec per
  Prompt 00 decision); encrypt as file envelope with same authenticated
  envelope path as text; padding buckets; queue via outbox/relay.
- Plaintext temp recording deleted immediately after encryption; received
  voice stored encrypted at rest, decrypted only in memory/temp with
  protection for playback, then removed (FC-15/FC-06).
- Receive caps: size, duration, count, decode-failure handling; malformed
  audio cannot crash or exhaust storage. No transcription, no cloud speech.
- Playback UI accessible (big play, speed, VoiceOver); sender/state shown.
```

**Acceptance:** no plaintext voice file persists; oversize/malformed voice rejected safely.

## Prompt 12 — Background send: Control, Siri, widget, Action button

**Purpose:** send when app not open / phone locked. **Depends on:** 03, 09, 10. **Security notes:** FC-05 is the whole point; widget buttons inactive on locked phone — use iOS 18 Controls.

```text
[Paste Master Security Prompt first]

Task (iOS 18): emergency send without opening the app.
- Control (Lock Screen/Control Center/Action button) + Siri App Intent +
  Home Screen widget. Intent only writes to shared encrypted outbox;
  app process owns BLE + state restoration and flushes when circle in range.
- Asymmetric protection (FC-05): "Need help" one tap no auth + rate limit;
  "I'm OK" requires authentication OR press-and-hold + undo window + rate
  limit. Recipients see "sent from lock screen" marker. Log locally.
- Keys AfterFirstUnlock so locked send works after first unlock; behaviour
  locked-since-reboot explained in UI (send queues, key unavailable until
  first unlock — never silently fail).
- Force-quit kills BLE relaunch: Control/Siri tap is the recovery path;
  onboarding/drill teaches "don't swipe the app away".
- Verify app/widget share one identity + one outbox (no split-brain).
```

**Acceptance:** locked "Need help" queues+sends in range; locked "I'm OK" cannot be one accidental/stranger tap; no silent failures.

## Prompt 13 — Notifications without leaks

**Purpose:** alert without exposing content. **Depends on:** 09. **Security notes:** FC-11.

```text
[Paste Master Security Prompt first]

Task: local notifications on receive (no push server exists). Generic body
only ("[APP_NAME] message" / "Family check-in received"), no sender name,
no text, no check-in kind on lock screen; details only after unlock in app.
Notification permission flow with honest explanation; badge counts without
content; critical-alert entitlement NOT assumed — document if requested.
Spoofed envelopes must never trigger notifications (auth before alert).
```

**Acceptance:** lock screen reveals no sender/content; unauthenticated junk never notifies.

## Prompt 14 — Encrypted storage + backup exclusion

**Purpose:** stolen/lost phone ≠ readable history. **Depends on:** 03, 09, 11. **Security notes:** FC-06, FC-12, FC-13, FC-16.

```text
[Paste Master Security Prompt first]

Task: encrypted-at-rest store for messages, voice, contacts, family plan.
- Store encryption key wrapped by Keychain (iOS) / Keystore (Android later);
  SQLCipher or CryptoKit-wrapped file key — justify choice, no homebrew.
- File protection class chosen per data type with locked-send trade-off
  documented; sensitive store excluded from iCloud/iTunes backup;
  allowBackup=false equivalent on Android later.
- Atomic writes, migration versioning, corruption = honest error + recovery
  options, never silent wipe. Auto-delete/retention option per spec.
- Removed-member history handling + "delete my data" that actually deletes
  keys + store. Key loss = history loss stated plainly in UI.
```

**Acceptance:** no plaintext JSON/.m4a history on disk; backup contains no message store; delete actually deletes.

## Prompt 15 — Family plan card + drill mode

**Purpose:** preparedness, the differentiator. **Depends on:** 10, 12. **Security notes:** plan contains meeting points — encrypt (FC-06); drill must not send real check-in (FC-30).

```text
[Paste Master Security Prompt first]

Task: family plan card + drill mode.
- Plan card: meeting points, out-of-area contact, medical notes (optional,
  clearly sensitive), stored encrypted (Prompt 14), printable/shareable
  only by explicit user action with warning.
- Drill mode: guided airplane-mode practice (lock phone, send from Control,
  walk apart/together, watch states), timer, clearly labelled DRILL in UI
  and in any envelope it creates — a drill "I'm OK" must never look real
  to family. Teaches: don't force-quit, Bluetooth on, charge phones.
- Onboarding checklist for organiser + member (elderly-friendly wording).
```

**Acceptance:** drill envelopes unmistakably drill; plan encrypted; no accidental real check-in from drill.

## Prompt 16 — Extract shared KMP core

**Purpose:** one brain, two platforms. **Depends on:** 02, 05, 06, 09 (iOS proven). **Security notes:** FC-26 drift.

```text
[Paste Master Security Prompt first]

Task: extract platform-neutral logic into shared/ Kotlin Multiplatform core:
models, envelope encode/decode, rotating-ID derivation, padding, dedup,
relay decisions, outbox state machine, crypto interfaces (no crypto
implementation in common code beyond spec'd HMAC/padding). iOS consumes via
framework, Android via AAR; Swift/Kotlin shells keep UI + BLE + key storage.
Spec/schema/core/iOS definitions must match; add a drift-check note/script.
No platform APIs in commonMain. Behaviour identical: same envelope in,
same relay/state decision out, on both platforms.
```

**Acceptance:** iOS app runs on shared core without behaviour change; no duplicated protocol logic left in shells.

## Prompt 17 — Android BLE + foreground-service relay

**Purpose:** Android as always-on family relay. **Depends on:** 16. **Security notes:** FC-22 — same FC-05/FC-02/FC-04 rules, Android permissions.

```text
[Paste Master Security Prompt first]

Task (Android, Compose, minSdk [ANDROID_MIN_SDK]): BLE central+peripheral
(BluetoothLeScanner/Advertiser, GATT server) implementing the identical
spec: rotating IDs only, challenge-response hello before handover, one
envelope at a time, caps/rate limits, fragmentation. Foreground service
for relay with honest persistent notification (generic text), battery/
Doze behaviour documented, BLUETOOTH_SCAN (neverForLocation) / CONNECT /
ADVERTISE runtime permission flows with plain-language rationale.
Keys in Android Keystore, locked-send accessibility trade-off documented,
allowBackup=false, lock-screen shortcuts get the same asymmetric
"I'm OK" protection as iOS. Interop: envelopes with iOS byte-identical.
```

**Acceptance:** iPhone↔Android check-in/text/voice relay works; no stable ID; foreground service honest + stoppable.

## Prompt 18 — Android UI parity + accessibility

**Purpose:** same product, not a port afterthought. **Depends on:** 17. **Security notes:** FC-14, FC-24, generic notifications.

```text
[Paste Master Security Prompt first]

Task: Android Compose UI parity with iOS: QR pairing with confirmation +
safety words, giant check-ins, honest states/banner, nearby scan with
presence toggles, voice notes, family plan, drill mode, generic
notifications, TalkBack + large-text + high-contrast throughout.
No feature that exists only on Android may weaken security rules
(e.g. no Android-only export/share of plaintext history).
```

**Acceptance:** feature/security parity checklist vs iOS, gaps listed honestly.

## Prompt 19 — Hardening pass (audit re-check)

**Purpose:** prove FC-01…FC-30 are closed or consciously accepted. **Depends on:** 05–18 as applicable. **Security notes:** this is the gate before family reliance.

```text
[Paste Master Security Prompt first]

Task: hardening review of the current codebase against audit findings
FC-01..FC-30 (SECURITY_AUDIT_2026-12-17.md). For each finding: status
(fixed / partially / open / accepted-risk), evidence (file/function),
remaining exploit path in plain language, and the smallest fix if open.
Specifically re-check: sender auth, ack deletion, BLE impersonation,
stable IDs/auto-connect, locked check-ins, plaintext at rest, GATT caps,
QR expiry, header AAD, metadata overclaims, notification leaks, key
storage/widget identity, revocation, presence surveillance, voice temp
files, App Group races, circle-secret handling, recovery abuse, prekey
exhaustion, sealed-sender wording, libsignal licence/bindings, Android
gaps, platform/compliance traps, safety-number usability, version
downgrade, spec/code drift, key-loss/update story, legal framing.
Fix only the items I approve in this session; list the rest as a
prioritised backlog. Update claims wording wherever code < spec.
Verdict required: family test / public beta / "secure" marketing — GO or
NO-GO each, with reasons. No marketing language.
```

**Acceptance:** every FC finding dispositioned with evidence; GO/NO-GO verdicts explicit.

## Prompt 20 — Beta + release prep (claims, privacy, store)

**Purpose:** ship honestly. **Depends on:** 00 (name/licence), 19 GO for beta. **Security notes:** FC-23, FC-29.

```text
[Paste Master Security Prompt first]

Task: beta/release preparation, no feature code.
- Claims wording: exactly what it protects / does not protect (from spec
  honest table); banned words list (unhackable, military-grade, anonymous,
  guaranteed delivery, emergency service). Store listing + onboarding copy
  in plain language, accessibility statement.
- Privacy policy: no server/no account/no analytics means say what is NOT
  collected, what stays on device, BLE rotating IDs, backup exclusion,
  deletion. Crypto export/compliance + App Store/Play declarations flagged
  for owner/legal review (not legal advice).
- Beta plan: organiser family pack, members free (per roadmap), feedback
  channel that does not collect message content, crash reporting without
  plaintext/keys or none.
- Independent audit: scope, what to hand auditors (spec, core, crypto
  integration), claims gate — no "secure" marketing before audit.
- Rename execution checklist if [APP_NAME] changed (bundle ID, store,
  domain, QR app tag, BLE UUID unchanged).
```

**Acceptance:** no overclaim in any public copy; privacy policy matches actual data flows; audit gate respected.

## Prompt 21 — Optional future: open/discovery mode (DO NOT BUILD BY DEFAULT)

**Purpose:** record the risk decision if "message anybody" beyond circle is ever wanted. **Depends on:** 19, 20, explicit owner decision. **Security notes:** public stranger mesh = spam, tracking, impersonation, moderation, legal exposure; audit + research ranked it last/avoid.

```text
[Paste Master Security Prompt first]

Task: decision document ONLY (no code) on optional open/discovery mode
(messaging people outside the paired circle). Analyse: stranger spam/abuse,
impersonation without in-person QR trust, BLE tracking, relay abuse/battery,
content moderation impossibility with E2EE + no server, legal/safety duties,
impact on family product trust and app-store review. Compare: stay closed
(recommended default) vs invite-link circles vs public mesh. If owner still
chooses open mode, define hard boundaries (separate identity, separate
rotating IDs, rate limits, block/report, never mix with family circle keys).
Default recommendation must be: do not build; closed circle is the product.
```

**Acceptance:** risks documented; no public-messaging code written without explicit owner override.

---

## Build order summary

00 decisions → 01 monorepo → 02 spec freeze → 03 identity → 04 pairing → 05 crypto → 06 envelope → 07 BLE iOS → 08 nearby scan → 09 outbox/relay → 10 check-in/text UI → 11 voice → 12 background/Control/Siri → 13 notifications → 14 encrypted storage → 15 plan/drill → 16 KMP core → 17 Android BLE/service → 18 Android UI → 19 hardening gate → 20 beta/release → 21 open-mode decision (default: don't).

**Family-test gate:** Prompts 03–15 done + Prompt 19 verdict GO for family test. **Beta gate:** + 16–18 (if Android in beta) + 19 GO for beta. **"Secure" marketing gate:** independent audit (Prompt 20), never before.
