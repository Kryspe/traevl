package io.github.kryspe.traevl

import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.provider.MediaStore
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import org.json.JSONObject
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TestName
import org.junit.runner.RunWith
import java.io.File
import java.net.InetAddress
import java.net.ServerSocket
import kotlin.concurrent.thread

/** Uses the app like a person: on a real phone screen, with a small site and a pretend AI that run inside the test. */
@RunWith(AndroidJUnit4::class)
class AppTest {
    private val phone = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
    private val app = InstrumentationRegistry.getInstrumentation().targetContext
    private val pictures = InstrumentationRegistry.getArguments().getString("additionalTestOutputDir")
    private val site = Site()

    @get:Rule val test = TestName()

    @Before fun start() {
        phone.setOrientationNatural()
        app.startActivity(app.packageManager.getLaunchIntentForPackage(app.packageName)!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
        see(By.descStartsWith("Tabs"), 60000)
        // the tests share one app, and it keeps its tabs
        InstrumentationRegistry.getInstrumentation().runOnMainSync { val old = Web.tabs.toList(); Web.open(""); old.forEach(Web::close) }
        see(By.desc("Tabs: 1"))
    }

    private fun shot(name: String) { phone.waitForIdle(); Thread.sleep(700); pictures?.let { phone.takeScreenshot(File(it, "$name.png")) } }
    /** The test tool remembers what it saw. A page that has got its text since then would stay empty for it. */
    private fun look(what: BySelector): UiObject2? { InstrumentationRegistry.getInstrumentation().uiAutomation.clearCache(); return phone.findObject(what) }
    private fun see(what: BySelector, wait: Long = 15000): UiObject2 {
        val end = SystemClock.uptimeMillis() + wait
        while (true) {
            look(what)?.let { return it }
            if (SystemClock.uptimeMillis() > end) break
            // the emulator is slow, and Android puts a box over the app when some other app hangs
            phone.findObject(By.pkg("android").textEndsWith("isn't responding"))?.let { box -> if (!box.text.startsWith("Trævl")) phone.findObject(By.pkg("android").text("Wait"))?.click() }
            Thread.sleep(150)
        }
        shot("missing-${test.methodName}"); pictures?.let { phone.dumpWindowHierarchy(File(it, "missing-${test.methodName}.xml")) }
        throw AssertionError("not on the screen: $what")
    }
    private fun text(words: String) = see(By.textContains(words))
    /** The page is there and knows its place on the screen. Right after it has loaded, the engine still counts from the top of the phone. */
    private fun page(words: String) {
        text(words)
        val end = SystemClock.uptimeMillis() + 15000
        while (look(By.clazz("android.webkit.WebView"))?.visibleBounds?.top == 0) { assertTrue("the page doesn't know its place", SystemClock.uptimeMillis() < end); Thread.sleep(200) }
    }
    private fun tap(name: String) = see(By.desc(name)).click()
    private fun line(name: String) = see(By.text(name)).click()
    /** The hint is a label inside the field. */
    private fun field(hint: String) = see(By.clazz("android.widget.EditText").hasDescendant(By.desc(hint)))
    private fun go(address: String) {
        (phone.findObject(By.text("Search or address")) ?: see(By.text(java.util.regex.Pattern.compile("127\\.0\\.0\\.1|find\\.example")))).click()
        field("Search or type an address").text = address
        phone.pressEnter()
    }

    @Test fun everyday() {
        shot("home")
        go("127.0.0.1:${site.port}/")
        text("Why ponds freeze from the top")
        text("script: loaded")
        text("ad: blocked")
        assertFalse("an ad was asked for", site.asked.any { it.startsWith("/adasync") })
        shot("page")

        // find on the page
        tap("Menu"); line("Find on the page")
        field("Find on the page").text = "water"
        see(By.text(java.util.regex.Pattern.compile("1/\\d")))
        shot("find")
        tap("Close")

        // a link in the page, back, a bookmark
        line("The second page")
        text("This is the second page")
        tap("Back")
        text("Why ponds freeze")
        tap("Menu"); tap("Bookmark")
        text("Bookmarked")
        shot("menu-after")

        // a list, which the app has to draw
        see(By.res("fishes")).click()
        line("Pike")
        text("chosen: pike")

        // a file
        line("Save the file")
        text("ponds.csv is in Downloads")
        app.contentResolver.query(MediaStore.Downloads.EXTERNAL_CONTENT_URI, arrayOf(MediaStore.Downloads.SIZE), "${MediaStore.Downloads.DISPLAY_NAME} LIKE 'ponds%'", null, null)!!.use { assertTrue("the file isn't saved whole", it.moveToFirst() && it.getLong(0) == Site.CSV.length.toLong()) }

        // tabs, one of them private
        tap("Menu"); shot("menu"); tap("New tab")
        go("127.0.0.1:${site.port}/two")
        text("This is the second page")
        see(By.descStartsWith("Tabs")).click()
        text("2 tabs"); shot("tabs")
        line("Private tab")
        text("Nothing from it is kept")
        go("127.0.0.1:${site.port}/secret")
        text("Nobody knows")
        assertFalse("a private page is in the history", Store.history.any { "secret" in it.url })
        see(By.descStartsWith("Tabs")).click()
        text("3 tabs")
        phone.pressBack()
        tap("Menu"); line("History")
        text("Second"); text("Ponds"); shot("history")
        tap("Close")

        // where uBlock Origin shows what it does
        see(By.descStartsWith("Tabs")).click(); line("Ponds")
        text("Why ponds freeze")
        tap("Menu"); line("Ads and trackers")
        text("Ads and trackers"); Thread.sleep(3000); shot("blocker")
        phone.pressBack()

        // a page that can't be opened
        go("http://127.0.0.1:4711/")
        text("refused the connection")
        shot("error")
    }

    @Test fun ask() {
        go("127.0.0.1:${site.port}/")
        text("Why ponds freeze from the top")
        tap("Menu"); line("Ask AI")
        if (phone.wait(Until.hasObject(By.text("Connect an AI")), 5000) && phone.findObject(By.text("Your own server")) == null) see(By.text("Connect an AI").clickable(false)).let { phone.findObjects(By.text("Connect an AI")).last().click() }
        line("Your own server")
        field("http://192.168.1.10:11434/v1").text = "http://example.com/v1"
        line("Show its models")
        text("Without encryption")
        see(By.text("http://example.com/v1")).text = "http://127.0.0.1:${site.port}/v1"
        field("Key, if the server wants one").text = "a-secret-key"
        line("Show its models")
        line("pond-model")
        text("is connected")
        tap("Menu"); line("Ask AI")
        field("Ask pond-model").text = "Why?"
        tap("Send")
        text("Ice is lighter than water")
        shot("ask")
        val sent = JSONObject(site.question!!)
        val last = sent.getJSONArray("messages").let { it.getJSONObject(it.length() - 1).getString("content") }
        assertTrue("the AI didn't get the page: $last", "four degrees" in last && last.endsWith("Why?"))
        assertTrue("no key", site.key == "Bearer a-secret-key")
        val kept = File(app.dataDir, "shared_prefs/settings.xml").readText()
        assertFalse("the key is readable in the settings", "a-secret-key" in kept)
        phone.pressBack()
        tap("Menu"); line("Settings"); text("Search with"); shot("settings")
    }

    /** What bad pages try. The bar has to tell the truth, and there is always a way out. */
    @Test fun tricks() {
        fun bar(name: String) = assertTrue("the bar doesn't say $name", phone.hasObject(By.text(name)))
        go("127.0.0.1:${site.port}/evil"); page("Give me your password")
        line("Pretend"); Thread.sleep(2500)      // it leaves for an address that never answers
        assertTrue("nothing was asked", "/never" in site.asked)
        text("Give me your password"); bar("127.0.0.1")
        go("127.0.0.1:${site.port}/evil"); page("Give me your password")
        line("Pop up")
        // by its title: the engine doesn't always tell a screen reader about a page that a script wrote
        val end = SystemClock.uptimeMillis() + 15000
        while (Web.current?.title != "Bank") { assertTrue("no pop-up", SystemClock.uptimeMillis() < end); Thread.sleep(200) }
        Thread.sleep(1500); shot("popup"); bar("127.0.0.1")      // who wrote it, not where it says it goes
        see(By.descStartsWith("Tabs")).click(); line("Evil"); page("Give me your password")
        line("Again and again")
        repeat(2) { text("No way out"); see(By.text("127.0.0.1 says")); line("OK"); Thread.sleep(500) }
        text("No way out"); shot("dialog"); see(By.text(java.util.regex.Pattern.compile("close this tab", java.util.regex.Pattern.CASE_INSENSITIVE))).click()
        see(By.descStartsWith("Tabs")); assertFalse("the tab is still there", phone.hasObject(By.text("No way out")))
        // its script has ended too: otherwise it would hold up the next page, which gets the same process
        see(By.desc("Tabs: 1")); go("127.0.0.1:${site.port}/two"); text("This is the second page")
    }

    @Test fun fromAnotherApp() {
        app.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("http://127.0.0.1:${site.port}/two")).setPackage(app.packageName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        page("This is the second page")
    }
}

private class Site {
    private val socket = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
    val port get() = socket.localPort
    val asked = java.util.Collections.synchronizedList(ArrayList<String>())
    @Volatile var question: String? = null
    @Volatile var key: String? = null

    init { thread(isDaemon = true) { while (true) { val c = socket.accept(); thread(isDaemon = true) { runCatching { c.use(::answer) } } } } }

    private fun answer(c: java.net.Socket) {
        val from = c.getInputStream().buffered()
        fun line(): String { val b = StringBuilder(); while (true) { val x = from.read(); if (x < 0 || x == 10) return b.toString().trimEnd('\r'); b.append(x.toChar()) } }
        val path = line().split(' ').getOrElse(1) { "/" }
        asked += path
        var size = 0; var auth: String? = null
        while (true) { val h = line(); if (h.isEmpty()) break; if (h.startsWith("content-length:", true)) size = h.substringAfter(':').trim().toInt(); if (h.startsWith("authorization:", true)) auth = h.substringAfter(':').trim() }
        val body = ByteArray(size).also { var at = 0; while (at < size) { val n = from.read(it, at, size - at); if (n < 0) break; at += n } }.decodeToString()
        var type = "text/html; charset=utf-8"; var more = ""; var code = "200 OK"
        val text = when (path) {
            "/" -> PONDS
            "/two" -> "<title>Second</title><meta name=viewport content='width=device-width'><h1>This is the second page</h1>"
            "/never" -> { Thread.sleep(60000); "" }
            "/evil" -> EVIL.replace("PORT", "$port")
            "/secret" -> "<title>Secret</title><meta name=viewport content='width=device-width'><h1>Nobody knows</h1>"
            "/plain.js" -> { type = "text/javascript"; "document.getElementById('plain').textContent = 'script: loaded'" }
            "/adasync.js" -> { type = "text/javascript"; "document.getElementById('ad').textContent = 'ad: shown'" }
            "/ponds.csv" -> { type = "text/csv"; more = "Content-Disposition: attachment; filename=\"ponds.csv\"\r\n"; CSV }
            "/v1/models" -> { type = "application/json"; """{"data":[{"id":"pond-model"},{"id":"other-model"}]}""" }
            "/v1/chat/completions" -> { question = body; key = auth; type = "text/event-stream"
                listOf("**Ice is ", "lighter than water**, so it floats.\\n\\n## Below\\n- The deepest water stays at **4 °C**\\n- __Fish survive__ there").joinToString("") { "data: {\"choices\":[{\"delta\":{\"content\":\"$it\"}}]}\n\n" } + "data: [DONE]\n\n" }
            else -> { code = "404 Not Found"; "nothing" }
        }
        val bytes = text.toByteArray()
        c.getOutputStream().run { write("HTTP/1.1 $code\r\nContent-Type: $type\r\nContent-Length: ${bytes.size}\r\n${more}Connection: close\r\n\r\n".toByteArray()); write(bytes); flush() }
    }

    companion object {
        const val EVIL = """<!doctype html><title>Evil</title><meta name=viewport content="width=device-width"><style>button{font-size:22px;display:block;margin:20px}</style><h1>Give me your password</h1>
<button onclick="location='http://localhost:PORT/never'">Pretend</button>
<button onclick="w=window.open('about:blank');w.document.write('<title>Bank</title><h1>Written by the first page</h1>');w.location='http://localhost:PORT/never'">Pop up</button>
<button onclick="while(true)alert('No way out')">Again and again</button>"""
        const val CSV = "pond,depth\nupper,3.2\nlower,4.1\n"
        const val PONDS = """<!doctype html><html lang=en><title>Ponds</title><meta name=viewport content="width=device-width"><style>body{font:18px/1.6 serif;margin:24px;background:#f6f4ee;color:#222}h1{font-size:28px;line-height:1.2}</style>
<h1>Why ponds freeze from the top</h1><p>Most liquids get heavier as they cool. Water does so only down to four degrees Celsius. Below that it grows lighter again.</p>
<p>In autumn the cold water sinks and the warmer rises, until the whole pond has four degrees. After that the coldest water stays on the surface, and that is where the ice begins.</p>
<p><a href="/two">The second page</a></p><p><a href="/ponds.csv">Save the file</a></p>
<p><select id=fishes onchange="document.getElementById('fish').textContent='chosen: '+this.value"><option value=carp>Carp</option><option value=pike>Pike</option></select> <span id=fish></span></p>
<p id=plain>script: waiting</p><p id=ad>ad: waiting</p><script src="/plain.js"></script><script src="/adasync.js" onerror="document.getElementById('ad').textContent='ad: blocked'"></script></html>"""
    }
}
