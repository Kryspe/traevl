package io.github.kryspe.traevl

import android.content.ContentValues
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import android.webkit.URLUtil
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject
import org.mozilla.geckoview.AllowOrDeny
import org.mozilla.geckoview.ContentBlocking
import org.mozilla.geckoview.GeckoResult
import org.mozilla.geckoview.GeckoRuntime
import org.mozilla.geckoview.GeckoRuntimeSettings
import org.mozilla.geckoview.GeckoSession
import org.mozilla.geckoview.GeckoSessionSettings
import org.mozilla.geckoview.StorageController
import org.mozilla.geckoview.WebExtension
import org.mozilla.geckoview.WebRequestError
import org.mozilla.geckoview.WebResponse
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread

/** [url] is the address of what is on the screen, not of what is still on its way: otherwise a page could stand under a foreign name. */
class Tab(val priv: Boolean, url: String, title: String, var saved: String? = null) {
    var session by mutableStateOf<GeckoSession?>(null)
    var url by mutableStateOf(url)
    var title by mutableStateOf(title)
    var progress by mutableIntStateOf(100)
    var back by mutableStateOf(false)
    var forward by mutableStateOf(false)
    var desktop by mutableStateOf(false)
    var blocked by mutableStateOf("")
    var full by mutableStateOf(false)
    var used = System.currentTimeMillis()
    var port: WebExtension.Port? = null
    var blocker: (() -> Unit)? = null
    /** Windows that the page opened in a row, and when the last one was closed. */
    var windows = 0
    var closed = 0L
    /** Set while the tab is on its way out of such a page. */
    var leaving: (() -> Unit)? = null
    /** Copies of files that the page got. */
    val copies = mutableListOf<java.io.File>()
    val home get() = url.isEmpty()
}

/** The engine, its extensions and the tabs. Lives as long as the process. */
object Web {
    private val main = Handler(Looper.getMainLooper())
    private var runtime: GeckoRuntime? = null
    private var blocker: WebExtension? = null
    private var reader: WebExtension? = null
    private val waiting = HashMap<Int, (String?) -> Unit>()
    private val count = AtomicInteger()
    var activity: MainActivity? = null
    val tabs = mutableStateListOf<Tab>()
    var current by mutableStateOf<Tab?>(null); private set
    var ready by mutableStateOf(false); private set
    /** uBlock Origin's own window. */
    var popup by mutableStateOf<GeckoSession?>(null)
    /** Whether nothing can be blocked, because uBlock Origin didn't start. */
    var bare by mutableStateOf(false); private set

    fun start(host: MainActivity) {
        activity = host
        if (runtime != null) return
        val blocking = ContentBlocking.Settings.Builder()
            .enhancedTrackingProtectionLevel(ContentBlocking.EtpLevel.STRICT)
            .cookieBehavior(ContentBlocking.CookieBehavior.ACCEPT_FIRST_PARTY_AND_ISOLATE_OTHERS)
            .cookieBehaviorPrivateMode(ContentBlocking.CookieBehavior.ACCEPT_FIRST_PARTY_AND_ISOLATE_OTHERS)
            .safeBrowsing(ContentBlocking.SafeBrowsing.NONE)   // it asks Google. uBlock Origin has lists of its own for bad sites
            .queryParameterStrippingEnabled(true)
            .build()
        val settings = GeckoRuntimeSettings.Builder()
            .contentBlocking(blocking).globalPrivacyControlEnabled(true).aboutConfigEnabled(false).loginAutofillEnabled(true)
            .preferredColorScheme(if (Store.look == "Light") GeckoRuntimeSettings.COLOR_SCHEME_LIGHT else GeckoRuntimeSettings.COLOR_SCHEME_DARK)
            .build()
        val r = GeckoRuntime.create(host.applicationContext, settings)
        runtime = r
        // tests read pages the way a screen reader does. In the app that people get, the engine sees by itself whether one is on
        if ((host.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) r.settings.forceEnableAccessibility = true
        // no page before the blocker: otherwise the first one would load with all its ads
        extension("ublock", "uBlock0@raymondhill.net") { ext ->
            blocker = ext
            bare = ext == null
            ext?.setActionDelegate(object : WebExtension.ActionDelegate {
                override fun onBrowserAction(e: WebExtension, s: GeckoSession?, a: WebExtension.Action) { usual = { a.click() } }
                override fun onTogglePopup(e: WebExtension, a: WebExtension.Action) = showPopup()
                override fun onOpenPopup(e: WebExtension, a: WebExtension.Action) = showPopup()
            })
            ext?.tabDelegate = object : WebExtension.TabDelegate {
                override fun onNewTab(source: WebExtension, d: WebExtension.CreateTabDetails): GeckoResult<GeckoSession> {
                    main.post { hidePopup() }
                    return GeckoResult.fromValue(adopt(Tab(false, "about:blank", "uBlock Origin")).session)
                }
                override fun onOpenOptionsPage(source: WebExtension) { hidePopup(); showLists() }
            }
            extension("page", "page@traevl") { page -> reader = page; ready = true; restore() }
        }
    }

    private fun extension(folder: String, id: String, then: (WebExtension?) -> Unit) {
        val control = runtime!!.webExtensionController
        control.ensureBuiltIn("resource://android/assets/extensions/$folder/", id).accept({ ext ->
            if (ext == null) then(null) else control.setAllowedInPrivateBrowsing(ext, true).accept({ main.post { then(it ?: ext) } }, { main.post { then(ext) } })
        }, { e -> android.util.Log.e("traevl", "$folder doesn't start", e); main.post { then(null) } })
    }

    private fun showPopup(): GeckoResult<GeckoSession> = GeckoResult.fromValue(GeckoSession().also { it.open(runtime!!); popup = it })
    private var usual: (() -> Unit)? = null
    fun showBlocker(tab: Tab) { (tab.blocker ?: usual)?.invoke() }
    fun showLists() { blocker?.metaData?.optionsPageUrl?.let { url -> tabs.add(Tab(false, url, "uBlock Origin")); select(tabs.last()) } }
    fun hidePopup() { popup?.close(); popup = null }

    // tabs

    fun open(typed: String, priv: Boolean = false, behind: Boolean = false) {
        val tab = Tab(priv, if (typed.isEmpty()) "" else Address.toUrl(typed, Store.searchUrl), "")
        tabs.add(if (current in tabs) tabs.indexOf(current) + 1 else tabs.size, tab)
        if (behind) wake(tab) else select(tab)
        keep()
    }
    fun go(typed: String) {
        val tab = current ?: return open(typed)
        val to = Address.toUrl(typed, Store.searchUrl)
        tab.session?.let { return it.loadUri(to) }
        tab.url = to
        tab.saved = null
        select(tab)
    }
    /** A tab whose page has ended gets it back, with its history. */
    fun reload(tab: Tab) { tab.session?.reload() ?: select(tab) }
    fun back(tab: Tab) { tab.session?.goBack() ?: select(tab) }
    fun select(tab: Tab) {
        current?.takeIf { it != tab }?.session?.let { front(it, false) }
        current = tab
        tab.used = System.currentTimeMillis()
        wake(tab)
        tab.session?.let { front(it, true) }
        // shortcut: the eight used last stay loaded, whatever the phone's memory is. Android itself ends more when it needs to
        tabs.filter { it.session != null && it != tab }.sortedByDescending { it.used }.drop(7).forEach { sleep(it) }
        keep()
    }
    fun close(tab: Tab) {
        val at = tabs.indexOf(tab)
        sleep(tab)
        tabs.remove(tab)
        tab.copies.forEach { it.deleteRecursively() }
        if (current == tab) { current = null; tabs.getOrNull(at.coerceAtMost(tabs.lastIndex))?.let { select(it) } ?: open("") }
        keep()
    }

    /** Out of a page that opens one window after another. If its tab just closed, the script would run on without an end, and every page
     *  in the same process would stand still with it. So the page gives way to an empty one while its script still waits for the answer. */
    fun leave(tab: Tab, answer: () -> Unit) {
        val end = { if (tab.leaving != null) { tab.leaving = null; answer(); close(tab) } }
        tab.leaving = end
        tab.session?.loadUri("about:blank") ?: end()
        main.postDelayed(end, 3000)
    }

    /** Extensions have to know which tab is in front too. */
    fun front(session: GeckoSession, on: Boolean) { session.setActive(on); runtime?.webExtensionController?.setTabActive(session, on) }

    private fun sleep(tab: Tab) { tab.session?.close(); tab.session = null; tab.port = null }

    /** A tab gets its page only when somebody looks at it. */
    private fun wake(tab: Tab) {
        if (tab.session != null || tab.home || !ready) return
        val session = make(tab)
        session.open(runtime!!)
        val state = tab.saved?.let { runCatching { GeckoSession.SessionState.fromString(it) }.getOrNull() }
        if (state != null) session.restoreState(state) else session.loadUri(tab.url)
    }
    /** A tab for a page that the engine opens itself. */
    private fun adopt(tab: Tab): Tab {
        make(tab)
        tabs.add(if (current in tabs) tabs.indexOf(current) + 1 else tabs.size, tab)
        main.post { select(tab) }
        return tab
    }

    private fun make(tab: Tab): GeckoSession {
        val s = GeckoSession(GeckoSessionSettings.Builder().usePrivateMode(tab.priv).useTrackingProtection(true).suspendMediaWhenInactive(false)
            .userAgentMode(if (tab.desktop) GeckoSessionSettings.USER_AGENT_MODE_DESKTOP else GeckoSessionSettings.USER_AGENT_MODE_MOBILE).viewportMode(if (tab.desktop) GeckoSessionSettings.VIEWPORT_MODE_DESKTOP else GeckoSessionSettings.VIEWPORT_MODE_MOBILE).build())
        tab.session = s
        s.navigationDelegate = Navigation(tab)
        s.progressDelegate = object : GeckoSession.ProgressDelegate {
            override fun onPageStart(session: GeckoSession, url: String) { tab.progress = 5 }
            override fun onPageStop(session: GeckoSession, success: Boolean) { tab.progress = 100 }
            override fun onProgressChange(session: GeckoSession, progress: Int) { tab.progress = progress }
            override fun onSessionStateChange(session: GeckoSession, state: GeckoSession.SessionState) { tab.saved = state.toString(); keep() }
        }
        s.contentDelegate = object : GeckoSession.ContentDelegate {
            override fun onTitleChange(session: GeckoSession, title: String?) { tab.title = title ?: ""; if (!tab.priv) Store.name(tab.url, tab.title) }
            override fun onCloseRequest(session: GeckoSession) = close(tab)
            override fun onFullScreen(session: GeckoSession, full: Boolean) { tab.full = full; activity?.immerse(full) }
            override fun onExternalResponse(session: GeckoSession, response: WebResponse) = download(response)
            override fun onCrash(session: GeckoSession) = fell()
            override fun onKill(session: GeckoSession) = fell()
            private fun fell() = sleep(tab)
            override fun onContextMenu(session: GeckoSession, x: Int, y: Int, e: GeckoSession.ContentDelegate.ContextElement) { activity?.linkMenu(tab, e) }
        }
        s.promptDelegate = Prompts
        s.permissionDelegate = Permissions
        reader?.let { ext -> s.webExtensionController.setMessageDelegate(ext, object : WebExtension.MessageDelegate {
            override fun onConnect(port: WebExtension.Port) {
                tab.port = port
                port.setDelegate(object : WebExtension.PortDelegate {
                    override fun onPortMessage(message: Any, port: WebExtension.Port) { (message as? JSONObject)?.let { waiting.remove(it.optInt("id"))?.invoke(it.optString("text")) } }
                    override fun onDisconnect(port: WebExtension.Port) { if (tab.port == port) tab.port = null }
                })
            }
        }, "traevl") }
        blocker?.let { ext -> s.webExtensionController.setActionDelegate(ext, object : WebExtension.ActionDelegate {
            override fun onBrowserAction(e: WebExtension, session: GeckoSession?, a: WebExtension.Action) { tab.blocked = a.badgeText ?: ""; tab.blocker = { a.click() } }
            override fun onTogglePopup(e: WebExtension, a: WebExtension.Action) = showPopup()
            override fun onOpenPopup(e: WebExtension, a: WebExtension.Action) = showPopup()
        }) }
        return s
    }

    private class Navigation(val tab: Tab) : GeckoSession.NavigationDelegate {
        private var arrived = false; private var failed = false
        override fun onLocationChange(session: GeckoSession, url: String?, perms: List<GeckoSession.PermissionDelegate.ContentPermission>, byUser: Boolean) {
            if (url == "about:blank") tab.leaving?.let { main.post(it); return }
            if (url == null || url == "about:blank" && !arrived) return       // every tab begins empty
            if (failed && url.startsWith("data:")) { failed = false; return }     // our own page about an error
            arrived = true
            tab.url = url
            if (!tab.priv) Store.visit(url, tab.title)
            keep()
        }
        override fun onCanGoBack(session: GeckoSession, can: Boolean) { tab.back = can }
        override fun onCanGoForward(session: GeckoSession, can: Boolean) { tab.forward = can }
        override fun onLoadRequest(session: GeckoSession, request: GeckoSession.NavigationDelegate.LoadRequest): GeckoResult<AllowOrDeny> {
            val scheme = Uri.parse(request.uri).scheme?.lowercase() ?: ""
            if (scheme in setOf("http", "https", "about", "data", "blob", "moz-extension", "resource")) return GeckoResult.allow()
            // another app only after a touch, and only on the user's word
            if (request.hasUserGesture) activity?.offerApp(request.uri)
            return GeckoResult.deny()
        }
        override fun onNewSession(session: GeckoSession, uri: String): GeckoResult<GeckoSession> = GeckoResult.fromValue(adopt(Tab(tab.priv, "about:blank", "")).session)
        override fun onLoadError(session: GeckoSession, uri: String?, error: WebRequestError): GeckoResult<String> {
            val why = when (error.code) {
                WebRequestError.ERROR_UNKNOWN_HOST -> "There is no site with this address. Check it for typing errors."
                WebRequestError.ERROR_OFFLINE -> "The phone isn't connected to the internet."
                WebRequestError.ERROR_NET_TIMEOUT -> "The site didn't answer in time."
                WebRequestError.ERROR_CONNECTION_REFUSED -> "The site refused the connection."
                WebRequestError.ERROR_SECURITY_BAD_CERT, WebRequestError.ERROR_SECURITY_SSL -> "The site can't prove that it is what it says, so it wasn't opened. Somebody could be listening."
                else -> "The page can't be shown (${error.category}/${error.code})."
            }
            failed = true
            uri?.let { tab.url = it }
            val dark = Store.look != "Light"
            val html = "<meta name=viewport content='width=device-width'><style>body{font:17px/1.5 sans-serif;margin:22vh 28px;background:${if (dark) "#000" else "#f4fbf9"};color:${if (dark) "#e4fff8" else "#06211c"}}h1{font-size:22px}</style><h1>${Address.shown(uri ?: "").replace("<", "&lt;")}</h1><p>$why"
            return GeckoResult.fromValue("data:text/html;charset=utf-8;base64," + android.util.Base64.encodeToString(html.toByteArray(), android.util.Base64.NO_WRAP))
        }
    }

    fun desktop(tab: Tab) {
        tab.desktop = !tab.desktop
        sleep(tab)
        tab.saved = null
        select(tab)
    }

    /** The text of the page in front, or null when it can't be read. */
    fun text(tab: Tab, then: (String?) -> Unit) {
        val port = tab.port ?: return then(null)
        val id = count.incrementAndGet()
        waiting[id] = then
        port.postMessage(JSONObject().put("id", id))
        main.postDelayed({ waiting.remove(id)?.invoke(null) }, 4000)
    }

    private fun download(response: WebResponse) {
        val host = activity ?: return
        val body = response.body ?: return host.say("The file can't be downloaded")
        val type = response.headers.entries.find { it.key.equals("content-type", true) }?.value?.substringBefore(';')?.trim()
        val how = response.headers.entries.find { it.key.equals("content-disposition", true) }?.value
        val name = URLUtil.guessFileName(response.uri, how, type)
        host.say("Downloading $name")
        thread {
            val files = host.applicationContext.contentResolver
            val place = files.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, type ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.')) ?: "application/octet-stream")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            })
            val done = place != null && runCatching { body.use { from -> files.openOutputStream(place)!!.use { from.copyTo(it) } } }.isSuccess
            if (done) files.update(place!!, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null) else place?.let { files.delete(it, null, null) }
            main.post {
                if (!done) activity?.say("$name wasn't downloaded")
                else activity?.say("$name is in Downloads", "Open") { activity?.show(Intent(Intent.ACTION_VIEW, place).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)) }
            }
        }
    }

    fun clearSites(then: () -> Unit) { runtime?.storageController?.clearData(StorageController.ClearFlags.ALL)?.accept({ main.post(then) }, { main.post { activity?.say("Not everything could be deleted") } }) }

    // private tabs are never written down
    private val keeping = Runnable {
        if (!ready) return@Runnable      // the tabs from last time aren't here yet, and would be overwritten
        Store.write("tabs.json", JSONArray(tabs.filter { !it.priv && !it.home && it.url.startsWith("http") }.map { JSONObject().put("url", it.url).put("title", it.title).put("state", it.saved ?: "").put("current", it == current) }).toString())
    }
    private fun keep() { main.removeCallbacks(keeping); main.postDelayed(keeping, 700) }
    fun keepNow() { main.removeCallbacks(keeping); keeping.run() }
    private fun restore() {
        val old = runCatching { JSONArray(Store.read("tabs.json") ?: "[]") }.getOrDefault(JSONArray())
        val asked = tabs.toList()       // from another app, while the engine was starting
        val front = current
        val again = List(old.length()) { old.getJSONObject(it) }.map { it to Tab(false, it.optString("url"), it.optString("title"), it.optString("state").ifEmpty { null }) }
        tabs.addAll(0, again.map { it.second })
        val to = front ?: again.find { it.first.optBoolean("current") }?.second ?: tabs.lastOrNull()
        if (asked.isEmpty() && to == null) open("") else to?.let { current = null; select(it) }
    }
}
