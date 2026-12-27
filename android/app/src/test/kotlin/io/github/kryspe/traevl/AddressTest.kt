package io.github.kryspe.traevl

import org.junit.Assert.assertEquals
import org.junit.Test

class AddressTest {
    private val s = "https://find.example/?q=%s"

    @Test fun addressesAndWords() {
        for ((typed, url) in listOf(
            "example.com" to "https://example.com", " Example.com/a b " to "https://find.example/?q=Example.com%2Fa+b", "example.com:8080/x" to "https://example.com:8080/x",
            "localhost:3000" to "http://localhost:3000", "192.168.1.1" to "http://192.168.1.1", "nas.lan/x" to "http://nas.lan/x", "[::1]:80/" to "http://[::1]:80/", "http://a.cz" to "http://a.cz",
            "?example.com" to "https://find.example/?q=example.com", "3.14" to "https://find.example/?q=3.14", "what is c++" to "https://find.example/?q=what+is+c%2B%2B",
            "javascript:alert(1)" to "https://find.example/?q=javascript%3Aalert%281%29", "file:///etc/hosts" to "https://find.example/?q=file%3A%2F%2F%2Fetc%2Fhosts", "háčky.cz" to "https://háčky.cz",
        )) assertEquals(typed, url, Address.toUrl(typed, s))
    }

    @Test fun whoseItIs() {
        assertEquals("evil.example", Address.shown("https://bank.example@evil.example/"))
        assertEquals("xn--pple-43d.com", Address.shown("https://www.аpple.com/"))
        assertEquals("a.example", Address.shown("https://www.a.example:8080/x?y#z"))
        assertEquals("blob:https://evil.example/1", Address.shown("blob:https://evil.example/1"))
    }
}
