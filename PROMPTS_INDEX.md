# Prompts Index

Full prompts: [PROMPTS_LIBRARY.md](PROMPTS_LIBRARY.md). Paste Master Security Prompt first, every session. One prompt = one session = one commit.

| # | Prompt | Depends on |
|---|---|---|
| 00 | Decisions gate: licence (libsignal AGPL), name (codename-only), open-source scope | — |
| 01 | Monorepo structure (iOS focus, shared KMP, Android skeleton) | 00 |
| 02 | Protocol + security spec freeze (honest claims, no sealed-sender overclaim) | 00 |
| 03 | Identity + Keychain storage (one identity app+widget) | 02 |
| 04 | QR pairing (expiry, confirmation, safety words) + revocation | 03 |
| 05 | Crypto layer (libsignal ratchet / labelled interim, sender auth) | 00,02,03,04 |
| 06 | Envelope + wire format (header AAD, strict parsing) | 02,05 |
| 07 | BLE transport iOS (challenge-response hello, caps, no stable ID) | 04,05,06 |
| 08 | Nearby scan + rotating HMAC IDs + presence privacy | 04,07 |
| 09 | Outbox/relay/dedup (ack never deletes last copy) | 05,06,07 |
| 10 | Check-ins + text UI (accessibility-first, honest states) | 04,09 |
| 11 | Voice notes encrypted (no plaintext temp persistence) | 05,09,10 |
| 12 | Background send: Control/Siri/widget (asymmetric I'm OK) | 03,09,10 |
| 13 | Generic notifications (no sender/content leak) | 09 |
| 14 | Encrypted storage + backup exclusion | 03,09,11 |
| 15 | Family plan card + drill mode (drill ≠ real) | 10,12 |
| 16 | Extract shared KMP core | 02,05,06,09 |
| 17 | Android BLE + foreground-service relay | 16 |
| 18 | Android UI parity + accessibility | 17 |
| 19 | Hardening pass FC-01…FC-30 + GO/NO-GO verdicts | 05–18 |
| 20 | Beta/release prep (claims, privacy, store, audit gate) | 00,19 |
| 21 | Optional open/discovery mode — decision doc only, default don't build | 19,20 |

Gates: family test = 03–15 + 19 GO · beta = +19 GO for beta · "secure" marketing = independent audit only.
