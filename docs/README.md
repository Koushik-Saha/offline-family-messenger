# FamilyCircle — Documentation

Closed, QR-paired family circle (≤12 members), BLE-only, no server, no
account, no phone number. Encrypted check-ins, short text, and voice notes
queue on the phone and deliver over Bluetooth when a circle phone is in
range, relayed sealed through other circle phones if needed.

> **Status: design + iOS spike. Not production security software, not
> audited, not an emergency service.** Do not describe FamilyCircle as
> "secure" until production libsignal crypto ships and the independent
> audit in [`../PROTOCOL_AND_SECURITY.md`](../PROTOCOL_AND_SECURITY.md) §11
> is done. Pre-audit language is narrow and factual: "encrypted, no
> server, paired in person."

## Start here

| Document | What it covers |
|---|---|
| [`../CONCEPT.md`](../CONCEPT.md) | Positioning, MVP features, deliberately-not-building list, honest promise |
| [`../PROTOCOL_AND_SECURITY.md`](../PROTOCOL_AND_SECURITY.md) | Authoritative protocol & security spec: threat model (§2), identity/pairing (§3), crypto (§5), BLE wire protocol (§6), migration (§9), audit gate (§11) |
| [`../ROADMAP.md`](../ROADMAP.md) | Phased plan Phase 0 (iOS spike) → Phase 6 (audit + launch), exit/kill criteria per phase |
| [`../ios/README.md`](../ios/README.md) | iOS spike: how to build/run on a real iPhone, the 5 spike tests, known limitations |

## This folder

| Document | What it covers |
|---|---|
| [`architecture.md`](architecture.md) | System diagram (iOS shell, Android shell, KMP core, BLE GATT, relay flow, outbox states) + component table |
| [`threat-model.md`](threat-model.md) | Short summary of adversaries, non-goals, and honest claims — links to spec §2, does not replace it |
| [`accessibility.md`](accessibility.md) | Voice-first, elderly/blind-first design: VoiceOver/TalkBack, Dynamic Type, giant buttons, safety words, drill mode |
| [`testing/spike-tests.md`](testing/spike-tests.md) | The 5 Phase 0 spike tests, kill criteria, and a recording table template |
| [`decisions/`](decisions/) | Architecture Decision Records (below) |

## Decisions (ADRs)

| ADR | Decision |
|---|---|
| [ADR-001](decisions/ADR-001-ble-only.md) | BLE GATT is the only v1 transport |
| [ADR-002](decisions/ADR-002-libsignal.md) | Production crypto is Signal Protocol via libsignal; spike CryptoBox is throwaway |
| [ADR-003](decisions/ADR-003-pairwise-fanout.md) | Group messaging (≤12) is pairwise fan-out, not Sender Keys |
| [ADR-004](decisions/ADR-004-no-server.md) | No server, no account, no phone number — ever in v1 |
| [ADR-005](decisions/ADR-005-kmp-shared-core.md) | Kotlin Multiplatform shared core; thin native shells |

## Code layout

```
offline-family-messenger/
├── CONCEPT.md / PROTOCOL_AND_SECURITY.md / ROADMAP.md
├── docs/        ← you are here
├── tools/       ← helper scripts (see ../tools/README.md)
├── ios/         ← Swift/SwiftUI spike (exists now; see ../ios/README.md)
├── android/     ← Kotlin/Compose skeleton (Phase 3; may be empty/skeleton)
└── shared/      ← KMP core, planned at shared/kmp-core (Phase 2; may not exist yet)
```

Paths marked "planned" above are future paths from the roadmap — they are
not guaranteed to exist in a given checkout. `../tools/check-tree.sh`
reports which key paths are present vs. still future.

## Rules that apply everywhere

- **Honest delivery states:** `queued → handedOff → delivered → seen`,
  plus `expired`. `handedOff` means a circle phone stored the envelope —
  never call it "sent" (spec §1).
- **No secure claims pre-audit** (spec §2.4, §11). The spike's sealed-box
  crypto has no forward secrecy against later key compromise.
- **Not an emergency service.** No SOS-to-911, no location dispatch.
  For far away, guide to iPhone satellite / emergency services.
- **No phase skips its exit criteria** — especially the Phase 0 pocketed
  delivery kill gate (median >15 min ⇒ pivot or stop; see
  [`testing/spike-tests.md`](testing/spike-tests.md)).
