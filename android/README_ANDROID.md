# Android — build later (skeleton ready)
Open android/ in Android Studio. Order: 1) KMP core dependency, 2) BLE central/peripheral (BluetoothLeScanner/Advertiser, GATT server), 3) foreground service relay (always-on family relay advantage), 4) Compose UI mirroring iOS accessibility, 5) libsignal Android binding, 6) QR pairing (CameraX + ML Kit or ZXing), 7) voice notes (MediaRecorder AAC/Opus).
Permissions in manifest: BLUETOOTH_SCAN/CONNECT/ADVERTISE, FOREGROUND_SERVICE, POST_NOTIFICATIONS, RECORD_AUDIO, CAMERA.

## Dec 18, 2026 alignment (wire v2)
Mirror iOS exactly: Ed25519 sender signatures verified before decrypt/relay/ack;
mutual pairwise-DH HMAC hello before envelopes, no fingerprint in advertising;
rotating HMAC IDs; one envelope at a time; ack never deletes last copy;
caps/rate limits; generic notifications; encrypted-at-rest (Keystore-wrapped);
QR pairing v2 expires 10 min + confirm-after-scan; removal = blocklist revocation.
Asymmetric check-ins: Need help one tap no auth; I'm OK biometric/device-credential
+ 5-min rate limit + origin tag. Foreground-service relay with persistent
notification; OEM battery guidance. libsignal gated on licence decision — do not embed yet.
