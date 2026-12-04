package de.nglab.sentinel.kern.oepnv

import kotlin.test.Test
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull

class LiveBewegungTest {
    @Test
    fun fahrzeugBewegtSichZwischenZweiHalten() {
        val live = OepnvLive()
        val t0 = 1_800_000_000_000L
        val a = LiveHalt("A", "a", 53.550, 9.990)
        val b = LiveHalt("B", "b", 53.555, 10.000)
        live.setzen(listOf(LiveAbschnitt("t", "U3", "SUBWAY", a, b, dep = t0, arr = t0 + 120_000,
            path = listOf(listOf(53.550, 9.990), listOf(53.5525, 9.995), listOf(53.555, 10.000)))))
        val s = live.abschnitt("t")!!
        val p1 = assertNotNull(live.position(s, t0 + 20_000))
        val p2 = assertNotNull(live.position(s, t0 + 60_000))
        val p3 = assertNotNull(live.position(s, t0 + 100_000))
        println("POS $p1 $p2 $p3")
        assertNotEquals(p1, p2)
        assertNotEquals(p2, p3)
    }
}
