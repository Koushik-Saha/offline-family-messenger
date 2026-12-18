package com.familycircle.core
object RelayRules {
    const val MAX_HOPS = 5; const val MAX_CIRCLE = 12
    const val MAX_OUTBOX = 200; const val MAX_RELAY = 200
    const val MAX_SEEN = 4000; const val MAX_SEALED_BYTES = 1_048_576
    const val MAX_VOICE_BYTES = 512 * 1024
    // Caller must verify sender signature + circle membership FIRST;
    // mark seen only after verification/decrypt (audit FC-01/07).
    fun shouldRelay(env: Envelope, nowEpochSeconds: Long, seenIds: Set<String>,
                    senderInCircle: Boolean, recipientInCircle: Boolean,
                    signatureValid: Boolean): Boolean =
        env.version == 2 && senderInCircle && recipientInCircle && signatureValid &&
        env.hopCount < MAX_HOPS && env.maxHops <= MAX_HOPS &&
        env.envelopeId !in seenIds && env.ciphertext.size <= MAX_SEALED_BYTES &&
        nowEpochSeconds < env.expiresAtEpochSeconds
    fun forwarded(env: Envelope): Envelope = env.copy(hopCount = env.hopCount + 1)
    // Ack advances state only; it never deletes the sender's last copy.
    fun ackDeletesCopy(): Boolean = false
}
object Padding { val BUCKETS = listOf(256, 512, 1024, 2048, 4096, 8192, 16384, 65536, 262144, 1048576)
    fun bucketFor(size: Int): Int = BUCKETS.firstOrNull { size <= it } ?: size }
class DedupCache(private val capacity: Int = RelayRules.MAX_SEEN) {
    private val seen = LinkedHashSet<String>()
    fun hasSeen(id: String): Boolean = id in seen
    fun markSeen(id: String): Boolean { if (!seen.add(id)) return false
        if (seen.size > capacity) seen.remove(seen.first()); return true } }
object CheckInRateLimit {
    // False "I'm OK" can stop a search: 5 min. Need help: 60 s.
    fun cooldownSeconds(kind: CheckInKind): Long = if (kind == CheckInKind.IM_OK) 300 else 60
}
