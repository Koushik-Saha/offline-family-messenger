# ADR-002: Production crypto is Signal Protocol via libsignal

**Status:** Accepted (2026-12-17), integration pending (roadmap Phase 2).
Spec: `../../PROTOCOL_AND_SECURITY.md` §5, §9, §11.

## Context

The iOS spike uses `CryptoBox`: per-envelope ephemeral X25519 + HKDF +
ChaChaPoly sealed box. It proves delivery but has no forward secrecy
against later identity-key compromise, no post-compromise security, and
leaks the identity fingerprint to connecting phones. Competitors died
here (Bridgefy encryption broken twice; bitchat launch flaws). Custom
cryptography is on the deliberately-not-building list.

## Decision

Production uses **libsignal** (official, audited; Swift + Kotlin
bindings) — X3DH/PQXDH session setup (decide at integration, spec
§12.1) + Double Ratchet, pairwise sessions between circle members,
sealed-sender envelopes, prekey bundles exchanged by QR/BLE instead of
a server. `CryptoBox` is replaced wholesale; spike pairing (v1 QR) is
throwaway and families re-pair in person pre-launch. We do not
implement the ratchet ourselves.

## Consequences

- (+) Per-message keys, forward secrecy, post-compromise healing —
  the claims table (spec §2.4) becomes honestly stateable, after audit.
- (+) Audited library instead of solo-developer crypto; audit scope
  shrinks to integration + protocol + BLE surface (spec §11).
- (−) Prekey distribution without a server is our problem: QR carries
  IK+SPK+one OPK, BLE meetings gossip refresh bundles, OPK exhaustion
  degrades initial forward secrecy slightly (spec §5.2).
- (−) Until this ships **and** the independent audit publishes: no
  "secure" marketing, spike banner stays, claims limited to
  "encrypted, no server, paired in person."
- Rejected: keeping/extending CryptoBox; Noise XX (viable, but
  libsignal gives ratchet + prekey semantics and both-platform
  bindings); any home-grown ratchet.
