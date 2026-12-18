# Contributing

Status: private spike, one maintainer (Koushik). Not open for external
contributions yet; license decision is open (see LICENSE-NOTE.md).

Rules that apply to any future contributor:
- No custom cryptography. Production crypto = libsignal (ADR-002).
- No server, account, analytics, or ads SDKs (ADR-004).
- Wire-format changes update PROTOCOL_AND_SECURITY.md + test vectors +
  shared/kmp-core tests together; cross-platform byte compatibility is
  tested, never assumed.
- Honest delivery states and claims only; no "secure" marketing pre-audit
  (see SECURITY.md).
- Accessibility is a feature: VoiceOver/TalkBack labels, Dynamic Type,
  giant touch targets (docs/accessibility.md).
