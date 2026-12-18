# FamilyCircle — offline family emergency messenger

Closed, QR-paired family circle (≤12). No internet, no server, no account,
no phone number. Encrypted check-ins, text, and voice notes queue on the
phone and deliver over Bluetooth when a family phone is in range, relayed
sealed through other circle phones if needed.

> **Spike / pre-audit. Not production security software, not an emergency
> service.** Do not claim "secure" until libsignal production crypto ships
> and an independent audit completes (SECURITY.md,
> PROTOCOL_AND_SECURITY.md §11). For far away: satellite / emergency services.

## Structure

```
offline-family-messenger/
├── README.md                  this file
├── CONCEPT.md                 positioning, features, NOT-build list
├── PROTOCOL_AND_SECURITY.md   canonical shared protocol + security spec
├── ROADMAP.md                 gated phases, kill criteria
├── SECURITY.md / CONTRIBUTING.md / LICENSE-NOTE.md (license undecided)
├── ios/                       WORKING SPIKE (SwiftUI) — build this now
│   ├── project.yml            XcodeGen: app + widget/control + tests
│   ├── App/  Shared/  Widget/  Tests/
│   └── README.md              run steps, 5 spike tests, limitations
├── shared/                    KMP core aligned to wire v2 + schema
├── android/                   Android skeleton aligned (Phase 3)
├── docs/                      architecture (Mermaid), ADRs 001–005,
│                              spike tests, accessibility, threat model
└── tools/                     generate-ios-project.sh, run-kmp-tests.sh,
                               check-tree.sh
```

Status honesty (Dec 18, 2026 build): `ios/` has the audit must-fixes +
prompts 03–15 implemented in code (signed envelopes, authenticated BLE
hello, no fingerprint on air, asymmetric check-ins, encrypted-at-rest
store) — see CHANGELOG.md. It has NOT been compiled (no Xcode on the
build machine) or device-tested; DEVICE_TEST_CHECKLIST.md is the exact
next step. `shared/` KMP core and `android/` skeleton are aligned to
wire v2, not full implementations. FamilyCircle is a CODENAME only;
interim crypto is NOT production; libsignal is gated on the licence
decision; beta/"secure" claims remain NO-GO until libsignal + audit.

## Run iOS now (free Apple ID)
```sh
cd ios
brew install xcodegen   # once
xcodegen generate
open FamilyCircle.xcodeproj
```
Then follow ios/README.md: Personal Team signing on both targets, run on
iPhone 15 Pro, trust profile, repeat on second iPhone, pair by QR, run the
5 spike tests (docs/testing/spike-tests.md). Kill rule: pocketed median
delivery >15 min ⇒ pivot/stop.

## Android later
Per ROADMAP Phase 2–3: extract KMP shared core (envelope codec, relay/
dedup/queue, libsignal sessions), then Android Compose shell + BLE +
foreground-service relay (best always-on relay in a mixed family). Design
inputs: PROTOCOL_AND_SECURITY.md §6–§7, §10; docs/decisions/ADR-005.

## Decisions
docs/decisions/: BLE only · libsignal · pairwise fan-out ≤12 · no server ·
KMP shared core. Open questions: PROTOCOL_AND_SECURITY.md §12.
