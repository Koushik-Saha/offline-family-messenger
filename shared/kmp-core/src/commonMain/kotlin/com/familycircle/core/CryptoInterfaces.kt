package com.familycircle.core
// Interfaces only. Production: libsignal (double ratchet) — DO NOT embed
// before licence decision (AGPL, Prompt 00/ADR-002). Interim iOS impl:
// X25519 sealed box + Ed25519 sender signatures, labelled not-production.
interface IdentityStore {
    fun identityPublicKey(): ByteArray
    fun signingPublicKey(): ByteArray
    fun sign(data: ByteArray): ByteArray
    fun pairwiseSecret(member: CircleMember): ByteArray // DH, hello proofs
    fun rotatingId(member: CircleMember, epoch900s: Long): String // HMAC, never fingerprint
}
interface RatchetSession { fun encrypt(plaintext: ByteArray): ByteArray; fun decrypt(ciphertext: ByteArray): ByteArray }
interface SealedEnvelopeCrypto {
    fun seal(recipient: CircleMember, plaintext: ByteArray): Envelope
    fun verifySender(env: Envelope, circle: List<CircleMember>): CircleMember? // null = drop
    fun open(env: Envelope): ByteArray // only after verifySender
}
