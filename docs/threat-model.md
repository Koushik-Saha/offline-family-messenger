# FamilyCircle — Threat Model (summary)

**This page is a summary for quick orientation. The authoritative threat
model is [`../PROTOCOL_AND_SECURITY.md`](../PROTOCOL_AND_SECURITY.md) §2**
(assets §2.1, adversaries §2.2, non-goals §2.3, honest claims table
§2.4), with metadata discipline in §8 and the audit/claims gate in §11.
If this page and the spec ever disagree, the spec wins — fix this page.

> **Pre-audit rule:** no "secure" claims. Until production libsignal
> crypto ships and the §11 independent audit is published, the only
> permitted language is factual and narrow: "encrypted, no server,
> paired in person." Not an emergency service, ever.

## What we protect

Message content (text/voice), circle membership, who sent to whom and
when, members' physical presence/location, delivery availability,
identity keys, and message history at rest (spec §2.1).

## Who we defend against (spec §2.2)

| Adversary | In one line |
|---|---|
| Relay member phone | Honest-but-curious or compromised circle phone carrying sealed envelopes; can drop/delay/replay/reorder, log timing/size |
| Nearby scanner | Passive BLE listener, or active: connects to the GATT service, sends crafted frames; knows no circle secrets |
| Stranger with the app | Full protocol implementation, no membership; tries to join, inject, enumerate, DoS |
| Malicious circle member | Valid member, hostile intent: spam, leak what they legitimately received, refuse relay |
| Stolen/lost phone | Locked (passcode unknown) and unlocked/coerced are separate cases with different claims |
| Network shutdown / censor | No internet, possibly hostile RF, app-store removal; cannot break local BLE |
| Future key compromise | Records ciphertext today, obtains a device key later (forward secrecy is the answer — production ratchet only, **not** the spike) |

Out of scope, said plainly in-app: nation-state RF direction-finding,
compromised OS/hardware, side channels, a member photographing their
screen.

## Non-goals (spec §2.3)

- Not an emergency service; no SOS-to-911, no location dispatch.
- No anonymity against a nearby observer who can see you physically —
  anyone can tell *a* FamilyCircle phone is nearby; RSSI ≈ distance.
- No protection of content from its intended recipient.
- No delivery guarantee: Bluetooth off, dead battery, force-quit, or
  nobody in range ⇒ nothing moves.
- No resistance to a member coerced into unlocking their phone.

## Honest claims, condensed (full table: spec §2.4)

Production design aims for: content confidentiality and integrity
against relays/scanners/strangers; forward secrecy and post-compromise
security from the Double Ratchet; sealed-sender metadata minimisation
(relays don't learn sender identity); presence privacy against stranger
enumeration (rotating IDs, encrypted hello); multi-path relay with
receipts exposing dropping; at-rest encryption for a locked stolen
phone.

It does **not** protect against: recipient leaking, unlocked/coerced
phone, timing/size correlation, circle members knowing who is nearby,
relay dropping/delaying, RF jamming, or force-quit. The spike crypto
additionally has **no** forward secrecy — a recipient identity-key leak
opens past spike envelopes (spec §2.4, §9).

## Where the mechanisms live

Identity/pairing/epochs/revocation: spec §3. Crypto (libsignal,
pairwise fan-out, sealed sender, padding): spec §5 and
[ADR-002](decisions/ADR-002-libsignal.md) /
[ADR-003](decisions/ADR-003-pairwise-fanout.md). Wire protocol, relay
admission, rate limits: spec §6. Key storage trade-offs (locked send
vs. `WhenUnlocked`): spec §5.7. Audit and disclosure plan: spec §11.
