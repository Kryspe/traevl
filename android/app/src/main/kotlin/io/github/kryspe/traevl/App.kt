package io.github.kryspe.traevl

import android.content.ClipData
import android.content.ClipboardManager
import android.view.View
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import kotlinx.coroutines.delay
import org.mozilla.geckoview.GeckoSession
import org.mozilla.geckoview.GeckoView

@Composable fun App(host: MainActivity) = Look {
    var panel by remember { mutableStateOf("") }
    val tab = Web.current
    val dark = isDark()
    LaunchedEffect(dark) { WindowCompat.getInsetsController(host.window, host.window.decorView).run { isAppearanceLightStatusBars = !dark; isAppearanceLightNavigationBars = !dark } }
    LaunchedEffect(tab?.priv, panel) { host.hide(tab?.priv == true || panel == "tabs" && Web.tabs.any { it.priv }) }
    val shut = { panel = "" }

    BackHandler(panel.isNotEmpty() || Web.popup != null || host.link != null || tab?.full == true || tab?.back == true) {
        when {
            host.link != null -> host.link = null
            Web.popup != null -> Web.hidePopup()
            panel == "service" -> panel = "settings"
            panel.isNotEmpty() -> panel = ""
            tab?.full == true -> tab.session?.exitFullScreen()
            else -> tab?.let(Web::back)
        }
    }
    Box(Modifier.fillMaxSize().background(c.bg)) {
        val full = tab?.full == true
        Column(Modifier.fillMaxSize().then(if (full) Modifier else Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)))) {
            Box(Modifier.weight(1f).fillMaxWidth()) {
                val session = tab?.session
                if (tab != null && !tab.home && session != null) Page(session, Modifier.fillMaxSize())
                else if (tab != null && !tab.home) { if (Web.ready) Stopped(tab) }
                else if (Web.ready) Home(tab) { panel = "address" }
                if (Web.bare && tab?.home == false) Words("Ads aren't blocked: uBlock Origin didn't start.", Modifier.align(Alignment.TopCenter).fillMaxWidth().background(c.raised).padding(12.dp), 14)
            }
            if (panel == "find" && tab?.session != null) Find(tab.session!!, shut)
            else if (!full) Bar(tab, { panel = "address" }, { panel = "tabs" }, { panel = "menu" })
        }
        when (panel) {
            "address" -> Address(tab, shut)
            "tabs" -> Tabs(tab, shut)
            "menu" -> Menu(host, tab) { panel = it }
            "bookmarks" -> Places("Bookmarks", Store.bookmarks, "Pages that you add with the star are kept here.", shut) { Store.mark(it.url, it.title) }
            "history" -> Places("History", Store.history, "Nothing here yet.", shut) { Store.forget(it) }
            "ask" -> AskPanel(tab, { panel = "service" }, shut)
            "settings" -> Settings(host, { panel = "service" }, shut)
            "service" -> ServicePanel(host) { panel = "" }
        }
        Web.popup?.let { p -> Panel({ Web.hidePopup() }, title = "Ads and trackers") { Page(p, Modifier.fillMaxWidth().fillMaxHeight(0.75f)) } }
        host.link?.let { LinkMenu(host, it) }
        host.notice?.let { n ->
            LaunchedEffect(n) { delay(if (n.action == null) 3500 else 8000); if (host.notice == n) host.notice = null }
            // over a page at the bottom, over a panel at the top: there it would cover what people came for
            val top = panel !in listOf("", "find") || Web.popup != null
            Row(Modifier.align(if (top) Alignment.TopCenter else Alignment.BottomCenter).windowInsetsPadding(WindowInsets.safeDrawing).padding(horizontal = 14.dp, vertical = 72.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(c.pressed).semantics { liveRegion = LiveRegionMode.Polite }.padding(start = 18.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Words(n.text, Modifier.weight(1f).padding(vertical = 14.dp), 15, lines = 3)
                if (n.action != null) Box(Modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(10.dp)).clickable(role = Role.Button) { host.notice = null; n.act() }.padding(14.dp), Alignment.Center) { Words(n.action, size = 15, color = c.accent, bold = true) }
            }
        }
    }
}

@Composable private fun Page(session: GeckoSession, modifier: Modifier) {
    val ground = c.bg
    AndroidView({ GeckoView(it).apply {
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES_EXCLUDE_DESCENDANTS; setAutofillEnabled(true)
        // the engine asks for its place on the screen when this is called, and Compose doesn't pass the call on to it. Without it
        // everything that is placed on the screen, such as what a screen reader touches, is too high by the status bar
        addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ -> v.gatherTransparentRegion(null) }
    } }, modifier,
        update = { view -> if (view.session != session) { view.releaseSession(); view.coverUntilFirstPaint(ground.toArgb()); view.setSession(session) } }, onRelease = { it.releaseSession() })
}

@Composable private fun Stopped(tab: Tab) = Column(Modifier.fillMaxSize().padding(28.dp), Arrangement.Center, Alignment.CenterHorizontally) {
    Words("The page stopped", size = 20, bold = true)
    Spacer(Modifier.height(18.dp))
    Push("Load again", strong = true) { Web.select(tab) }
}

@Composable private fun Home(tab: Tab?, address: () -> Unit) = Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
    Spacer(Modifier.height(72.dp))
    Image(painterResource(R.drawable.knot), null, Modifier.size(150.dp))
    Words(if (tab?.priv == true) "Private tab" else "Trævl", size = 24, bold = true)
    if (tab?.priv == true) Words("Nothing from it is kept in this phone. Sites, your provider and the school or office network still see you.", Modifier.padding(horizontal = 40.dp, vertical = 12.dp), 15, c.faint)
    Spacer(Modifier.height(26.dp))
    if (tab?.priv != true) Store.bookmarks.take(6).forEach { p -> Line(p.title, Address.shown(p.url), Icons.bookmark) { Web.go(p.url) } }
    if (Store.bookmarks.isEmpty() || tab?.priv == true) Push("Search or type an address", strong = true, click = address)
}

@Composable private fun Bar(tab: Tab?, address: () -> Unit, tabs: () -> Unit, menu: () -> Unit) = Column(Modifier.background(c.surface).windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom))) {
    Box(Modifier.fillMaxWidth().height(2.dp)) { if (tab != null && tab.progress < 100) Box(Modifier.fillMaxWidth(tab.progress / 100f).fillMaxHeight().background(c.accent)) }
    Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(Icons.back, "Back", on = tab?.back == true) { tab?.let(Web::back) }
        Row(Modifier.weight(1f).height(44.dp).clip(RoundedCornerShape(14.dp)).background(c.raised).clickable(onClickLabel = "Change the address", role = Role.Button, onClick = address).padding(horizontal = 14.dp), Arrangement.Center, Alignment.CenterVertically) {
            if (tab?.priv == true) { androidx.compose.material3.Icon(Icons.mask, "Private", Modifier.size(18.dp), tint = c.accent); Spacer(Modifier.width(8.dp)) }
            val open = tab != null && !tab.home && tab.url.startsWith("http:")
            if (open) Words("Not secure  ", size = 14, color = c.bad)
            Words(if (tab == null || tab.home) "Search or address" else Address.shown(tab.url), size = 16, color = if (tab == null || tab.home) c.faint else c.text, lines = 1)
        }
        Box(Modifier.size(48.dp).clip(RoundedCornerShape(12.dp)).clickable(role = Role.Button, onClick = tabs).semantics { contentDescription = "Tabs: ${Web.tabs.size}" }, Alignment.Center) {
            Box(Modifier.size(24.dp).clip(RoundedCornerShape(7.dp)).background(c.text).padding(2.dp).clip(RoundedCornerShape(5.dp)).background(c.surface), Alignment.Center) { Words("${Web.tabs.size.coerceAtMost(99)}", size = 12, bold = true) }
        }
        IconButton(Icons.more, "Menu", click = menu)
    }
}

@Composable private fun Address(tab: Tab?, close: () -> Unit) {
    var text by remember { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    fun go(to: String) { if (to.isNotBlank()) Web.go(to); close() }
    Panel(close, full = true) {
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), reverseLayout = true) {
            items(Store.suggest(text)) { p -> Line(p.title.ifEmpty { p.url }, Address.shown(p.url), Icons.clock) { go(p.url) } }
            if (text.isEmpty() && tab != null && !tab.home) item { Line("Edit this address", tab.url, Icons.find) { text = tab.url } }
        }
        Row(Modifier.padding(horizontal = 8.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Field(text, { text = it }, "Search or type an address", Modifier.weight(1f).focusRequester(focus), KeyboardOptions(KeyboardCapitalization.None, autoCorrectEnabled = false, keyboardType = KeyboardType.Uri, imeAction = ImeAction.Go), KeyboardActions(onGo = { go(text) }))
            IconButton(Icons.close, "Close", click = close)
        }
    }
    LaunchedEffect(Unit) { focus.requestFocus() }
}

@Composable private fun Tabs(current: Tab?, close: () -> Unit) = Panel(close, title = if (Web.tabs.size == 1) "1 tab" else "${Web.tabs.size} tabs") {
    LazyColumn(Modifier.weight(1f, fill = false), rememberLazyListState(Web.tabs.indexOf(current).coerceAtLeast(0))) {
        items(Web.tabs.toList()) { t ->
            Row(Modifier.fillMaxWidth().background(if (t == current) c.pressed else c.surface), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Line(if (t.home) "New tab" else t.title.ifEmpty { Address.shown(t.url) }, if (t.home) "" else Address.shown(t.url), if (t.priv) Icons.mask else null) { Web.select(t); close() } }
                IconButton(Icons.close, "Close ${t.title.ifEmpty { "tab" }}", color = c.soft) { val last = Web.tabs.size == 1; Web.close(t); if (last) close() }
                Spacer(Modifier.width(6.dp))
            }
        }
    }
    Row(Modifier.padding(14.dp), Arrangement.spacedBy(10.dp)) {
        Push("New tab", Modifier.weight(1f), strong = true) { Web.open(""); close() }
        Push("Private tab", Modifier.weight(1f)) { Web.open("", priv = true); close() }
    }
}

@Composable private fun Menu(host: MainActivity, tab: Tab?, go: (String) -> Unit) = Panel({ go("") }) {
    val page = tab != null && !tab.home
    val marked = page && Store.bookmarks.any { it.url == tab!!.url }
    Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), Arrangement.SpaceBetween) {
        IconButton(Icons.forward, "Forward", on = tab?.forward == true) { tab?.session?.goForward(); go("") }
        val loading = page && tab!!.progress < 100
        IconButton(if (loading) Icons.close else Icons.reload, if (loading) "Stop" else "Load again", on = page) { if (loading) tab?.session?.stop() else tab?.let(Web::reload); go("") }
        IconButton(Icons.star, if (marked) "Remove the bookmark" else "Bookmark", on = page, color = if (marked) c.accent else c.text) { Store.mark(tab!!.url, tab.title); host.say(if (marked) "Bookmark removed" else "Bookmarked"); go("") }
        IconButton(Icons.share, "Share", on = page) { host.share(tab!!.url); go("") }
        IconButton(Icons.plus, "New tab") { Web.open(""); go("") }
    }
    Column(Modifier.verticalScroll(rememberScrollState()).padding(bottom = 10.dp)) {
        Line("Ask AI", image = Icons.ask) { go("ask") }
        Line("Ads and trackers", tab?.blocked?.takeIf { it.isNotEmpty() && page }?.let { "$it blocked on this page" } ?: "", Icons.shield, on = page) { tab?.let { Web.showBlocker(it) }; go("") }
        Line("Find on the page", image = Icons.find, on = page) { go("find") }
        Line(if (tab?.desktop == true) "Site for phones" else "Site for computers", image = Icons.screen, on = page) { tab?.let { Web.desktop(it) }; go("") }
        Line("Bookmarks", image = Icons.bookmark) { go("bookmarks") }
        Line("History", image = Icons.clock) { go("history") }
        Line("Settings", image = Icons.gear) { go("settings") }
    }
}

@Composable private fun Places(title: String, pages: List<Page>, nothing: String, close: () -> Unit, remove: (Page) -> Unit) = Panel(close, full = true, title = title) {
    var words by remember { mutableStateOf("") }
    if (pages.isEmpty()) return@Panel Words(nothing, Modifier.padding(20.dp), color = c.faint)
    Field(words, { words = it }, "Search", Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp))
    val all = words.lowercase().split(' ')
    LazyColumn(Modifier.weight(1f)) {
        items(pages.filter { p -> all.all { it in p.url.lowercase() || it in p.title.lowercase() } }) { p ->
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { Line(p.title.ifEmpty { p.url }, Address.shown(p.url)) { Web.go(p.url); close() } }
                IconButton(Icons.close, "Remove ${p.title}", color = c.faint) { remove(p) }
                Spacer(Modifier.width(6.dp))
            }
        }
    }
}

@Composable private fun Find(session: GeckoSession, close: () -> Unit) {
    var words by remember { mutableStateOf("") }
    var found by remember { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    fun find(back: Boolean) { if (words.isNotEmpty()) session.finder.find(words, if (back) GeckoSession.FINDER_FIND_BACKWARDS else GeckoSession.FINDER_FIND_FORWARD).accept { found = if (it?.found == true) "${it.current}/${it.total}" else "Nothing" } }
    DisposableEffect(session) { session.finder.displayFlags = GeckoSession.FINDER_DISPLAY_HIGHLIGHT_ALL; onDispose { session.finder.clear() } }
    Row(Modifier.background(c.surface).windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom)).padding(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Field(words, { words = it; if (it.isEmpty()) { found = ""; session.finder.clear() } else find(false) }, "Find on the page", Modifier.weight(1f).focusRequester(focus), KeyboardOptions(imeAction = ImeAction.Search), KeyboardActions(onSearch = { find(false) }))
        Words(found, Modifier.padding(horizontal = 10.dp), 14, c.faint)
        IconButton(Icons.back, "Previous", Modifier.size(42.dp)) { find(true) }
        IconButton(Icons.forward, "Next", Modifier.size(42.dp)) { find(false) }
        IconButton(Icons.close, "Close", Modifier.size(42.dp), click = close)
    }
    LaunchedEffect(Unit) { focus.requestFocus() }
}

@Composable private fun LinkMenu(host: MainActivity, link: Link) = Panel({ host.link = null }) {
    val shut = { host.link = null }
    fun copy(text: String) { host.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("", text)) }
    Words(link.text.ifEmpty { link.url ?: link.picture ?: "" }, Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp), bold = true, lines = 2)
    // where it really goes, however the link calls itself
    Words(link.url ?: link.picture ?: "", Modifier.padding(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 8.dp), 13, c.faint, lines = 3)
    if (link.url != null) {
        Line("Open in a new tab", image = Icons.plus) { Web.open(link.url, link.tab.priv, behind = true); host.say("Opened behind this page"); shut() }
        Line("Open in a private tab", image = Icons.mask) { Web.open(link.url, priv = true); shut() }
        Line("Copy the address", image = Icons.bookmark) { copy(link.url); shut() }
        Line("Share the link", image = Icons.share) { host.share(link.url); shut() }
    }
    if (link.picture != null) Line("Open the picture", image = Icons.screen) { Web.open(link.picture, link.tab.priv); shut() }
    Spacer(Modifier.height(10.dp))
}

@Composable private fun AskPanel(tab: Tab?, connect: () -> Unit, close: () -> Unit) = Panel(close, full = true, title = "Ask AI") {
    val service = Ask.service
    if (service == null) {
        Column(Modifier.padding(20.dp), Arrangement.spacedBy(16.dp)) {
            Words("Connect an AI and ask it about the page you are reading. You choose which one, with your own key.")
            Push("Connect an AI", strong = true, click = connect)
        }
        return@Panel
    }
    var question by remember { mutableStateOf("") }
    val list = rememberLazyListState()
    val page = tab != null && !tab.home
    fun send(text: String) { if (text.isNotBlank() && !Ask.busy) { Ask.ask(text, tab); question = "" } }
    LaunchedEffect(Ask.talk.size, Ask.talk.lastOrNull()?.text?.length) { if (Ask.talk.isNotEmpty()) list.scrollToItem(Ask.talk.lastIndex, 100000) }
    LazyColumn(Modifier.weight(1f).fillMaxWidth(), list, PaddingValues(20.dp, 8.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        if (Ask.talk.isEmpty() && page) items(listOf("What is this page about?", "What are the most important facts here?", "Explain it simply")) { Push(it, Modifier.fillMaxWidth()) { send(it) } }
        itemsIndexed(Ask.talk) { i, said ->
            if (said.who == "user") Words(said.text, Modifier.clip(RoundedCornerShape(14.dp)).background(c.raised).padding(14.dp, 10.dp), bold = true)
            else SelectionContainer { Text(if (said.text.isEmpty() && Ask.busy && i == Ask.talk.lastIndex) rich("Reading…", c.accent) else rich(said.text, c.accent), color = c.text, fontSize = 17.sp, lineHeight = 26.sp) }
        }
    }
    if (page) Toggle("Let it read this page", "${service.name} gets the text of ${Address.shown(tab!!.url)}", Ask.withPage) { Ask.withPage = it }
    Row(Modifier.padding(8.dp), verticalAlignment = Alignment.Bottom) {
        Field(question, { question = it }, "Ask ${Ask.model(service)}", Modifier.weight(1f), KeyboardOptions(KeyboardCapitalization.Sentences, imeAction = ImeAction.Send), KeyboardActions(onSend = { send(question) }), lines = 5)
        if (Ask.busy) IconButton(Icons.stop, "Stop", color = c.accent) { Ask.stop() } else IconButton(Icons.up, "Send", on = question.isNotBlank(), color = c.accent) { send(question) }
    }
    Row(Modifier.padding(horizontal = 14.dp).padding(bottom = 8.dp), Arrangement.spacedBy(10.dp)) { Push("Start again", on = Ask.talk.isNotEmpty()) { Ask.clear() }; Push("Change the AI", click = connect) }
}

@Composable private fun ServicePanel(host: MainActivity, close: () -> Unit) = Panel(close, full = true, title = "Connect an AI") {
    var chosen by remember { mutableStateOf(Ask.service) }
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
        val s = chosen
        if (s == null) {
            Words("The questions and the text of the page go to the one you choose. It may charge you for them.", Modifier.padding(horizontal = 20.dp, vertical = 8.dp), 15, c.soft)
            Ask.services.forEach { Line(it.name, if (it.id == "custom") "Ollama, LM Studio or anything that speaks the OpenAI format" else it.keys) { chosen = it } }
            return@Column
        }
        var url by remember { mutableStateOf(Ask.url(s)) }
        var key by remember { mutableStateOf("") }
        var had by remember { mutableStateOf(Store.key(Ask.place(s)).isNotEmpty()) }
        var models by remember { mutableStateOf(emptyList<String>()) }
        var words by remember { mutableStateOf("") }
        var said by remember { mutableStateOf("") }
        Column(Modifier.padding(horizontal = 20.dp), Arrangement.spacedBy(12.dp)) {
            Words(s.name, size = 18, color = c.accent, bold = true)
            if (s.id == "custom") Field(url, { url = it }, "http://192.168.1.10:11434/v1", Modifier.fillMaxWidth(), KeyboardOptions(KeyboardCapitalization.None, false, KeyboardType.Uri))
            else Words("Get a key at ${s.keys}", size = 15, color = c.soft)
            Field(key, { key = it.trim() }, if (had) "The key is saved. Paste another to change it" else if (s.id == "custom") "Key, if the server wants one" else "Paste the key", Modifier.fillMaxWidth(), KeyboardOptions(KeyboardCapitalization.None, false, KeyboardType.Password), secret = true)
            Push("Show its models", Modifier.fillMaxWidth(), strong = true) {
                said = "Asking ${s.name}…"
                val place = if (s.id == "custom") "custom " + url.lowercase().trimEnd('/') else s.id
                Ask.models(s, url.trim(), key.ifEmpty { Store.key(place) }) { all, why ->
                    said = why ?: if (all.isEmpty()) "It offers no models" else "Choose a model:"
                    models = all
                    if (why == null) { if (s.id == "custom") Store.setText("url custom", url.trim()); if (key.isNotEmpty()) { Store.setKey(place, key); key = ""; had = true } }
                }
            }
            if (said.isNotEmpty()) Words(said, size = 15, color = c.soft)
            if (models.size > 12) Field(words, { words = it }, "Search the models", Modifier.fillMaxWidth())
        }
        models.filter { words.lowercase() in it.lowercase() }.take(60).forEach { m -> Line(m, if (m == Ask.model(s)) "Used now" else "") { Store.setText("model ${s.id}", m); Store.chooseService(s.id); Ask.clear(); host.say("${s.name} is connected"); close() } }
        Spacer(Modifier.height(14.dp))
        Line("Another service") { chosen = null }
        if (had || Store.service == s.id) Line("Disconnect ${s.name}", "Deletes the key from this phone") { Store.setKey(Ask.place(s), ""); if (Store.service == s.id) Store.chooseService(""); had = false; Ask.clear(); chosen = null }
    }
}

@Composable private fun Settings(host: MainActivity, ai: () -> Unit, close: () -> Unit) = Panel(close, full = true, title = "Settings") {
    var sure by remember { mutableStateOf(false) }
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
        if (!host.isDefault) Line("Open links from other apps in Trævl", "Make it the main browser of this phone", Icons.star) { host.becomeDefault() }
        Line("Ask AI", Ask.service?.let { "${it.name}, ${Ask.model(it)}" } ?: "Not connected", Icons.ask, click = ai)
        Title("Search with")
        Choice(Store.searches.map { it.first }, Store.search) { Store.chooseSearch(it) }
        Title("Look")
        Choice(listOf("Black", "Light", "Like the phone"), Store.look) { Store.chooseLook(it) }
        Title("Privacy")
        Line("Lists and rules for blocking", "The settings of uBlock Origin", Icons.shield) { Web.showLists(); close() }
        Toggle("Keep history", "Off also deletes the history up to now", Store.keepHistory) { Store.chooseHistory(it) }
        Line(if (sure) "Really delete it? Tap once more" else "Delete history and data of all sites", if (sure) "You will be signed out everywhere" else "Cookies, sign-ins and stored files. Bookmarks stay") {
            if (sure) { Store.clearHistory(); Web.clearSites { host.say("Deleted") }; sure = false } else sure = true
        }
        Title("About")
        Line("Trævl ${BuildConfig.VERSION_NAME}", "Free software, GPL 3.0. Source code and help") { Web.open("https://github.com/Kryspe/traevl"); close() }
        Words("Pages are shown by GeckoView, the engine of Firefox (Mozilla, MPL 2.0). Ads are blocked by uBlock Origin (Raymond Hill, GPL 3.0).", Modifier.padding(horizontal = 20.dp, vertical = 10.dp), 13, c.faint)
        Spacer(Modifier.height(20.dp))
    }
}

@Composable private fun Choice(names: List<String>, now: String, choose: (String) -> Unit) = names.forEach { name ->
    Line(name, end = { if (name == now) Words("✓", color = c.accent, bold = true) }) { choose(name) }
}
