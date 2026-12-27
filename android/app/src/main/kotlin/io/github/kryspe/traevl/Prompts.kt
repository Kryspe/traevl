package io.github.kryspe.traevl

import android.Manifest
import android.app.AlertDialog
import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.net.Uri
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

private typealias Answer = GeckoResult<PromptDelegate.PromptResponse>

/** What pages ask through windows: messages, lists, files, dates. Every one of them always gets an answer, or the page would hang. */
object Prompts : PromptDelegate {
    private fun ask(prompt: PromptDelegate.BasePrompt, build: AlertDialog.Builder.(done: (PromptDelegate.PromptResponse) -> Unit) -> Unit): Answer {
        val host = Web.activity ?: return GeckoResult.fromValue(prompt.dismiss())
        val result = Answer()
        val done = { r: PromptDelegate.PromptResponse -> result.complete(r) }
        val window = AlertDialog.Builder(host).apply { build(done) }.setOnDismissListener { if (!prompt.isComplete) done(prompt.dismiss()) }.show()
        prompt.delegate = object : PromptDelegate.PromptInstanceDelegate { override fun onPromptDismiss(p: PromptDelegate.BasePrompt) = window.dismiss() }
        return result
    }
    private fun field(value: String, hint: String, secret: Boolean = false) = EditText(Web.activity).apply {
        setText(value); this.hint = hint; if (secret) inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
    }
    private fun box(vararg fields: EditText) = LinearLayout(Web.activity).apply { orientation = LinearLayout.VERTICAL; val p = (20 * resources.displayMetrics.density).toInt(); setPadding(p, p / 2, p, 0); fields.forEach { addView(it) } }

    override fun onAlertPrompt(session: GeckoSession, prompt: PromptDelegate.AlertPrompt) = ask(prompt) { done -> setTitle("This page says").setMessage(prompt.message).setPositiveButton("OK") { _, _ -> done(prompt.dismiss()) } }
    override fun onButtonPrompt(session: GeckoSession, prompt: PromptDelegate.ButtonPrompt) = ask(prompt) { done ->
        setTitle("This page asks").setMessage(prompt.message)
        setPositiveButton("OK") { _, _ -> done(prompt.confirm(PromptDelegate.ButtonPrompt.Type.POSITIVE)) }.setNegativeButton("Cancel") { _, _ -> done(prompt.confirm(PromptDelegate.ButtonPrompt.Type.NEGATIVE)) }
    }
    override fun onTextPrompt(session: GeckoSession, prompt: PromptDelegate.TextPrompt) = ask(prompt) { done ->
        val text = field(prompt.defaultValue ?: "", "")
        setTitle("This page asks").setMessage(prompt.message).setView(box(text)).setPositiveButton("OK") { _, _ -> done(prompt.confirm(text.text.toString())) }.setNegativeButton("Cancel", null)
    }
    override fun onAuthPrompt(session: GeckoSession, prompt: PromptDelegate.AuthPrompt) = ask(prompt) { done ->
        val only = prompt.authOptions.flags and PromptDelegate.AuthPrompt.AuthOptions.Flags.ONLY_PASSWORD != 0
        val name = field(prompt.authOptions.username ?: "", "User name"); val word = field("", "Password", true)
        setTitle("Sign in to ${Address.shown(prompt.authOptions.uri ?: "")}").setView(if (only) box(word) else box(name, word))
        setPositiveButton("Sign in") { _, _ -> done(if (only) prompt.confirm(word.text.toString()) else prompt.confirm(name.text.toString(), word.text.toString())) }.setNegativeButton("Cancel", null)
    }
    override fun onChoicePrompt(session: GeckoSession, prompt: PromptDelegate.ChoicePrompt) = ask(prompt) { done ->
        val all = prompt.choices.flatMap { c -> c.items?.toList() ?: listOf(c) }.filter { !it.separator && !it.disabled }
        val names = all.map { it.label }.toTypedArray()
        prompt.message?.let { setTitle(it) }
        if (prompt.type == PromptDelegate.ChoicePrompt.Type.MULTIPLE) {
            val on = BooleanArray(all.size) { all[it].selected }
            setMultiChoiceItems(names, on) { _, i, now -> on[i] = now }.setPositiveButton("Done") { _, _ -> done(prompt.confirm(all.filterIndexed { i, _ -> on[i] }.map { it.id }.toTypedArray())) }
        } else setSingleChoiceItems(names, all.indexOfFirst { it.selected }) { window, i -> done(prompt.confirm(all[i].id)); window.dismiss() }
        setNegativeButton("Cancel", null)
    }
    override fun onBeforeUnloadPrompt(session: GeckoSession, prompt: PromptDelegate.BeforeUnloadPrompt) = ask(prompt) { done ->
        setTitle("Leave this page?").setMessage("What you wrote may not be saved.").setPositiveButton("Leave") { _, _ -> done(prompt.confirm(AllowOrDeny.ALLOW)) }.setNegativeButton("Stay") { _, _ -> done(prompt.confirm(AllowOrDeny.DENY)) }
    }
    override fun onRepostConfirmPrompt(session: GeckoSession, prompt: PromptDelegate.RepostConfirmPrompt) = ask(prompt) { done ->
        setTitle("Send it again?").setMessage("The page was made from a form. Loading it again sends the form once more, perhaps also an order.").setPositiveButton("Send again") { _, _ -> done(prompt.confirm(AllowOrDeny.ALLOW)) }.setNegativeButton("Cancel") { _, _ -> done(prompt.confirm(AllowOrDeny.DENY)) }
    }
    override fun onPopupPrompt(session: GeckoSession, prompt: PromptDelegate.PopupPrompt): Answer {
        Web.activity?.say("A pop-up was blocked", "Open") { prompt.targetUri?.let { Web.open(it, Web.current?.priv == true) } }
        return GeckoResult.fromValue(prompt.confirm(AllowOrDeny.DENY))
    }
    override fun onSharePrompt(session: GeckoSession, prompt: PromptDelegate.SharePrompt): Answer {
        Web.activity?.share(listOfNotNull(prompt.text, prompt.uri).joinToString("\n"))
        return GeckoResult.fromValue(prompt.confirm(PromptDelegate.SharePrompt.Result.SUCCESS))
    }
    override fun onColorPrompt(session: GeckoSession, prompt: PromptDelegate.ColorPrompt) = ask(prompt) { done ->
        val text = field(prompt.defaultValue ?: "#000000", "#5fe0c0")
        setTitle("Choose a colour").setView(box(text)).setPositiveButton("OK") { _, _ -> done(text.text.toString().trim().let { if (Regex("#[0-9a-fA-F]{6}").matches(it)) prompt.confirm(it) else prompt.dismiss() }) }.setNegativeButton("Cancel", null)
    }
    override fun onDateTimePrompt(session: GeckoSession, prompt: PromptDelegate.DateTimePrompt): Answer {
        val host = Web.activity ?: return GeckoResult.fromValue(prompt.dismiss())
        val result = Answer(); val now = Calendar.getInstance()
        val had = Regex("""(\d{4})-(\d\d)(?:-(\d\d))?""").find(prompt.defaultValue ?: "")
        had?.groupValues?.let { now.set(it[1].toInt(), it[2].toInt() - 1, it[3].toIntOrNull() ?: 1) }
        Regex("""(\d\d):(\d\d)""").find(prompt.defaultValue ?: "")?.groupValues?.let { now.set(Calendar.HOUR_OF_DAY, it[1].toInt()); now.set(Calendar.MINUTE, it[2].toInt()) }
        fun end(text: String?) { if (!prompt.isComplete) result.complete(if (text == null) prompt.dismiss() else prompt.confirm(text)) }
        fun time(before: String) { var chosen: String? = null; TimePickerDialog(host, { _, h, m -> chosen = before + "%02d:%02d".format(Locale.ROOT, h, m) }, now[Calendar.HOUR_OF_DAY], now[Calendar.MINUTE], true).apply { setOnDismissListener { end(chosen) }; show() } }
        fun date(then: (String?) -> Unit) { var chosen: String? = null; DatePickerDialog(host, { _, y, m, d ->
            chosen = if (prompt.type == PromptDelegate.DateTimePrompt.Type.MONTH) "%04d-%02d".format(Locale.ROOT, y, m + 1)
            else if (prompt.type == PromptDelegate.DateTimePrompt.Type.WEEK) java.time.LocalDate.of(y, m + 1, d).let { "%04d-W%02d".format(Locale.ROOT, it.get(java.time.temporal.IsoFields.WEEK_BASED_YEAR), it.get(java.time.temporal.IsoFields.WEEK_OF_WEEK_BASED_YEAR)) }
            else "%04d-%02d-%02d".format(Locale.ROOT, y, m + 1, d)
        }, now[Calendar.YEAR], now[Calendar.MONTH], now[Calendar.DAY_OF_MONTH]).apply { setOnDismissListener { then(chosen) }; show() } }
        when (prompt.type) {
            PromptDelegate.DateTimePrompt.Type.TIME -> time("")
            PromptDelegate.DateTimePrompt.Type.DATETIME_LOCAL -> date { if (it == null) end(null) else time(it + "T") }
            else -> date(::end)
        }
        return result
    }
    override fun onFilePrompt(session: GeckoSession, prompt: PromptDelegate.FilePrompt): Answer {
        val host = Web.activity ?: return GeckoResult.fromValue(prompt.dismiss())
        val result = Answer()
        host.chooseFiles(prompt.mimeTypes?.filter { it.contains('/') }?.toTypedArray()?.ifEmpty { null } ?: arrayOf("*/*"), prompt.type == PromptDelegate.FilePrompt.Type.MULTIPLE) { files ->
            // the engine reads only plain files, so the page gets a copy. It is deleted at the next start
            val copies = files.mapNotNull { copy(host, it) }
            result.complete(if (copies.isEmpty()) prompt.dismiss() else if (prompt.type == PromptDelegate.FilePrompt.Type.MULTIPLE) prompt.confirm(host, copies.toTypedArray()) else prompt.confirm(host, copies[0]))
        }
        return result
    }
    private fun copy(host: MainActivity, from: Uri): Uri? = runCatching {
        val name = host.contentResolver.query(from, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
        val folder = File(host.cacheDir, "uploads/${System.nanoTime()}").apply { mkdirs() }
        val file = File(folder, (name ?: "file").replace('/', '_').trimStart('.').ifEmpty { "file" })
        host.contentResolver.openInputStream(from)!!.use { i -> file.outputStream().use { i.copyTo(it) } }
        Uri.fromFile(file)
    }.getOrNull()
}

/** What sites may do. Nothing that others could notice is allowed without a question. */
object Permissions : PermissionDelegate {
    private fun ask(uri: String, what: String, answer: (Boolean) -> Unit) {
        val host = Web.activity ?: return answer(false)
        var yes = false
        AlertDialog.Builder(host).setTitle(Address.shown(uri)).setMessage("wants to $what.").setPositiveButton("Allow") { _, _ -> yes = true }.setNegativeButton("Don't allow", null).setOnDismissListener { answer(yes) }.show()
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
