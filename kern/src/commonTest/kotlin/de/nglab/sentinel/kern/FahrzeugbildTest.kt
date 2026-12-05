package de.nglab.sentinel.kern

import de.nglab.sentinel.kern.oepnv.Fahrzeugbild
import de.nglab.sentinel.kern.oepnv.Fahrzeugstil
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class FahrzeugbildTest {
    @Test
    fun nameUndZerlegen() {
        val n = Fahrzeugbild.name(Fahrzeugstil.Takt, "bus", "#E2001A", "M5")
        assertEquals("fz|t|bus|#E2001A|M5", n)
        val t = Fahrzeugbild.zerlegen(n)!!
        assertEquals(Fahrzeugstil.Takt, t.stil)
        assertEquals("bus", t.art)
        assertEquals("bus.fill", t.sf)
        assertEquals("directions_bus", t.material)
        assertNull(Fahrzeugbild.zerlegen("schild-#FFFFFF"))
    }

    @Test
    fun sBahnRundUndU3Hell() {
        assertTrue(Fahrzeugbild.zerlegen(Fahrzeugbild.name(Fahrzeugstil.Schild, "train", "#00A651", "S1"))!!.rund)
        assertTrue(Fahrzeugbild.zerlegen(Fahrzeugbild.name(Fahrzeugstil.Schild, "subway", "#FFDD00", "U3"))!!.hell)
    }
}
