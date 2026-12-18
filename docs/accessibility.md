# FamilyCircle — Accessibility

Accessibility is the differentiation, not a polish pass
([`../ROADMAP.md`](../ROADMAP.md) Phase 4: "do not compress it";
[`../CONCEPT.md`](../CONCEPT.md): "grandparent who can't type" is the
user). Design target: **a 70-year-old tester completes pairing + drill +
"I'm OK" send unaided**, and a blind user can do the same with
VoiceOver/TalkBack. Status: spike has basics; Phase 4 is field testing
with elderly and blind/low-vision users (recruited via community/carer
groups, compensated).

## Principles

1. **Voice-first.** The primary compose path is speaking, not typing:
   one-tap canned check-ins and voice notes (≤30 s spike / ≤60 s MVP)
   come before the keyboard. On-device transcription later lets
   recipients read or listen — their choice.
2. **One tap, giant targets.** Core actions (I'm OK / Need help / Need
   medicine / Meet at plan point) are giant one-tap buttons, usable
   with tremor, gloves, low vision, and panic. No gesture-only paths,
   no long-press-only paths, no precision targets for anything urgent.
3. **Honest states in plain words.** Queued → Handed to family phone →
   Delivered → Seen, spoken and shown identically. Never "sent" for
   queued. "Move closer" when signal is far — an instruction, not a
   dBm number. No distance in metres; RSSI doesn't support it.
4. **Works locked.** Emergency send without opening the app: iOS 18
   Control (Lock Screen / Control Center / Action button) + Siri
   intent. Lock Screen *widget* buttons are inactive while locked and
   must never be presented as the emergency path.
5. **Practice before the disaster.** Drill mode (below) is onboarding,
   not a settings extra. The app must be installed and rehearsed
   before it is needed.

## Platform requirements

### iOS

- **VoiceOver-first flows:** every screen fully operable and correctly
  labelled; check-in buttons announce action + consequence ("Send
  'I'm OK' to family circle"); delivery state changes announced;
  nearby-family list readable as name + proximity bucket + last-seen.
- **Dynamic Type to accessibility sizes** without truncation of
  critical text; layouts reflow, giant buttons stay giant.
- High contrast, haptics on send/state change, Switch Control support.
- Respect Reduce Motion / Reduce Transparency; no information by
  colour alone (state = icon + words, not just green/amber).

### Android (Phase 3 shell)

- **TalkBack-first flows** with the same labelling standard as iOS —
  parity is a release criterion, not a follow-up.
- System font scaling respected to large sizes; touch targets ≥
  platform guidance, core check-ins far larger.
- High contrast, haptics, Switch Access support; lock-screen
  shortcuts/widget for one-tap check-in.
- Foreground-service notification copy in plain language ("Family
  check-in ready"), understandable by the phone's owner.

### Both

- Canned check-ins with **pictograms + words** (icon alone is
  ambiguous across cultures; words alone exclude low-literacy users).
- Voice notes playable with one tap, big play/pause, replay obvious.
- Errors say what to do next ("Bluetooth is off — turn it on in
  Settings"), never a code or a dead end.
- No account, password, or phone number to remember — pairing is
  in-person QR, recovery is re-admission by family (spec §3.4), which
  is itself an accessibility feature.

## Safety numbers as words — open question

Pairing requires comparing safety numbers out loud (spec §3.2); hex
grouped in 4s is hostile to elderly users. **Words beat hex** (spec
§3.1): render the fingerprint as a short word sequence for comparison.

Open questions (spec §12.6, decide in accessibility testing):

- **Which word list(s) and language(s) first — English and/or
  Bengali?** Bengali is the founder advantage and the first canned-
  phrase localisation (roadmap Phase 4), but a safety-word list needs
  words that are distinct when spoken aloud, unambiguous across
  dialects, and typeable/comparable by a helper. Transliteration vs.
  Bengali script rendering on both platforms is untested.
- How many words are enough for the security goal while still being
  comparable by a 70-year-old over a phone call or across a room?
- Does the comparison flow need a "read it to me" spoken mode, and
  does that weaken it (a nearby attacker hears the words)?

Until decided: spike shows grouped-hex safety number; production must
not ship hex-only comparison as the elderly path.

## Drill mode

Guided airplane-mode practice with pass/fail timing
([`../CONCEPT.md`](../CONCEPT.md)); onboarding *is* the drill.

- Step-by-step, one instruction per screen, giant Next button,
  VoiceOver/TalkBack narrated, no time pressure except where the
  drill is explicitly measuring delivery time.
- Covers: turn on airplane mode + Bluetooth, send I'm OK, watch it go
  Queued → Handed → Delivered, receive a reply, send a voice note,
  find the family plan card (meeting points, out-of-town contact,
  check-in times).
- Ends with a plain verdict: what worked, what didn't, what to fix
  (e.g. "Bluetooth was off"), and a prompt to repeat with the whole
  circle. Beta exit criterion: ≥70% of circles complete a drill
  (roadmap Phase 5).
- Drill messages are clearly marked as drill, never confused with a
  real Need help.

## Testing checklist (Phase 4 exit)

- [ ] Elderly tester (70+) completes pairing + drill + I'm OK unaided
- [ ] Blind tester completes the same with VoiceOver, and with TalkBack
- [ ] Dynamic Type / font scaling at maximum: no truncated critical text
- [ ] Locked-phone send via Control/Action button/Siri (iOS) and
      lock-screen shortcut (Android), eyes-free
- [ ] Safety-word comparison completed correctly by elderly pair
      (once word list decided)
- [ ] Canned phrases reviewed in English + Bengali by native speakers
- [ ] Accessibility audit checklist passes on both platforms
