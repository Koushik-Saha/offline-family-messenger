package com.familycircle.core
// Wire v2, aligned with ios/Shared/Models.swift (Dec 18, 2026).
// Codename only. Interim sealed-box + Ed25519 signatures, NOT production;
// libsignal behind CryptoInterfaces, gated on licence decision (Prompt 00).
enum class MessageType { CHECKIN, TEXT, VOICE, ACK, SEEN, HELLO }
enum class DeliveryState { QUEUED, HANDED_TO_FAMILY_PHONE, DELIVERED, SEEN, FAILED }
enum class CheckInKind { IM_OK, NEED_HELP, NEED_MEDICINE, MEET_AT_PLAN_POINT, CUSTOM }
enum class SendOrigin { APP, LOCK_SCREEN_CONTROL, SIRI, WIDGET, DRILL }
data class CircleMember(
    val fingerprint: String, val displayName: String,
    val identityPublicKey: ByteArray, val signingPublicKey: ByteArray,
    val addedAtEpochSeconds: Long
)
data class Envelope(
    val version: Int = 2, val type: MessageType, val envelopeId: String,
    val senderFingerprint: String, val recipientFingerprint: String,
    val hopCount: Int, val maxHops: Int = 5,
    val createdAtEpochSeconds: Long, val expiresAtEpochSeconds: Long,
    val ephemeralPublicKey: ByteArray, val ciphertext: ByteArray,
    val signature: ByteArray // Ed25519 over header+ciphertext, hopCount excluded
)
