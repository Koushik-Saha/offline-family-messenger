# ADR-003: Group messaging is pairwise fan-out (≤12)

**Status:** Accepted (2026-12-17). Spec: `../../PROTOCOL_AND_SECURITY.md` §5.3.

## Context

A circle message must reach up to 11 other members over a slow BLE
relay. Options: Signal Sender Keys (one group ciphertext), a shared
group key, or pairwise fan-out (one ratchet-encrypted envelope per
recipient — what the spike already does).

## Decision

**Pairwise fan-out.** The sender encrypts one envelope per recipient
over their pairwise libsignal session (ADR-002). Voice notes encrypt
the audio blob once under a random file key; each recipient's envelope
wraps that key, and relays dedup blobs by hash (spec §5.5).

## Consequences

- (+) Reuses pairwise sessions; per-recipient delivered/seen receipts
  for free; removal/revocation = simply stop sending (plus epoch
  rotation, spec §3.3); no group-key distribution problem.
- (+) ≤11 envelopes is cheap for check-ins/text; check-ins jump the
  relay queue ahead of voice blobs.
- (−) Up to 11× ciphertext on the wire — voice notes are the real
  cost, mitigated by shared encrypted blob + relay dedup.
- (−) No single group transcript ordering; UI orders by sender
  sent-at + local receive time, labelled approximate (spec §5.6).
- Rejected: Sender Keys for v1 (distribution/revocation complexity,
  weaker removal semantics, library support varies); shared group key
  (one compromised phone opens everything, no per-member removal).
- Revisit only if the circle cap grows beyond ~20.
