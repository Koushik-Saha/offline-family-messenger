# FamilyCircle — Roadmap

Sequenced plan, Dec 2026. Solo developer, iOS-first, both platforms
eventually, shared protocol from day one (`PROTOCOL_AND_SECURITY.md`).
Ranges assume part-time alongside job search; double them if job lands
and this becomes evenings-only. No phase starts until the previous
phase's exit criteria pass — especially Phase 0.

## Status Dec 18, 2026
Audit must-fixes + iOS prompts 03–15 implemented in code (CHANGELOG.md),
not compiled/device-tested. Name = codename only, licence/libsignal
decision still open (Prompt 00 gate). Next: DEVICE_TEST_CHECKLIST.md.

## Phase 0 — iOS spike proof (1–2 weeks)
Goal: prove pocketed background delivery on real iPhones, or pivot early.
- Get spike building on Mac (Xcode + XcodeGen, free Apple ID signing),
  run on iPhone 15 Pro + second iPhone, QR-pair both ways.
- Run the 5 spike tests (README / Drill tab): range 25/50 m indoor +
  50 m outdoor; pocketed/locked background delivery median; force-quit
  then Control tap; locked-since-reboot send; voice-note queue + relay.
- Log every delivery time; battery drain over 24 h background.
**Exit / kill criteria:** pocketed median delivery >15 min, or
force-quit-then-tap cannot queue+send ⇒ pivot positioning to scheduled
check-in windows / foreground crew use, or stop. Do not build Android
or production crypto on a failed spike.
Dependencies: second iPhone, Xcode install. Risk: 8 GB Mac build times.

## Phase 1 — Protocol freeze + validation (2–3 weeks, overlaps Phase 0)
- Freeze `PROTOCOL_AND_SECURITY.md` v1.0: resolve §12 decisions 1–6,
  generate real cross-platform test vectors from a reference codec.
- Interview 10 organisers (adult children of elderly parents, carers,
  hiking/scout leaders): would they set this up before a disaster?
  Would they pay ≥$15 one-time family pack?
- Landing page + waitlist (preparedness angle, honest promise copy).
**Exit:** spec frozen; ≥5/10 organisers say yes to setup + pay, or
reposition. Kill if nobody will pre-install — cold-start is the risk.

## Phase 2 — KMP shared core + production crypto (4–6 weeks)
- Kotlin Multiplatform core: envelope codec, hello, relay/dedup/queue,
  membership epochs, padding — with test vectors from Phase 1.
- libsignal integration (X3DH/PQXDH decision), sealed sender, prekey
  exchange via QR/BLE, migration off spike CryptoBox (§9 of spec).
- iOS shell rewired to core; encrypted store; Keychain AfterFirstUnlock.
**Exit:** two iPhones exchange ratchet-encrypted text/voice via relay,
replay/tamper tests pass, spike banner removed only for internal builds.

## Phase 3 — Android app (4–6 weeks)
- Compose shell on same KMP core: BLE central/peripheral, foreground
  service, Keystore, lock-screen shortcuts/widget, OEM battery guidance.
- Cross-platform test matrix: iPhone↔Android direct, relay via Android,
  mixed circle of 4+, epoch/revocation propagation.
**Exit:** mixed family circle works end-to-end offline; Android phone
demonstrated as always-on relay. This unlocks the real TAM — mixed
families are the norm.

## Phase 4 — Accessibility + family field testing (3–4 weeks)
- Test with elderly and blind/low-vision users (recruit via community/
  carer groups; compensate participants): VoiceOver-first flows, giant
  buttons, canned pictogram check-ins, voice-first compose, safety
  numbers as words, drill mode completion without help.
- Localisation of canned phrases: English + Bengali first (founder
  advantage), phrase-set architecture for more.
- Family plan card (printable), satellite handoff UX for far contacts.
**Exit:** a 70-year-old tester completes pairing + drill + I'm OK send
unaided; accessibility audit checklist passes. This phase is the
differentiation — do not compress it.

## Phase 5 — Beta (3–4 weeks)
- TestFlight (needs Apple Developer Program $99/yr — first spend, only
  now) + Google Play closed track ($25 one-time).
- 20–50 real families/crews; drill completion rate, delivery latency
  distribution, battery reports, crash/ANR, support burden measured.
- App Store review prep: background-mode justification, "not an
  emergency service" copy, privacy label = no data collected.
**Exit:** ≥70% of beta circles complete a drill; median pocketed
delivery within promise; no severity-1 crypto/relay bugs open.

## Phase 6 — Audit + launch (4–8 weeks, audit queue dependent)
- Independent audit per spec §11 (design + core + BLE fuzzing), publish
  report, fix findings, re-test.
- Monetisation: organiser one-time family pack (StoreKit / Play Billing),
  members free, free tier circle ≤4. No ads, no analytics, no server
  costs — margin is structural. Price test $14.99–24.99.
- Launch seasonal: hurricane/wildfire preparedness, not crisis chasing.
**Exit:** audit published; claims gate (§11) satisfied; paid pack live.

## Later / v2 candidates (only after launch evidence)
Wi-Fi Aware/LAN foreground burst for photos, LoRa companion mode,
venue/crew staff-ops edition, on-device voice transcription + translation,
check-in windows scheduling, Apple Watch companion.

## Risks (ranked)
1. iOS background delivery too slow/unreliable — Phase 0 kill gate.
2. Cold-start: nobody installs before disaster — Phase 1 validation,
   preparedness positioning, drill as onboarding.
3. Apple satellite + bitchat/OSHI copying family UX — accessibility +
   honesty + audit are the moat, speed matters.
4. Mixed-platform families before Android ships — protocol-ready day
   one, Android Phase 3, don't market to mixed families before then.
5. Safety liability — explicit not-an-emergency-service everywhere.
6. Solo bandwidth vs job search/PhD/NIW — phases are gated so pausing
   at any exit leaves a coherent artifact, not a half-app.

## NIW / PhD evidence angle (brief)
This project is on-identity: trustworthy systems for high-stakes domains,
accessibility-first. Evidence artefacts to collect as you go: published
protocol spec + threat model, open-source core (if decided), audit report,
accessibility user-study results, adoption metrics, a workshop/paper
write-up (e.g. offline family communication, usable security for elderly
users). Log dates/metrics contemporaneously — evidence reconstructed
later is weaker. Do not let evidence-chasing distort product decisions;
the honest-claims discipline is itself the story.
