package com.familycircle.core
import kotlin.test.Test; import kotlin.test.assertTrue; import kotlin.test.assertFalse; import kotlin.test.assertEquals
class RelayTest {
    private fun env(hops: Int = 0, id: String = "e1", created: Long = 1000) =
        Envelope(type = MessageType.CHECKIN, envelopeId = id, senderFingerprint = "a", recipientFingerprint = "b", hopCount = hops, createdAtEpochSeconds = created, expiresAtEpochSeconds = created + 604800, ephemeralPublicKey = byteArrayOf(1), ciphertext = byteArrayOf(1), signature = byteArrayOf(1))
    @Test fun relaysFreshCircleEnvelope() { assertTrue(RelayRules.shouldRelay(env(), 2000, emptySet(), true, true, true)) }
    @Test fun dropsAtHopCapAndDuplicatesAndExpired() {
        assertFalse(RelayRules.shouldRelay(env(hops = 5), 2000, emptySet(), true, true, true))
        assertFalse(RelayRules.shouldRelay(env(), 2000, setOf("e1"), true, true, true))
        assertFalse(RelayRules.shouldRelay(env(), 1000 + 604801, emptySet(), true, true, true)) }
    @Test fun paddingBuckets() { assertEquals(256, Padding.bucketFor(10)); assertEquals(4096, Padding.bucketFor(2000)) }
}
