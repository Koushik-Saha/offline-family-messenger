# Device-test checklist — Koushik (exact steps)

You need: Mac with Xcode, your iPhone 15 Pro, a second iPhone, both on
iOS 18+. Free Apple ID signing (7-day expiry). Nothing to pay.

## 1. Build on Mac
```sh
cd ~/offline-family-messenger/ios   # wherever you unzipped it
brew install xcodegen               # once, if needed
xcodegen generate
open FamilyCircle.xcodeproj
```
- Target **FamilyCircle** → Signing & Capabilities → Automatically
  manage signing → Team: your Personal Team. Repeat for
  **FamilyCircleWidgets**.
- Verify capabilities: App Groups `group.dev.koushiksaha.familycircle`
  and Keychain Sharing on both targets; Background Modes (Bluetooth
  central + peripheral, Audio) on the app.
- If Xcode shows compile errors: screenshot the first error + file/line
  and send it back — expected possibility, build was not compiled here.

## 2. Install on both iPhones
1. Plug in iPhone, unlock, Trust. Xcode destination = your iPhone, Run.
2. First run: iPhone Settings → General → VPN & Device Management →
   trust your developer profile. Run again.
3. Allow Bluetooth, notifications, microphone, camera.
4. Set your name (Family tab). Long-press Lock Screen → Customize →
   add **Need help** and **I'm OK** controls. Optionally assign
   Need help to the Action button.
5. Repeat on second iPhone with a different name.

## 3. Pair (both directions)
1. Phone A: Family tab → Show my pairing QR code.
2. Phone B: Scan family QR code → check name + safety number out loud
   → Add to circle.
3. Reverse A/B. Both circles show 1 member.
4. Negative checks: wait 11 minutes, scan the old QR screenshot →
   must say expired. Scan again after pairing → "already in circle",
   name unchanged.

## 4. Core tests (airplane mode ON, Bluetooth ON, both phones)
Record tap→Delivered times in Drill tab / notes.
1. Same room: Need help (one tap) → Queued → Handed → Delivered.
2. I'm OK in app → confirmation dialog → send → Undo within seconds
   (before handoff) → withdrawn. Send again → delivered; try sending
   I'm OK again immediately → rate-limit message.
3. Lock both phones, pocket them, 25 m indoors: Need help from Lock
   Screen control. 10 tries, median time. **Kill rule: median
   >15 min ⇒ reposition, don't promise instant chat.**
4. I'm OK from Lock Screen → must ask Face ID/passcode. Cancel →
   nothing sent. Confirm → recipient sees "(from Lock Screen)".
5. Range: 50 m indoors, 50 m outdoors line-of-sight. Note failures.
6. Voice note ≤30 s out of range → Queued → walk in range → Delivered
   → plays on other phone. Notification must be generic (no text).
7. Force-quit app on sender → tap Need help control → does it queue
   and send in range, or only queue until app open? Record honestly.
8. Restart sender, do NOT unlock → tap Need help → record result.
   Unlock once, retry. (Keychain until-first-unlock check.)
9. **Identity check (FC-12):** locked Control send arrives showing
   your correct name/sender — not unknown/rejected. If rejected,
   keychain sharing between app/widget needs the expanded access
   group set in IdentityStore — send me the result.
10. Stranger check: third phone with app, not paired, nearby →
    never listed by name, receives nothing, your messages still work.
11. Revocation: remove member on phone A → B sends → A must not
    receive/notify. Re-pair in person to restore.
12. Battery: leave both locked/backgrounded 24 h, note drain.

## 5. Report back
Median pocketed delivery, range results, force-quit result, locked-
since-reboot result, identity check, any compile errors/crashes with
screenshots. That decides family-test GO/NO-GO.
