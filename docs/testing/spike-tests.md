# Phase 0 Spike Tests — pocketed background delivery proof

Source: [`../../ios/README.md`](../../ios/README.md) ("The 5 spike
tests") and [`../../ROADMAP.md`](../../ROADMAP.md) Phase 0. This page is
the recording sheet; the iOS README is the build/run guide.

**Goal:** prove pocketed background delivery on real iPhones, or pivot
early. **No Android or production crypto work on a failed spike.**

Setup for all tests: two iPhones, QR-paired both ways, safety numbers
compared out loud, **airplane mode ON, Bluetooth ON**. Record times in
the app's Drill tab and in the table below. Also log battery drain over
24 h of background running.

## The 5 tests

1. **Range.** Same room → 25 m indoors through walls → 50 m indoors →
   50 m outdoors line-of-sight. Send "I'm OK" each time; note where it
   breaks. Expectation: 50 m indoors is the edge, not the easy case.
2. **Pocketed background delivery.** Both phones locked, in pockets,
   app backgrounded (not force-quit), 25 m indoors. Send from Lock
   Screen Control. Measure tap → Delivered, **10 tries, take the
   median**.
3. **Force-quit then Control tap.** Swipe the app away, tap the
   "Need help" control / say "Hey Siri, need help." Does it queue
   *and* send when in range, or only queue until next open? This
   decides the honest promise.
4. **Locked since reboot.** Restart the sender phone, do **not**
   unlock, tap the Control. (Keychain `AfterFirstUnlock` check: after
   reboot, before first unlock, keys are unavailable by design —
   confirm the app fails honestly, then unlock once and retry.)
5. **Voice note queue + relay.** Record a voice note out of range
   (Queued), walk into range (Handed → Delivered), play it on the
   other phone. With a third phone, test one relay hop at 50 m indoors
   with the relay phone midway.

Also verify: receiver app force-quit → sender must show Queued/Handed,
never a fake Delivered.

## Kill / pivot criteria (roadmap Phase 0 exit gate)

- **Pocketed median delivery > 15 min** (Test 2) ⇒ pivot positioning
  to scheduled check-in windows / foreground crew use, or stop. Do
  not promise instant chat.
- **Force-quit-then-tap cannot queue + send** (Test 3) ⇒ same pivot
  decision; the honest promise must be rewritten around what actually
  works.
- Passing both ⇒ proceed to Phase 1/2. Failing either is a successful
  spike: it cost 1–2 weeks, not a product.

## Recording table (copy per test session)

Session: date ______ · Sender device/iOS ____________ · Receiver
device/iOS ____________ · Relay device (if any) ____________ · App
build ____________ · Location/environment ________________________

| # | Test | Try | Conditions (distance, walls, locked/pocketed/force-quit) | Tap time | Handed time | Delivered time | Seen time | Tap→Delivered | Result / notes |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Range | 1 | same room | | | | | | |
| 1 | Range | 2 | 25 m indoors, walls: | | | | | | |
| 1 | Range | 3 | 50 m indoors, walls: | | | | | | |
| 1 | Range | 4 | 50 m outdoors LOS | | | | | | |
| 2 | Pocketed | 1–10 | locked, pocketed, 25 m indoors | | | | | | median of 10: ______ |
| 3 | Force-quit + Control | 1 | | | | | | | queued only / queued+sent? |
| 4 | Locked since reboot | 1 | before first unlock | | | | | | honest failure? |
| 4 | Locked since reboot | 2 | after one unlock | | | | | | |
| 5 | Voice note + relay | 1 | out of range → walk in | | | | | | playback OK? |
| 5 | Voice note + relay | 2 | 1 relay hop, 50 m indoors | | | | | | |
| — | Receiver force-quit | 1 | sender state check | | | | | | Queued/Handed, never fake Delivered? |
| — | Battery | — | 24 h background | start %: | | | end %: | | drain: ______ |

For Test 2, record all 10 tries individually (add rows) — the median,
not the best case, is the number the product promise is built on.
Note Bluetooth state, Low Power Mode, and whether either phone was
charging; all three change iOS background behaviour.

## Verdict (fill in after the session)

- Pocketed median: ______ min → pass (≤15) / **kill-pivot (>15)**
- Force-quit-then-tap: queue+send / queue-only → promise wording: ______
- Range break point: ______________
- Decision: proceed to Phase 1 / pivot to check-in windows / stop
