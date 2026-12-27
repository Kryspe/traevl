package io.github.kryspe.traevl

import android.Manifest
import android.app.role.RoleManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import org.mozilla.geckoview.GeckoSession

class Notice(val text: String, val action: String?, val act: () -> Unit)
class Link(val tab: Tab, val url: String?, val picture: String?, val text: String)

class MainActivity : ComponentActivity() {
    var notice by mutableStateOf<Notice?>(null)
    var link by mutableStateOf<Link?>(null)
    private var chosen: ((List<Uri>) -> Unit)? = null
    private var permitted: ((Boolean) -> Unit)? = null

    private val one = registerForActivityResult(ActivityResultContracts.OpenDocument()) { chose(listOfNotNull(it)) }
    private val many = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { chose(it) }
    private val permission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { answer ->
        // the user may give a site only the rough place
        val ok = if (Manifest.permission.ACCESS_COARSE_LOCATION in answer) answer.values.any { it } else answer.values.all { it }
        permitted.also { permitted = null }?.invoke(ok)
    }
    private val role = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) {}

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        Store.open(applicationContext)
        Web.start(this)
        setContent { App(this) }
        if (state == null) take(intent)
    }
    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); take(intent) }
    override fun onStart() { super.onStart(); Web.activity = this; Web.current?.let(Web::select) }       // Android may have ended its page meanwhile
    override fun onStop() { super.onStop(); Web.keepNow(); Web.current?.session?.let { Web.front(it, false) } }
    override fun onDestroy() {
        // nobody could answer these any more, and their pages would wait for ever
        Prompts.end(); chose(emptyList()); permitted?.invoke(false)
        if (Web.activity == this) Web.activity = null
        super.onDestroy()
    }

    /** A link or words from another app. */
    private fun take(intent: Intent) {
        val text = when (intent.action) { Intent.ACTION_VIEW -> intent.dataString; Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT); else -> null } ?: return
        Web.open(Regex("https?://\\S+").find(text)?.value ?: text)
    }

    fun say(text: String, action: String? = null, act: () -> Unit = {}) { notice = Notice(text, action, act) }
    fun linkMenu(tab: Tab, e: GeckoSession.ContentDelegate.ContextElement) {
        val picture = e.srcUri?.takeIf { e.type == GeckoSession.ContentDelegate.ContextElement.TYPE_IMAGE && it.startsWith("http") }
        val url = e.linkUri?.takeIf { it.startsWith("http") }
        if (url != null || picture != null) link = Link(tab, url, picture, e.linkText?.trim() ?: "")
    }
    fun show(intent: Intent) { runCatching { startActivity(intent) }.onFailure { say("No app can open this") } }
    fun share(text: String) = show(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
    fun offerApp(uri: String) {
        // intent:// addresses could name any screen of any app, so only the kind that apps offer to browsers is used
        val to = runCatching { Intent.parseUri(uri, Intent.URI_INTENT_SCHEME) }.getOrNull() ?: return
        to.component = null; to.selector = null; to.addCategory(Intent.CATEGORY_BROWSABLE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        to.flags = to.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or Intent.FLAG_GRANT_PREFIX_URI_PERMISSION).inv()
        if (to.scheme?.lowercase() in listOf(null, "file", "content", "javascript")) return
        say("This page wants to open another app", "Open") { show(to) }
    }
    fun chooseFiles(types: Array<String>, several: Boolean, then: (List<Uri>) -> Unit) {
        chose(emptyList())
        chosen = then
        runCatching { if (several) many.launch(types) else one.launch(types) }.onFailure { chose(emptyList()) }
    }
    private fun chose(files: List<Uri>) { chosen.also { chosen = null }?.invoke(files) }
    fun permit(what: List<String>, then: (Boolean) -> Unit) {
        if (what.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) return then(true)
        permitted?.invoke(false)
        permitted = then
        permission.launch(what.toTypedArray())
    }
    fun immerse(on: Boolean) = WindowCompat.getInsetsController(window, window.decorView).run {
        systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        if (on) hide(WindowInsetsCompat.Type.systemBars()) else show(WindowInsetsCompat.Type.systemBars())
    }
    /** Private tabs aren't in the list of recent apps nor in pictures of the screen. */
    fun hide(on: Boolean) = if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    val isDefault get() = getSystemService(RoleManager::class.java).isRoleHeld(RoleManager.ROLE_BROWSER)
    fun becomeDefault() { runCatching { role.launch(getSystemService(RoleManager::class.java).createRequestRoleIntent(RoleManager.ROLE_BROWSER)) } }
}
