"use strict"
// What was typed: an address, a search, or a shortcut ("yt cats"). The same rules as src/address.rs in today's Trævl.
const shortcuts = () => Object.fromEntries((typeof Cfg === "undefined" ? "yt https://www.youtube.com/results?search_query=%s\ngh https://github.com/search?q=%s\nw https://en.wikipedia.org/w/index.php?search=%s" : Cfg.v.shortcuts).split("\n").map(l => l.trim().split(/\s+/)).filter(l => l[1]?.includes("%s")))
function toUrl(text) {
    const SEARCH = typeof Cfg === "undefined" ? "https://duckduckgo.com/?q=%s" : Cfg.searchUrl, SHORTCUTS = shortcuts()
    text = text.trim()
    const search = (words, by = SEARCH) => by.replace("%s", () => encodeURIComponent(words).replace(/[!'()*]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase()).replaceAll("%20", "+"))
    if (/^(https?|file|moz-extension|view-source):/i.test(text) || /^about:[a-z]/i.test(text)) return text
    if (text.startsWith("?")) return search(text.slice(1).trim())
    if (text.startsWith("/")) return "file://" + encodeURI(text).replace(/[?#]/g, encodeURIComponent)
    const [, key, words] = text.match(/^(\S+)\s+(\S.*)$/s) ?? []
    if (Object.hasOwn(SHORTCUTS, key ?? "")) return search(words, SHORTCUTS[key])
    const host = text.match(/^[^/?#]*/)[0], [, name = host, port = ""] = host.match(/^(.*):(\d+)$/) ?? []
    if (/\s/.test(text) || host.includes(":") && !port && host !== "[::1]") return search(text)
    const four = name.split("."), ip = four.length === 4 && four.every(n => /^(0|[1-9]\d{0,2})$/.test(n) && n < 256)
    if (name === "localhost" || name === "[::1]" || ip || /\.(localhost|local|lan|home|internal|test)$/i.test(name)) return "http://" + text
    return four.length > 1 && four.every(l => /^[\p{L}\p{N}_-]+$/u.test(l)) && /^[\p{L}_]/u.test(four.at(-1)) ? "https://" + text : search(text)
}
if (typeof module !== "undefined") module.exports = { toUrl }
