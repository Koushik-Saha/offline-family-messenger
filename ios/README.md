# Family Circle — offline family emergency messenger (SPIKE)

Closed, QR-paired family circle (≤12). No internet, no server, no account,
no phone number. Encrypted check-ins, text, and voice notes queue on the
phone and deliver over Bluetooth when a family phone is in range — relayed
sealed through other circle phones if needed.

> **This is a spike to prove delivery, not production security software.**
> Crypto is CryptoKit sealed-envelope style (see `Shared/CryptoBox.swift`).
> Do not market it as "secure" until the crypto is replaced with an audited
> Signal/Noise library and independently audited. **Not an emergency
> service.** For far away, use iPhone satellite / emergency services.

## What's in here

```
project.yml                  XcodeGen spec (app + widget/control extension + tests)
App/                         SwiftUI app: BLE transport, views, QR, voice
Shared/                      Models, identity/Keychain, crypto, App Group
                             outbox, App Intents (compiled into both targets)
Widget/                      iOS 18 Controls + Home Screen widget
Tests/                       Crypto/pairing/proximity unit tests
../CONCEPT.md                Positioning, features, encryption design, NOT-build list
```

Key flows already wired:
- Identity keypair generated on-device, Keychain `AfterFirstUnlockThisDeviceOnly`
- QR pairing in person (show + scan), safety number, circle cap 12
- Nearby scan: only app service UUID; circle members by name with RSSI
  proximity (Very close / Nearby / Far) + last-seen; strangers counted
  anonymously and ignored; generic Bluetooth devices never counted
- Encrypted text + canned check-ins (I'm OK / Need help / Need medicine /
  Meet at plan point / custom) + voice notes (≤30 s AAC, encrypted file envelope)
- Outbox states: **Queued → Handed to family phone → Delivered → Seen**
  (never "sent" for queued)
- Store-and-forward relay of sealed envelopes, circle members only,
  hop cap 5, TTL 7 days, dedup/replay guard
- Background BLE (central + peripheral) + state restoration, local
  notification on receive
- iOS 18 **Controls** for Lock Screen / Control Center / Action button
  emergency send without unlock; Siri phrases; Home Screen widget
- Drill mode with guided airplane-mode tests; family plan card

## Run it on your iPhone (free Apple ID)

Your setup: MacBook Air 8 GB, iPhone 15 Pro. Xcode is big (~15 GB) and
slow on 8 GB — close other apps while building. No paid account needed;
free signing expires every **7 days** (re-run from Xcode to renew, max
3 sideloaded apps). TestFlight/App Store later needs $99/yr — don't pay yet.

### 1. Install Xcode
Mac App Store → Xcode → install. Open it once, accept licence, let it
install components. iOS 18+ SDK required (Controls).

### 2. Generate the project (XcodeGen path, preferred)
```sh
brew install xcodegen        # if you don't have Homebrew: https://brew.sh
cd ~/offline-family-messenger/ios   # wherever you copied this folder; project.yml lives in ios/
xcodegen generate
open FamilyCircle.xcodeproj
```
XcodeGen creates `App/Info.plist` and `Widget/Info.plist` from `project.yml`
(Bluetooth/mic/camera usage strings + background modes are already in there).

**No-XcodeGen fallback:** In Xcode: File → New → Project → iOS App
(SwiftUI, name `FamilyCircle`, bundle ID `dev.koushiksaha.familycircle`,
iOS 18). Delete the template `ContentView.swift`/app file. Drag the
`App/` and `Shared/` folders into the project (Copy items, create groups).
Then File → New → Target → Widget Extension (name `FamilyCircleWidgets`,
bundle ID `dev.koushiksaha.familycircle.widgets`), delete its template
files, drag in `Widget/` + `Shared/` (Shared must be in **both** targets —
check Target Membership). Add capabilities below manually.

### 3. Signing (both targets)
Select project → target **FamilyCircle** → Signing & Capabilities →
check *Automatically manage signing* → Team: your **Personal Team**
(free Apple ID; add it in Xcode → Settings → Accounts if missing).
Repeat for **FamilyCircleWidgets**. If bundle IDs clash, change the
prefix in both targets + `AppGroupStore.appGroupID` + entitlements together.

Capabilities that must be present (XcodeGen sets them; verify):
- **App Groups**: `group.dev.koushiksaha.familycircle` on both targets.
  This is what lets the Lock Screen Control queue while locked.
  If free signing rejects App Groups on your account, remove the
  capability from both targets — the app still runs, but Control/widget
  queueing won't be shared with the app (in-app send still works).
- **Background Modes** (app): Bluetooth LE accessories (central),
  Acts as Bluetooth LE accessory (peripheral), Audio.

### 4. Run on iPhone
1. Plug iPhone into Mac, unlock, tap **Trust** on the phone.
2. Xcode top bar: select your iPhone as destination → press **▶ Run**.
3. First run only: iPhone Settings → General → VPN & Device Management →
   trust your developer profile. Run again.
4. Allow Bluetooth, notifications, microphone, camera when asked.
5. Set your name (Family tab). Add the Controls: long-press Lock Screen →
   Customize → add **I'm OK** / **Need help** controls; optionally assign
   **Need help** to the Action button (Settings → Action Button → Control).
   Add the Home Screen widget too if you want big buttons after unlock.
6. Repeat on a **second iPhone** (Jayanti's / family). Pair both ways:
   each scans the other's QR (Family tab), compare safety numbers out loud.

## The 5 spike tests (two iPhones, airplane mode, Bluetooth ON)

Record times in the Drill tab. These decide whether the product promise holds.

1. **Range:** same room → 25 m indoors through walls → 50 m indoors →
   50 m outdoors line-of-sight. Send I'm OK each time. Note where it
   breaks. Expectation: 50 m indoors is the edge, not the easy case.
2. **Pocketed background delivery:** both phones locked, in pockets,
   app backgrounded (not force-quit), 25 m indoors. Send from Lock Screen
   Control. Measure tap → Delivered, 10 tries, take the median.
   **Kill/pivot rule: pocketed median > 15 min → reposition around
   agreed check-in windows, do not promise instant chat.**
3. **Force-quit then Control tap:** swipe the app away, tap Need help
   control / say "Hey Siri, need help." Does it queue *and* send when in
   range, or only queue until next open? This decides the honest promise.
4. **Locked since reboot:** restart sender phone, do **not** unlock,
   tap the Control. (Keychain AfterFirstUnlock check — after a reboot,
   before first unlock, keys are unavailable by design; confirm the app
   fails honestly, then unlock once and retry.)
5. **Voice note queue + relay:** record a voice note out of range
   (Queued), walk into range (Handed → Delivered), play it on the other
   phone. If you have a third phone, test one relay hop at 50 m indoors
   with the relay phone midway.

Also verify: receiver app force-quit → sender must show Queued/Handed,
never fake Delivered.

## Known limitations (spike)

- **Crypto:** interim sealed-box + Ed25519 sender signatures (Dec 18).
  No double ratchet / forward secrecy against later key compromise;
  member relays can map sender/recipient; strangers get no fingerprint
  (authenticated hello). libsignal gated on licence decision; audit required.
- **iOS background BLE is throttled:** discovery/delivery can take minutes
  pocketed. Force-quit = no background relaunch until Control/Siri tap or
  app open (Apple TN3115). Bluetooth off / dead phone = nothing sends.
- **Range:** BLE ~10–30 m indoors through walls, 50–150 m outdoors
  line-of-sight. 20 miles needs LoRa relay chains or satellite — out of scope.
- **Storage:** ChaChaPoly-encrypted App Group store, Keychain key,
  backup-excluded (Dec 18). Verify widget keychain sharing on device.
- **Voice notes** are chunked over BLE; 30 s ≈ 90 KB, can take a while at
  weak signal. No live calls.
- **Free signing:** 7-day expiry; Controls/widgets count toward sideload limits.
- iOS 18 minimum (Controls). Older iPhones would need the widget/Siri
  fallback only — Lock Screen widget buttons don't work while locked.

## Next steps to production

1. Run spike tests; apply kill criteria honestly.
2. Replace `CryptoBox` with audited Signal Protocol (libsignal) or Noise XX;
   encrypted BLE hello; publish threat model; independent audit.
3. Encrypted on-device store; social recovery (2 members re-admit new phone).
4. Android BLE client on the same wire protocol (mixed families are the norm;
   one Android phone = always-on relay). Design is already platform-agnostic.
5. Accessibility pass with real VoiceOver/elderly testers; localisation.
6. Apple Developer Program ($99/yr) only when ready for TestFlight/App Store.
   StoreKit organiser one-time family pack; members free; no ads/analytics.
