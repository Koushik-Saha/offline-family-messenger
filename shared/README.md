# Shared core (Kotlin Multiplatform)
Platform-neutral brain shared by iOS + Android: models, relay rules, dedup, padding, outbox state machine, crypto interfaces.
Production crypto = libsignal binding behind interfaces in CryptoInterfaces.kt. No custom crypto.
Build later: open kmp-core in Android Studio / run tools/run-kmp-tests.sh on Mac with JDK.
