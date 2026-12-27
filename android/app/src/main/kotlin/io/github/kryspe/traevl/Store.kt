package io.github.kryspe.traevl

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class Page(val url: String, val title: String, val at: Long = 0)

/** Settings, history and bookmarks. Everything stays in the app's own folder. */
object Store {
    private lateinit var dir: File
    private lateinit var prefs: android.content.SharedPreferences
    private val disk = Executors.newSingleThreadExecutor()
    val history = mutableStateListOf<Page>()
    val bookmarks = mutableStateListOf<Page>()

    val searches = listOf(
        "DuckDuckGo" to "https://duckduckgo.com/?q=%s", "Brave Search" to "https://search.brave.com/search?q=%s", "Startpage" to "https://www.startpage.com/sp/search?query=%s",
        "Ecosia" to "https://www.ecosia.org/search?q=%s", "Google" to "https://www.google.com/search?q=%s", "Seznam" to "https://search.seznam.cz/?q=%s",
    )
    var search by mutableStateOf("DuckDuckGo"); private set
    var look by mutableStateOf("Black"); private set
    var keepHistory by mutableStateOf(true); private set
    var service by mutableStateOf(""); private set
    val searchUrl get() = searches.toMap()[search] ?: searches[0].second

    fun open(context: Context) {
        if (::dir.isInitialized) return
        dir = context.filesDir
        prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        search = prefs.getString("search", search)!!
        look = prefs.getString("look", look)!!
        keepHistory = prefs.getBoolean("history", true)
        service = prefs.getString("service", "")!!
        history += pages("history.json")
        bookmarks += pages("bookmarks.json")
        File(context.cacheDir, "uploads").deleteRecursively()   // copies for pages that are gone
    }

    private fun put(change: android.content.SharedPreferences.Editor.() -> Unit) = prefs.edit().apply(change).apply()
    fun chooseSearch(name: String) { search = name; put { putString("search", name) } }
    fun chooseLook(name: String) { look = name; put { putString("look", name) } }
    fun chooseService(id: String) { service = id; put { putString("service", id) } }
    fun chooseHistory(on: Boolean) { keepHistory = on; put { putBoolean("history", on) }; if (!on) clearHistory() }
    fun text(name: String) = prefs.getString(name, "")!!
    fun setText(name: String, value: String) = put { putString(name, value) }

    // files are written one after another, and the old one stays until the new one is complete
    fun read(name: String): String? = runCatching { AtomicFile(File(dir, name)).readFully().decodeToString() }.getOrNull()
    fun write(name: String, text: String) = disk.execute {
        val file = AtomicFile(File(dir, name))
        val out = runCatching { file.startWrite() }.getOrNull() ?: return@execute
        runCatching { out.write(text.toByteArray()) }.onSuccess { file.finishWrite(out) }.onFailure { file.failWrite(out) }
    }

    private fun pages(name: String): List<Page> = runCatching {
        val all = JSONArray(read(name) ?: "[]")
        List(all.length()) { all.getJSONObject(it).run { Page(getString("url"), optString("title"), optLong("at")) } }
    }.getOrDefault(emptyList())
    private fun save(name: String, pages: List<Page>) = write(name, JSONArray(pages.map { JSONObject().put("url", it.url).put("title", it.title).put("at", it.at) }).toString())

    fun visit(url: String, title: String) {
        if (!keepHistory || !url.startsWith("http")) return
        history.removeAll { it.url == url }
        history.add(0, Page(url, title, System.currentTimeMillis()))
        while (history.size > 2000) history.removeAt(history.lastIndex)
        save("history.json", history)
    }
    fun name(url: String, title: String) {
        val i = history.indexOfFirst { it.url == url }
        if (i >= 0 && history[i].title != title) { history[i] = history[i].copy(title = title); save("history.json", history) }
    }
    fun forget(page: Page) { history.removeAll { it.url == page.url }; save("history.json", history) }
    fun clearHistory() { history.clear(); save("history.json", history) }
    fun mark(url: String, title: String) {
        if (!bookmarks.removeAll { it.url == url }) bookmarks.add(0, Page(url, title.ifBlank { url }))
        save("bookmarks.json", bookmarks)
    }

    fun suggest(words: String): List<Page> {
        val all = words.lowercase().split(' ').filter { it.isNotBlank() }
        if (all.isEmpty()) return bookmarks.take(8)
        return (bookmarks + history).distinctBy { it.url }.filter { p -> all.all { it in p.url.lowercase() || it in p.title.lowercase() } }.take(8)
    }

    // AI keys: encrypted with a key that never leaves the phone's security chip
    private fun secret(): SecretKey {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keys.getKey("ai", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder("ai", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
            generateKey()
        }
    }
    fun setKey(place: String, key: String) {
        if (key.isEmpty()) return put { remove("key $place") }
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, secret()) }
        val all = c.iv + c.doFinal(key.toByteArray())
        put { putString("key $place", Base64.encodeToString(all, Base64.NO_WRAP)) }
    }
    fun key(place: String): String = runCatching {
        val all = Base64.decode(prefs.getString("key $place", null) ?: return "", Base64.NO_WRAP)
        Cipher.getInstance("AES/GCM/NoPadding").run { init(Cipher.DECRYPT_MODE, secret(), GCMParameterSpec(128, all, 0, 12)); doFinal(all, 12, all.size - 12).decodeToString() }
    }.getOrDefault("")
}
