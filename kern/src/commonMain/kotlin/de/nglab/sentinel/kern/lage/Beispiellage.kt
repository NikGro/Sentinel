package de.nglab.sentinel.kern.lage

/**
 * Beispiel-Lage für Oberflächentests und Bildschirmfotos (Startargument `-demo` in Debug-Builds), auf iOS und Android
 * gleich und inhaltlich wie in der früheren iOS-App. Wird ohne Server direkt in die [Lage] gespeist.
 */
object Beispiellage {
    const val ICH = "demo-ich"
    const val SERVER = "https://demo.invalid"
    /** Kartenstil und Kacheln (öffentlich) für die Beispiellage, damit Bildschirmfotos die echte Karte zeigen. */
    const val KARTE = "https://sentinel.ng-lab.de"

    fun laden(lage: Lage, jetztMs: Long) {
        lage.verbinden(ICH, Sender { true })
        lage.empfangen(json(jetztMs))
    }

    fun json(ts: Long): String {
        fun fahnder(id: String, name: String, spitz: String, art: String = "fuss", fahrzeug: String = "null", oepnv: String = "null") =
            """{"id":"$id","rev":1,"updatedAt":$ts,"updatedBy":"$id","data":{"name":"$name","spitzname":"$spitz","dienststelle":"PK 35","telefon":"+49 170 0000000","fotoBlob":null,"aktiv":true,"fortbewegung":"$art","fahrzeugId":$fahrzeug,"oepnv":$oepnv}}"""
        fun objekt(id: String, typ: String, titel: String, farbe: String, punkte: String, zeit: String = "null") =
            """{"id":"$id","rev":1,"updatedAt":$ts,"updatedBy":"zentrale","data":{"layerId":"lage","typ":"$typ","titel":"$titel","notiz":"","farbe":"$farbe","symbol":"","punkte":$punkte,"radius":null,"wert":null,"zeit":$zeit,"trackerId":null}}"""
        fun ort(id: String, lat: Double, lon: Double) = """{"id":"$id","p":{"lat":$lat,"lon":$lon,"ts":$ts,"acc":5}}"""
        val u3 = """{"linienId":"1","linie":"U3","richtung":"Barmbek"}"""
        return """
        {"t":"snapshot","self":{"id":"$ICH","role":"fahnder"},"server":{"version":"demo","routing":true},
         "online":["$ICH","m2","m3"],
         "members":[${fahnder(ICH, "Anna Beispiel", "Falke")},${fahnder("m2", "Ben Muster", "Adler", art = "oepnv", oepnv = u3)},${fahnder("m3", "Cem Probe", "Bussard", art = "fahrzeug", fahrzeug = "\"v1\"")}],
         "vehicles":[{"id":"v1","rev":1,"updatedAt":$ts,"updatedBy":"m3","data":{"funkrufname":"P 35/24","bezeichnung":"Golf grau","kennzeichen":"HH AB 1234","beschreibung":"Dachreling","fotoBlob":null,"trackerId":null,"aktiv":true,"abgestellt":null}},
                     {"id":"v2","rev":1,"updatedAt":$ts,"updatedBy":"m2","data":{"funkrufname":"P 35/31","bezeichnung":"Passat schwarz","kennzeichen":"HH CD 567","beschreibung":"","fotoBlob":null,"trackerId":null,"aktiv":true,"abgestellt":{"lat":53.5489,"lon":9.9872,"ts":${ts - 600_000}}}}],
         "annotations":[${objekt("o1", "marker", "Treffpunkt", "#FF453A", """[{"lat":53.5511,"lon":9.9937}]""")},
                        ${objekt("o2", "flaeche", "Innenhof", "#0A84FF", """[{"lat":53.5522,"lon":9.9965},{"lat":53.5522,"lon":9.9992},{"lat":53.5508,"lon":9.9990},{"lat":53.5509,"lon":9.9963}]""")},
                        ${objekt("o4", "fahndungsraum", "Letzte Sichtung", "#C97C7C", """[{"lat":53.5541,"lon":9.9978}]""", zeit = "${ts - 9 * 60_000}")}],
         "targets":[{"id":"t1","rev":3,"updatedAt":$ts,"updatedBy":"m2","data":{"art":"person","bezeichnung":"","vorname":"Max","nachname":"Mustermann","geburtsdatum":"1990-05-04","geburtsort":"Hamburg","staatsangehoerigkeit":"deutsch","anschrift":"Musterstraße 1, 20095 Hamburg","merkmale":"","fotoBlob":null,"kennzeichen":"","fahrzeugBeschreibung":"","fahrzeugFotoBlob":null,"sachverhalt":"","hinweise":"ca. 1,80 m, schlank, dunkle kurze Haare, schwarze Jacke.\n\nBeispielsachverhalt für die Vorschau. Eigensicherung beachten. Aufenthalt feststellen.","massnahmen":"","trackerId":null,"standort":{"lat":53.5532,"lon":9.9921,"ts":$ts}}},
                    {"id":"t2","rev":1,"updatedAt":$ts,"updatedBy":"m2","data":{"art":"objekt","bezeichnung":"Wohnung Musterstraße","anschrift":"Mönckebergstraße 7, 20095 Hamburg","standort":{"lat":53.5506,"lon":9.9990,"ts":$ts}}}],
         "trackers":[],
         "instanz":"haupt",
         "instances":[{"id":"haupt","rev":1,"updatedAt":1,"updatedBy":"system","data":{"name":"KSOD","art":"einsatz","beschreibung":"","mitglieder":["$ICH"],"erstelltVon":""}}],
         "layers":[{"id":"lage","rev":1,"updatedAt":1,"updatedBy":"system","data":{"name":"Lage","art":"lage","status":"live","beschreibung":""}},
                   {"id":"dauerhaft","rev":1,"updatedAt":1,"updatedBy":"system","data":{"name":"Dauerhafte Orte","art":"dauerhaft","status":"live","beschreibung":""}}],
         "rooms":[],"messages":[],
         "operation":{"funkkanal":"4711","titel":"Beispiellage","hinweise":"Nur Vorschau.","a":{"memberId":"m2","seit":${ts - 4 * 60_000}},"ueberschlagen":{"teilnehmer":[],"zuweisungen":{},"naechste":[{"name":"Mönckebergstraße","lat":53.5506,"lon":9.9990},{"name":"Steinstraße","lat":53.5502,"lon":10.0034}]},"rev":1},
         "positions":[${ort(ICH, 53.5499, 9.9951)},${ort("m2", 53.5532, 9.9921)},${ort("m3", 53.5478, 9.9989)}],
         "trackerPositions":[]}
        """.trimIndent()
    }
}
