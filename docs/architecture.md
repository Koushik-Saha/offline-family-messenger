# FamilyCircle — Architecture

Design summary. The authoritative spec is
[`../PROTOCOL_AND_SECURITY.md`](../PROTOCOL_AND_SECURITY.md); this page is
the map, not a second spec. Status: **iOS spike exists now**
([`../ios/README.md`](../ios/README.md)); Android shell and KMP core are
roadmap Phase 3 / Phase 2 ([`../ROADMAP.md`](../ROADMAP.md)) and their
paths below are marked *(future)* where they may not exist yet.

**Shape in one line:** closed QR-paired circle (≤12), BLE GATT only, no
server, pairwise libsignal sessions in production, sealed store-and-forward
relay through circle phones only (hop cap 5, TTL 7 days).

## System diagram

```mermaid
flowchart TB
    subgraph PhoneA["Phone A (sender)"]
        subgraph IOSA["iOS shell — Swift/SwiftUI (../ios, spike now)"]
            IOSUI["UI + accessibility<br/>VoiceOver, Dynamic Type, giant buttons"]
            IOSBLE["BLE central + peripheral<br/>CoreBluetooth, state restoration"]
            IOSPLAT["Keychain (AfterFirstUnlock)<br/>Controls / Siri / widget, notifications"]
        end
        subgraph CORE_A["KMP shared core (../shared/kmp-core, future)"]
            OUTBOX["Outbox + fan-out<br/>queued → handedOff → delivered → seen / expired"]
            CRYPTO["libsignal sessions (production)<br/>spike: CryptoBox sealed box, throwaway"]
            RELAY["Envelope codec, hello, relay/dedup/queue<br/>membership epochs, padding, test vectors"]
        end
        IOSUI --> OUTBOX
        OUTBOX --> CRYPTO
        CRYPTO --> RELAY
        RELAY <--> IOSBLE
        IOSPLAT --> OUTBOX
    end

    subgraph PhoneB["Phone B (circle relay)"]
        CORE_B["KMP core: stores sealed envelope<br/>cannot read or forge; may drop/delay"]
        BLE_B["BLE central + peripheral"]
        CORE_B <--> BLE_B
    end

    subgraph PhoneC["Phone C (recipient, Android shell future)"]
        subgraph ANDC["Android shell — Kotlin/Compose (../android, future)"]
            ANDUI["UI + accessibility<br/>TalkBack, font scaling, giant buttons"]
            ANDBLE["BLE central + peripheral<br/>foreground service"]
            ANDPLAT["Keystore (StrongBox where available)<br/>lock-screen shortcuts, notifications"]
        end
        CORE_C["KMP core: decrypt, receipts<br/>delivered / seen"]
        ANDBLE <--> CORE_C
        CORE_C --> ANDUI
    end

    IOSBLE <-->|"BLE GATT only<br/>service 7A3F1C2E-…-6D2F0E9B8A71<br/>Hello / Inbox / Ack characteristics"| BLE_B
    BLE_B <-->|"sealed envelope forwarded<br/>hop+1, dedup by envelope ID"| ANDBLE
    IOSBLE -.->|"direct delivery when in range"| ANDBLE

    QR["QR pairing in person<br/>trust root: IK + SPK + OPK + circle secret<br/>safety-number check"] -.-> IOSUI
    QR -.-> ANDUI
    NOSERVER["No server · no account · no phone number<br/>no analytics/ads SDKs"] -.-> PhoneA
```

## Relay flow (store-and-forward)

```mermaid
sequenceDiagram
    participant S as Sender phone
    participant R as Circle relay phone
    participant D as Recipient phone
    Note over S: Compose check-in / text / voice note
    S->>S: Fan out: one sealed envelope per recipient (≤11)
    Note over S: State: queued (never shown as "sent")
    S->>R: BLE connect → encrypted hello (circle proof, no fingerprint leak)
    S->>R: Envelope frames (Inbox characteristic, fragmented)
    R->>R: Admission check: routing tag = current member? unseen ID? hop < 5? not expired?
    R-->>S: Transport ack {envelope_id} = "stored here"
    Note over S: State: handedOff ("Handed to family phone")
    R->>D: Later meeting: hello, then forward sealed envelope (oldest first, check-ins before voice)
    D->>D: Dedup check, decrypt with pairwise session, local notification
    D-->>S: Sealed receipt envelope (relayed back the same way)
    Note over S: State: delivered, then seen when opened
    Note over S,D: No receipt within TTL (7 days) / hop cap (5) → expired, shown honestly
```

Key points (spec §5–§6): relays see only routing fields + padded
ciphertext; sender identity is inside the ciphertext (sealed sender,
production); strangers' envelopes are dropped silently; transport ack
only ever means "stored here" — only the recipient's sealed receipt
advances state to `delivered`/`seen`.

## Outbox states

```mermaid
stateDiagram-v2
    [*] --> queued: composed (incl. locked Control/Siri tap)
    queued --> handedOff: transport ack from a circle phone
    queued --> delivered: recipient receipt (direct meeting)
    handedOff --> delivered: recipient receipt envelope arrives
    delivered --> seen: recipient opened it (seen receipt)
    queued --> expired: TTL 7 days elapsed
    handedOff --> expired: TTL 7 days / hop cap 5 exhausted
    seen --> [*]
    expired --> [*]
```

UI wording (spec §1, [`../CONCEPT.md`](../CONCEPT.md)): **Queued →
Handed to family phone → Delivered → Seen**. Never "sent" for `queued`
or `handedOff`.

## Components

| Component | Lives in | Responsibility | Status |
|---|---|---|---|
| iOS shell | `../ios/` (`App/`, `Shared/`, `Widget/`, `Tests/`, `project.yml`) | SwiftUI UI, CoreBluetooth central+peripheral, Keychain, iOS 18 Controls/Siri/widget, notifications, voice record/playback | Spike exists now |
| Android shell | `../android/` *(future, Phase 3)* | Compose UI, BLE central+peripheral, foreground service, Keystore, lock-screen shortcuts, OEM battery guidance | Skeleton / planned |
| KMP shared core | `../shared/kmp-core/` *(future, Phase 2)* | Envelope codec, encrypted hello, relay/dedup/queue logic, membership/epoch validation, libsignal session management, padding, cross-platform test vectors | Planned; spike logic currently in `../ios/Shared/` |
| BLE GATT transport | Spec §6.1; spike in `../ios/App/BLEManager.swift` | One service (`7A3F1C2E-9B4D-4E8A-A1C5-6D2F0E9B8A71`), Hello / Inbox / Ack characteristics, fragmentation (§6.6), rotating advertisement IDs (§6.2) | Spike implements subset; production adds encrypted hello |
| Crypto (production) | KMP core via libsignal *(future)* | X3DH/PQXDH + Double Ratchet pairwise sessions, sealed sender, prekey exchange via QR/BLE (spec §5) | Not yet integrated — see [ADR-002](decisions/ADR-002-libsignal.md) |
| Crypto (spike) | `../ios/Shared/CryptoBox.swift` | Ephemeral X25519 + HKDF + ChaChaPoly sealed box, padded buckets | Throwaway; no forward secrecy vs. later key compromise; replaced wholesale (spec §9) |
| Identity & pairing | Spec §3; spike in `../ios/Shared/IdentityStore.swift`, `../ios/App/QRCodeViews.swift` | On-device identity keys, QR pairing (v2 production / v1 spike), safety numbers, circle secret, epochs/revocation, social recovery | Spike v1 only |
| Outbox / relay store | Spec §6.5; spike in `../ios/Shared/OutboxService.swift`, `AppGroupStore.swift` | Fan-out, dedup seen-ID cache, hop/TTL caps, per-meeting byte budget, check-ins before voice, relay store cap | Spike subset; production: encrypted store |
| Accessibility layer | Both shells; see [`accessibility.md`](accessibility.md) | Voice-first compose, canned pictogram check-ins, giant buttons, VoiceOver/TalkBack, Dynamic Type/font scaling, drill mode | Spike basics; Phase 4 field testing |

**Split rule (spec §10):** if it touches bytes on the wire or keys, it
lives in the KMP core and has cross-platform tests. Platform shells own
the BLE stack, Keychain/Keystore, UI/accessibility, intents/controls/
widgets, notifications, and voice record/playback.

## Background reality (why delivery is minutes, not seconds)

- **iOS:** background BLE is throttled/coalesced; state restoration +
  pending `connect()` to known circle peripherals is the
  store-and-forward engine. Force-quit = no relaunch until a
  Control/Siri tap or app open (Apple TN3115). Lock Screen widget
  buttons are inactive while locked — emergency entry is iOS 18
  Control / Action button / Siri (spec §7).
- **Android:** foreground service with persistent notification; an
  Android member is the best always-on relay — say so in family setup.
- Bluetooth off, dead battery, force-quit, or nobody in range ⇒ nothing
  moves. The architecture's job is honesty about that, not magic
  (spec §2.3). Phase 0 exists to measure this before anything else is
  built on top — see [`testing/spike-tests.md`](testing/spike-tests.md).
