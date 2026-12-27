package io.github.kryspe.traevl

import android.Manifest
import android.app.AlertDialog
import android.app.DatePickerDialog
import android.app.Dialog
import android.app.TimePickerDialog
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.widget.EditText
import android.widget.LinearLayout
import org.mozilla.geckoview.AllowOrDeny
import org.mozilla.geckoview.GeckoResult
import org.mozilla.geckoview.GeckoSession
import org.mozilla.geckoview.GeckoSession.PermissionDelegate
import org.mozilla.geckoview.GeckoSession.PromptDelegate
import java.io.File
import java.util.Calendar
import java.util.Locale
import kotlin.concurrent.thread

private typealias Answer = GeckoResult<PromptDelegate.PromptResponse>

/** What pages ask through windows: messages, lists, files, dates. Every one of them always gets an answer, or the page would hang. */
object Prompts : PromptDelegate {
    private val shown = mutableSetOf<Dialog>()
    fun end() = shown.toList().forEach { it.dismiss() }
    fun <D : Dialog> show(window: D, then: () -> Unit) = window.also { shown += it; it.setOnDismissListener { _ -> shown -= it; then() }; it.show() }
    /** The tab that asks, if the user is looking at it. A page behind it can't ask: it would look as if the one in front did. */
    private fun front(session: GeckoSession) = Web.current?.takeIf { it.session == session && it.leaving == null }

    private fun ask(session: GeckoSession, prompt: PromptDelegate.BasePrompt, build: AlertDialog.Builder.(who: String, done: (PromptDelegate.PromptResponse) -> Unit) -> Unit): Answer {
        val host = Web.activity; val tab = front(session)
        if (host == null || tab == null) return GeckoResult.fromValue(prompt.dismiss())
        if (System.currentTimeMillis() - tab.closed > 2000) tab.windows = 0
        val result = Answer()
        val done = { r: PromptDelegate.PromptResponse -> result.complete(r) }
        var leave = false
        val window = show(AlertDialog.Builder(host).apply {
            build(Address.shown(tab.url), done)
            // some pages open one window after another, so that nobody gets away
            if (++tab.windows > 2) setNeutralButton("Close this tab") { _, _ -> leave = true }
        }.create()) {
            tab.closed = System.currentTimeMillis()
            val answer = { if (!prompt.isComplete) done(prompt.dismiss()) }
            if (leave) Web.leave(tab, answer) else answer()
        }
        prompt.delegate = object : PromptDelegate.PromptInstanceDelegate { override fun onPromptDismiss(p: PromptDelegate.BasePrompt) = window.dismiss() }
        return result
    }
    private fun field(value: String, hint: String, secret: Boolean = false) = EditText(Web.activity).apply {
        setText(value); this.hint = hint; if (secret) inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
    }
    private fun box(vararg fields: EditText) = LinearLayout(Web.activity).apply { orientation = LinearLayout.VERTICAL; val p = (20 * resources.displayMetrics.density).toInt(); setPadding(p, p / 2, p, 0); fields.forEach { addView(it) } }

    override fun onAlertPrompt(session: GeckoSession, prompt: PromptDelegate.AlertPrompt) = ask(session, prompt) { who, done -> setTitle("$who says").setMessage(prompt.message).setPositiveButton("OK") { _, _ -> done(prompt.dismiss()) } }
    override fun onButtonPrompt(session: GeckoSession, prompt: PromptDelegate.ButtonPrompt) = ask(session, prompt) { who, done ->
        setTitle("$who asks").setMessage(prompt.message)
        setPositiveButton("OK") { _, _ -> done(prompt.confirm(PromptDelegate.ButtonPrompt.Type.POSITIVE)) }.setNegativeButton("Cancel") { _, _ -> done(prompt.confirm(PromptDelegate.ButtonPrompt.Type.NEGATIVE)) }
    }
    override fun onTextPrompt(session: GeckoSession, prompt: PromptDelegate.TextPrompt) = ask(session, prompt) { who, done ->
        val text = field(prompt.defaultValue ?: "", "")
        setTitle("$who asks").setMessage(prompt.message).setView(box(text)).setPositiveButton("OK") { _, _ -> done(prompt.confirm(text.text.toString())) }.setNegativeButton("Cancel", null)
    }
    override fun onAuthPrompt(session: GeckoSession, prompt: PromptDelegate.AuthPrompt) = ask(session, prompt) { _, done ->
        val only = prompt.authOptions.flags and PromptDelegate.AuthPrompt.AuthOptions.Flags.ONLY_PASSWORD != 0
        val name = field(prompt.authOptions.username ?: "", "User name"); val word = field("", "Password", true)
        setTitle("Sign in to ${Address.shown(prompt.authOptions.uri ?: "")}").setView(if (only) box(word) else box(name, word))
        setPositiveButton("Sign in") { _, _ -> done(if (only) prompt.confirm(word.text.toString()) else prompt.confirm(name.text.toString(), word.text.toString())) }.setNegativeButton("Cancel", null)
    }
    override fun onChoicePrompt(session: GeckoSession, prompt: PromptDelegate.ChoicePrompt) = ask(session, prompt) { _, done ->
        val all = prompt.choices.flatMap { c -> c.items?.toList() ?: listOf(c) }.filter { !it.separator && !it.disabled }
        val names = all.map { it.label }.toTypedArray()
        prompt.message?.let { setTitle(it) }
        if (prompt.type == PromptDelegate.ChoicePrompt.Type.MULTIPLE) {
            val on = BooleanArray(all.size) { all[it].selected }
            setMultiChoiceItems(names, on) { _, i, now -> on[i] = now }.setPositiveButton("Done") { _, _ -> done(prompt.confirm(all.filterIndexed { i, _ -> on[i] }.map { it.id }.toTypedArray())) }
        } else setSingleChoiceItems(names, all.indexOfFirst { it.selected }) { window, i -> done(prompt.confirm(all[i].id)); window.dismiss() }
        setNegativeButton("Cancel", null)
    }
    override fun onBeforeUnloadPrompt(session: GeckoSession, prompt: PromptDelegate.BeforeUnloadPrompt) = ask(session, prompt) { _, done ->
        setTitle("Leave this page?").setMessage("What you wrote may not be saved.").setPositiveButton("Leave") { _, _ -> done(prompt.confirm(AllowOrDeny.ALLOW)) }.setNegativeButton("Stay") { _, _ -> done(prompt.confirm(AllowOrDeny.DENY)) }
    }
    override fun onRepostConfirmPrompt(session: GeckoSession, prompt: PromptDelegate.RepostConfirmPrompt) = ask(session, prompt) { _, done ->
        setTitle("Send it again?").setMessage("The page was made from a form. Loading it again sends the form once more, perhaps also an order.").setPositiveButton("Send again") { _, _ -> done(prompt.confirm(AllowOrDeny.ALLOW)) }.setNegativeButton("Cancel") { _, _ -> done(prompt.confirm(AllowOrDeny.DENY)) }
    }
    override fun onPopupPrompt(session: GeckoSession, prompt: PromptDelegate.PopupPrompt): Answer {
        val priv = Web.tabs.find { it.session == session }?.priv ?: return GeckoResult.fromValue(prompt.confirm(AllowOrDeny.DENY))
        if (front(session) != null) Web.activity?.say("A pop-up was blocked", "Open") { prompt.targetUri?.let { Web.open(it, priv) } }
        return GeckoResult.fromValue(prompt.confirm(AllowOrDeny.DENY))
    }
    override fun onSharePrompt(session: GeckoSession, prompt: PromptDelegate.SharePrompt): Answer {
        if (front(session) == null) return GeckoResult.fromValue(prompt.dismiss())
        Web.activity?.share(listOfNotNull(prompt.text, prompt.uri).joinToString("\n"))
        return GeckoResult.fromValue(prompt.confirm(PromptDelegate.SharePrompt.Result.SUCCESS))
    }
    override fun onColorPrompt(session: GeckoSession, prompt: PromptDelegate.ColorPrompt) = ask(session, prompt) { _, done ->
        val text = field(prompt.defaultValue ?: "#000000", "#5fe0c0")
        setTitle("Choose a colour").setView(box(text)).setPositiveButton("OK") { _, _ -> done(text.text.toString().trim().let { if (Regex("#[0-9a-fA-F]{6}").matches(it)) prompt.confirm(it) else prompt.dismiss() }) }.setNegativeButton("Cancel", null)
    }
    override fun onDateTimePrompt(session: GeckoSession, prompt: PromptDelegate.DateTimePrompt): Answer {
        val host = Web.activity?.takeIf { front(session) != null } ?: return GeckoResult.fromValue(prompt.dismiss())
        val result = Answer(); val now = Calendar.getInstance()
        val had = Regex("""(\d{4})-(\d\d)(?:-(\d\d))?""").find(prompt.defaultValue ?: "")
        had?.groupValues?.let { now.set(it[1].toInt(), it[2].toInt() - 1, it[3].toIntOrNull() ?: 1) }
        Regex("""(\d\d):(\d\d)""").find(prompt.defaultValue ?: "")?.groupValues?.let { now.set(Calendar.HOUR_OF_DAY, it[1].toInt()); now.set(Calendar.MINUTE, it[2].toInt()) }
        fun end(text: String?) { if (!prompt.isComplete) result.complete(if (text == null) prompt.dismiss() else prompt.confirm(text)) }
        fun time(before: String) { var chosen: String? = null; show(TimePickerDialog(host, { _, h, m -> chosen = before + "%02d:%02d".format(Locale.ROOT, h, m) }, now[Calendar.HOUR_OF_DAY], now[Calendar.MINUTE], true)) { end(chosen) } }
        fun date(then: (String?) -> Unit) { var chosen: String? = null; show(DatePickerDialog(host, { _, y, m, d ->
            chosen = if (prompt.type == PromptDelegate.DateTimePrompt.Type.MONTH) "%04d-%02d".format(Locale.ROOT, y, m + 1)
            else if (prompt.type == PromptDelegate.DateTimePrompt.Type.WEEK) java.time.LocalDate.of(y, m + 1, d).let { "%04d-W%02d".format(Locale.ROOT, it.get(java.time.temporal.IsoFields.WEEK_BASED_YEAR), it.get(java.time.temporal.IsoFields.WEEK_OF_WEEK_BASED_YEAR)) }
            else "%04d-%02d-%02d".format(Locale.ROOT, y, m + 1, d)
        }, now[Calendar.YEAR], now[Calendar.MONTH], now[Calendar.DAY_OF_MONTH])) { then(chosen) } }
        when (prompt.type) {
            PromptDelegate.DateTimePrompt.Type.TIME -> time("")
            PromptDelegate.DateTimePrompt.Type.DATETIME_LOCAL -> date { if (it == null) end(null) else time(it + "T") }
            else -> date(::end)
        }
        return result
    }
    override fun onFilePrompt(session: GeckoSession, prompt: PromptDelegate.FilePrompt): Answer {
        val host = Web.activity; val tab = front(session)
        if (host == null || tab == null) return GeckoResult.fromValue(prompt.dismiss())
        val result = Answer(); val several = prompt.type == PromptDelegate.FilePrompt.Type.MULTIPLE
        // pages may also ask for endings such as .pdf, which Android doesn't know: then every file can be chosen
        val types = prompt.mimeTypes?.takeIf { all -> all.isNotEmpty() && all.all { '/' in it } } ?: arrayOf("*/*")
        host.chooseFiles(types, several) { files ->
            if (files.isEmpty()) { result.complete(prompt.dismiss()); return@chooseFiles }
            // the engine reads only plain files, so the page gets a copy. It is deleted with the tab, or at the next start
            host.say("Getting the file ready")
            thread {
                val copies = files.mapNotNull { copy(host, it) }
                Handler(Looper.getMainLooper()).post {
                    if (tab in Web.tabs) tab.copies += copies.map { it.parentFile!! } else copies.forEach { it.parentFile!!.deleteRecursively() }
                    val uris = copies.map { Uri.fromFile(it) }.toTypedArray()
                    result.complete(if (uris.isEmpty()) prompt.dismiss() else if (several) prompt.confirm(host.applicationContext, uris) else prompt.confirm(host.applicationContext, uris[0]))
                }
            }
        }
        return result
    }
    private fun copy(host: MainActivity, from: Uri): File? = runCatching {
        val name = host.contentResolver.query(from, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
        val folder = File(host.cacheDir, "uploads/${System.nanoTime()}").apply { mkdirs() }
        val file = File(folder, (name ?: "file").replace('/', '_').trimStart('.').ifEmpty { "file" })
        host.contentResolver.openInputStream(from)!!.use { i -> file.outputStream().use { i.copyTo(it) } }
        file
    }.getOrNull()
}

/** What sites may do. Nothing that others could notice is allowed without a question. */
object Permissions : PermissionDelegate {
    private fun ask(uri: String, what: String, answer: (Boolean) -> Unit) {
        val host = Web.activity ?: return answer(false)
        var yes = false
        Prompts.show(AlertDialog.Builder(host).setTitle(Address.shown(uri)).setMessage("wants to $what.").setPositiveButton("Allow") { _, _ -> yes = true }.setNegativeButton("Don't allow", null).create()) { answer(yes) }
    }
    override fun onAndroidPermissionsRequest(session: GeckoSession, permissions: Array<out String>?, callback: PermissionDelegate.Callback) {
        val host = Web.activity ?: return callback.reject()
        host.permit(permissions?.toList() ?: emptyList()) { if (it) callback.grant() else callback.reject() }
    }
    override fun onContentPermissionRequest(session: GeckoSession, perm: PermissionDelegate.ContentPermission): GeckoResult<Int> {
        val allow = PermissionDelegate.ContentPermission.VALUE_ALLOW; val deny = PermissionDelegate.ContentPermission.VALUE_DENY
        val what = when (perm.permission) {
            PermissionDelegate.PERMISSION_GEOLOCATION -> "know where you are"
            PermissionDelegate.PERMISSION_MEDIA_KEY_SYSTEM_ACCESS -> "play protected video. It can recognise your phone by that"
            PermissionDelegate.PERMISSION_LOCAL_NETWORK_ACCESS, PermissionDelegate.PERMISSION_LOCAL_DEVICE_ACCESS -> "reach other devices in your network"
            PermissionDelegate.PERMISSION_AUTOPLAY_INAUDIBLE, PermissionDelegate.PERMISSION_PERSISTENT_STORAGE -> return GeckoResult.fromValue(allow)
            else -> return GeckoResult.fromValue(deny)    // notifications too: the app isn't there to show them once it is closed
        }
        val result = GeckoResult<Int>()
        ask(perm.uri, what) { result.complete(if (it) allow else deny) }
        return result
    }
    override fun onMediaPermissionRequest(session: GeckoSession, uri: String, video: Array<out PermissionDelegate.MediaSource>?, audio: Array<out PermissionDelegate.MediaSource>?, callback: PermissionDelegate.MediaCallback) {
        val camera = video?.firstOrNull { it.source == PermissionDelegate.MediaSource.SOURCE_CAMERA }; val sound = audio?.firstOrNull { it.source == PermissionDelegate.MediaSource.SOURCE_MICROPHONE }
        if (camera == null && sound == null) return callback.reject()
        ask(uri, "use your " + listOfNotNull(camera?.let { "camera" }, sound?.let { "microphone" }).joinToString(" and ")) { yes ->
            if (!yes) callback.reject() else Web.activity?.permit(listOfNotNull(camera?.let { Manifest.permission.CAMERA }, sound?.let { Manifest.permission.RECORD_AUDIO })) { if (it) callback.grant(camera, sound) else callback.reject() } ?: callback.reject()
        }
    }
}
