# ADR-001: BLE GATT is the only v1 transport

**Status:** Accepted (2026-12-17). Spec: `../../PROTOCOL_AND_SECURITY.md` §6.

## Context

FamilyCircle must work iPhone↔Android with no internet, no server, and
phones locked in pockets. Candidate radios: BLE GATT, Wi-Fi Aware/LAN,
MultipeerConnectivity, LoRa hardware, internet relay (Nostr/Tor).

## Decision

BLE GATT is the **only** transport in v1: one primary service, Hello /
Inbox / Ack characteristics, every phone simultaneously central and
peripheral, scan filtered by service UUID. Store-and-forward relay
through circle phones only (hop cap 5, TTL 7 days). No public mesh, no
stranger relay, no internet fallback.

## Consequences

- (+) Only radio that works cross-platform offline on phones people
  already own; no extra hardware, no accounts.
- (+) Small attack/privacy surface: one service, rotating IDs,
  encrypted hello (production), strangers dropped silently.
- (−) Slow and short-range: ~10–30 m indoors through walls, delivery
  is minutes-scale pocketed, voice notes take seconds-to-minutes.
  The product promise must say so (honest states, check-in windows).
- (−) iOS background BLE is throttled; force-quit kills relaunch
  (TN3115). Phase 0 spike tests exist to measure this before building
  on it — pocketed median >15 min is a kill/pivot gate.
- Rejected: MultipeerConnectivity (Apple-only, foreground-only,
  deprecated); Wi-Fi Aware/LAN (v2 foreground burst for photos at
  earliest); LoRa (hardware nobody in the family owns); internet
  relay (breaks the no-server/offline premise, ADR-004).
