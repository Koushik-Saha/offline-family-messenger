# Concept — Family Circle (working name)

## Positioning

**Circle check-in when networks fail.** A closed, pre-paired family/crew
check-in app: voice-first, accessibility-first, no strangers, no accounts,
no server, honest delivery states.

Everyone else builds for activists/protests (Briar — Android-only, now in
maintenance mode; bitchat — public mesh, launch security flaws; Bridgefy —
login/ads, encryption broken twice; Berty — unaudited; Meshtastic — needs
LoRa hardware). Nobody builds for a family in a blackout, earthquake, or
festival with a grandparent who can't type. That is the gap.

Charge the organiser one-time (family pack), members free. No ads, no
analytics SDKs, no server to run.

## Features (MVP)

- Circle ≤12, paired in person by QR (public key + safety number).
  No account, no phone number, no server.
- Canned check-ins: I'm OK / Need help / Need medicine / Meet at plan
  point / custom text. Short text. Voice notes ≤30 s (spike) / ≤60 s (MVP)
  with on-device transcription later so recipients can read or listen.
- **Nearby family scan:** shows only pre-paired circle phones advertising
  the app's Bluetooth service — name, rough proximity (Very close / Nearby /
  Far from RSSI), last-seen time. Rotating anonymous IDs. Strangers with
  the app are counted anonymously and ignored; generic Bluetooth devices
  are never counted (phones don't broadcast "Bluetooth is on" anyway).
- Store-and-forward relay through circle phones only, sealed envelopes,
  hop cap ~5, TTL 7 days.
- Honest states everywhere: Queued → Handed to family phone → Delivered →
  Seen. Never "sent" for queued. "Move closer" when signal is far.
- Emergency send without opening the app: iOS 18 Control (Lock Screen /
  Control Center / Action button) + Siri intent + Home Screen widget.
  Lock Screen *widget* buttons are inactive while locked — not the path.
- Background Bluetooth with state restoration; local notification on receive.
- Family plan card (meeting points, out-of-town contact, check-in times),
  stored on-device, printable later.
- Drill mode: guided airplane-mode practice with pass/fail timing.
  Onboarding *is* the drill; must be installed before the disaster.
- Accessibility headline: VoiceOver-first, Dynamic Type to accessibility
  sizes, high contrast, haptics, giant one-tap buttons, Switch Control.
- Satellite handoff UX: far contact + no network → guide to iPhone
  satellite Messages/SOS. Nobody builds this handoff well.
- Social recovery (production): new phone re-admitted by 2 members
  scanning QR; old device revoked; history not restored (say so plainly).
- Battery honesty: adaptive scan duty cycle, relay budget, in-app
  battery-impact meter from real testing.

## Encryption design

- Keys generated on-device, Keychain/Secure Enclave, never leave the phone.
  `AfterFirstUnlockThisDeviceOnly` so locked emergency sends can encrypt.
- QR pairing in person is the trust root; safety-number comparison kills
  impersonation (the #1 mesh attack; Bridgefy died here).
- Spike: per-envelope ephemeral X25519 + HKDF + ChaChaPoly sealed box,
  padded to size buckets. Text and voice notes use the same envelope;
  voice = encrypted AAC file inside the payload. No live calls (mesh
  bandwidth/delay), voice notes only.
- Relays see only routing fields + ciphertext. They cannot read or forge
  (tampering breaks the auth tag). They *can* see a message passed, when,
  roughly how big, and can drop/delay it — mitigated by delivery receipts,
  multiple paths, honest states. Metadata/location presence is not hidden.
- **Production must replace spike crypto** with audited Signal Protocol
  (double ratchet: per-message keys, forward secrecy, post-compromise
  security) or Noise XX, encrypted BLE hello, sealed-sender style metadata
  minimisation, published threat model, independent audit before any
  "secure" marketing claim.

## Deliberately NOT building

Public mesh/discovery, strangers, geohash channels, Nostr/Tor/internet
relay, live calls/video, photo/file transfer (v2 foreground burst),
LoRa hardware support, activist/protest positioning, SOS-to-emergency-
services claims, custom cryptography, ads/analytics, accounts/phone numbers.

Android ships after iOS retention is proven, on the same BLE wire protocol
(BLE GATT is the only universal transport; MultipeerConnectivity is
Apple-only, foreground-only, deprecated — do not build on it).

## Honest promise

"Tap once, even locked. We queue it encrypted and deliver when a family
phone is in Bluetooth range — usually minutes, not seconds. If Bluetooth
is off, the phone is dead, or the app was swiped away and never tapped
again, nothing can send. For far away, we guide you to iPhone satellite.
This is not an emergency service."
