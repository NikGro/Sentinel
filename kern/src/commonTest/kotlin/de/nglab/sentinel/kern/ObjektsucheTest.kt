package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.lage.LageStand
import de.nglab.sentinel.kern.lage.Objektsuche
import de.nglab.sentinel.kern.modell.Fahnder
import de.nglab.sentinel.kern.modell.Position
import de.nglab.sentinel.kern.modell.Versioniert
import kotlin.test.Test
import kotlin.test.assertEquals

class ObjektsucheTest {
    @Test
    fun liveNurMitFrischerPositionUndOnline() {
        val stand = LageStand(
            ichId = "ich",
            fahnder = mapOf(
                "a" to Versioniert("a", data = Fahnder("Anna", "Adler", "PK 1")),
                "b" to Versioniert("b", data = Fahnder("Bernd", "Adlerauge", "PK 1")),
            ),
            positionen = mapOf("a" to Position(53.0, 10.0, 1_000_000), "b" to Position(53.0, 10.0, 1_000_000 - 600_000)),
            online = setOf("a", "b"),
        )
        val t = Objektsuche.treffer(stand, "adler", 1_000_000 + 30_000)
        assertEquals(listOf("Adler" to true, "Adlerauge" to false), t.map { it.titel to it.live })
        assertEquals(emptyList(), Objektsuche.treffer(stand, "", 0))
    }
}
