# ADR-004: No server, no account, no phone number

**Status:** Accepted (2026-12-17). Spec: `../../PROTOCOL_AND_SECURITY.md`
§1–§3, §8; `../../CONCEPT.md`.

## Context

The product exists for when networks fail (blackout, earthquake,
festival congestion). A server would add accounts, phone numbers,
metadata collection, running costs, a takedown/censor target, and a
dependency that is down exactly when the app matters. Competitors with
logins/ads (Bridgefy) also broke trust on privacy.

## Decision

**No server, no account, no phone number, no third-party API — in v1,
full stop.** Identity is an on-device keypair; trust root is in-person
QR pairing with safety-number comparison; membership is a signed epoch
list gossiped over BLE; prekeys move by QR/BLE; receipts are sealed
envelopes. No analytics/ads/crash SDKs phoning home, no location or
contact-book permission. Monetisation is a one-time organiser family
pack via StoreKit/Play Billing; members free.

## Consequences

- (+) Works in a total network shutdown; nothing to breach, subpoena,
  or shut down; privacy label = no data collected; margin is
  structural (no server costs).
- (+) No password to forget — an accessibility win for elderly users.
- (−) No password reset either: new phone = new identity, recovery is
  in-person re-admission by 2 members, history not restored — must be
  stated plainly before disaster (spec §3.4, family plan card).
- (−) No push infrastructure: delivery depends entirely on BLE
  meetings and background execution limits; no remote revocation —
  revocation propagates by gossip and is prospective only.
- (−) Cold-start risk: the circle must install and pair *before* the
  disaster (roadmap Phase 1 validation gate; drill as onboarding).
- Rejected: optional cloud relay/backup in v1 (revisit only with
  explicit opt-in design that cannot become a silent dependency);
  phone-number identity; stranger/public relay.
