package io.github.kryspe.traevl

import java.net.IDN
import java.net.URLEncoder

/** Decides what was typed: an address or words to search for. The same rules as src/address.rs on the desktop. */
object Address {
    private val near = Regex("""(localhost|.*\.(localhost|local|lan|home|internal|home\.arpa)|10(\.\d{1,3}){3}|127(\.\d{1,3}){3}|192\.168(\.\d{1,3}){2}|172\.(1[6-9]|2\d|3[01])(\.\d{1,3}){2}|169\.254(\.\d{1,3}){2}|\[::1])""", RegexOption.IGNORE_CASE)
    private val number = Regex("""\d{1,3}(\.\d{1,3}){3}""")

    fun isNear(host: String) = near.matches(host)

    fun toUrl(typed: String, service: String): String {
        val text = typed.trim()
        if (Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(text) || text == "about:blank") return text
        if (text.startsWith("?")) return search(text.drop(1).trim(), service)
        val host = text.takeWhile { it !in "/?#" }
        val port = host.substringAfterLast(':', "")
        val named = port.isNotEmpty() && port.all { it in '0'..'9' } && host != "[::1]"
        val name = if (named) host.substringBeforeLast(':') else host
        if (text.any { it.isWhitespace() } || host.contains(':') && !named && host != "[::1]") return search(text, service)
        if (number.matches(name) || isNear(name)) return "http://$text"
        val labels = name.split('.')
        val fits = labels.size > 1 && labels.all { l -> l.isNotEmpty() && l.all { it.isLetterOrDigit() || it == '_' || it == '-' } } && labels.last().first().let { it.isLetter() || it == '_' }
        return if (fits) "https://$text" else search(text, service)
    }

    private fun search(words: String, service: String) = service.replace("%s", URLEncoder.encode(words, "UTF-8"))

    fun host(url: String) = Regex("""^\w+://(?:[^/?#]*@)?(\[[^]]*]|[^/:?#]*)""").find(url)?.groupValues?.get(1)?.lowercase() ?: ""

    /** What the bar shows. Letters that aren't Latin can look like others, so such names are shown in their plain form.
        An address without a name is shown as it is, never as what the page calls itself. */
    fun shown(url: String): String {
        val host = host(url).ifEmpty { return url.take(200) }
        val plain = if (host.all { it.code < 128 }) host else runCatching { IDN.toASCII(host) }.getOrDefault(host)
        return plain.removePrefix("www.")
    }
}
