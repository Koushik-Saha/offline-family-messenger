# Changelog

## Dec 18, 2026 — audit must-fix build (codename, interim crypto)

Owner said "Build it" with no name/licence answers, so defaults applied:
**FamilyCircle = codename only** (rename before branding/store/domain),
**interim sealed-box + Ed25519 sender signatures, labelled NOT
production**, libsignal behind the CryptoBox interface pending the
AGPL/licence decision (Prompt 00 gate — not embedded, no licence chosen).

### Security fixes (SECURITY_AUDIT_2026-12-17.md)
- FC-01 sender authentication: Ed25519 identity signing key; every
  envelope signed over header+ciphertext; sender must be a non-blocked
  circle member with valid signature before decrypt/relay/ack; replay
  via seen-cache + payload/envelope binding + timestamp window.
  Acks/seen are signed and **never delete the sender's last copy**
  (kept until TTL).
- FC-02 BLE impersonation: mutual challenge-response hello (pairwise-DH
  HMAC proofs over fresh nonces, padded to 12) before any envelope;
  envelopes handed over **one at a time**, next after transport ack.
- FC-04 tracking: stable fingerprint removed from advertising and all
  readable characteristics (nothing is readable); rotating HMAC IDs
  per pair; unknown advertisers probed ≤1/min each, max 2 concurrent,
  disconnect+backoff on hello failure; only authenticated peers listed.
- FC-05 locked-phone check-ins: Need help one tap/no auth; I'm OK via
  intent requires Face ID/passcode, in-app requires confirmation +
  undo window; rate limits (I'm OK 5 min, others 60 s); origin tag
  ("from Lock Screen" etc.) shown to recipients.
- FC-06 at rest: store files + voice notes ChaChaPoly-encrypted with
  Keychain-held key, backup-excluded, until-first-unlock protection;
  legacy plaintext migrated then overwritten.
- FC-07 DoS: frame/chunk/assembled/queue/record caps, per-peer write
  and hello rate limits, max concurrent transfers; mark-seen only
  after signature verification/decrypt.
- FC-08 pairing: QR v2 expires in 10 min, behind a button, auto-hides
  in 60 s, confirm-after-scan with safety number, no silent rename,
  unknown/old versions rejected.
- FC-11 notifications: generic title/body, no sender or content.
- FC-13 revocation: removal blocklists the member on this phone
  (future hello/envelopes rejected); limits stated in UI/README.
- FC-15 voice: plaintext temp deleted after recording and after
  playback; receive size caps.
- FC-20 spec: sealed-sender claim corrected — member relays can map
  routing tags/fingerprints; hiding holds vs strangers only.
- FC-27 tests: tamper test now flips ciphertext/tag byte; forged-sender
  and QR-expiry tests added. (Not run — no Xcode on build machine.)

### Features completed (prompts 03–15)
Identity (agreement+signing keys, Keychain), QR pairing/revocation,
envelope wire v2, BLE transport + authenticated hello, nearby scan
(authenticated only + aggregate unknown count), outbox/relay/dedup with
honest states, accessibility check-in/text UI, voice notes, background
Control/Siri/widget, generic notifications, encrypted storage, family
plan + drill mode, honest banners.

### Shared / Android
KMP core models/relay/crypto interfaces aligned to wire v2 + signatures;
envelope schema updated; Android skeleton manifest/UI notes aligned
(asymmetric check-ins, hello, caps, Keystore). Android is still a
skeleton — build after iOS device tests pass.

### Known limitations / remaining gates
- **Not compiled**: no Xcode/Swift toolchain on the build VM. First Mac
  build may surface small Swift/AppIntents API nits — send errors back.
- No forward secrecy/post-compromise security until libsignal
  (licence decision first) + independent audit. Family test only after
  device checklist passes; public beta / "secure" claims still NO-GO.
- Widget/control keychain sharing must be verified on device (FC-12):
  locked Control send must arrive as the same sender identity.
- iOS background BLE throttling, force-quit, range limits unchanged.
- Name/trademark and licence decisions still the owner's.
