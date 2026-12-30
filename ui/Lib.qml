pragma Singleton
import QtQuick
import traevl

// Bookmarks, history and the tabs of the last session. Private windows only read bookmarks.
Item {
    id: lib
    property var bookmarks: read("bookmarks.json")
    property var history: Cfg.priv ? [] : read("history.json")
    property var files: Cfg.priv ? [] : read("downloads.json")   // downloads of the last times, newest first
    readonly property bool keeps: !Cfg.priv && Cfg.v.remember && Cfg.v.history

    function size(bytes) { return bytes < 1e6 ? Math.ceil(bytes / 1e3) + " kB" : bytes < 1e9 ? (bytes / 1e6).toFixed(1) + " MB" : (bytes / 1e9).toFixed(2) + " GB" }
    function span(seconds) {
        const minutes = Math.round(seconds / 60)
        return seconds < 55 ? Math.max(1, Math.ceil(seconds / 5)) * 5 + " s left" : minutes < 60 ? Math.max(1, minutes) + " min left" : minutes < 1440 ? `${Math.floor(minutes / 60)} h ${minutes % 60} min left` : "more than a day left"
    }
    function read(name) {
        try { const list = JSON.parse(Store.read(name) || "[]"); return Array.isArray(list) ? list.filter(x => typeof x?.url === "string") : [] }
        catch (e) { return [] }
    }
    readonly property var folders: [...new Set(bookmarks.map(b => b.folder ?? "").filter(f => f))].sort((a, b) => a.localeCompare(b))
    function changeMark(url, change) { setBookmarks(bookmarks.map(b => b.url === url ? Object.assign({}, b, change) : b)) }
    /// Adds the ones that aren't here yet and says how many there were.
    function addMarks(list) {
        const have = new Set(bookmarks.map(b => b.url)), fresh = list.filter(b => !have.has(b.url) && have.add(b.url))
        if (fresh.length) setBookmarks([...bookmarks, ...fresh.map(b => Object.assign({ icon: "" }, b))])
        return fresh.length
    }
    /// The same for pages of the history of another browser.
    function addVisits(list, back) {
        if (!keeps && !back) return 0
        const have = new Set(history.map(h => h.url)), fresh = list.filter(v => !have.has(v.url) && have.add(v.url))
        if (fresh.length) setHistory([...history, ...fresh.map(v => Object.assign({ icon: "" }, v))].sort((a, b) => b.at - a.at).slice(0, 5000))
        return fresh.length
    }
    function isMarked(url) { return bookmarks.some(b => b.url === url) }
    /// Takes back one step, which made `made` from `old`. What has changed since stays.
    function undoMarks(old, made) {
        const now = new Map(bookmarks.map(b => [b.url, b])), then = new Map(made.map(b => [b.url, b])), back = new Set(old.map(b => b.url))
        setBookmarks([...old.filter(b => now.has(b.url) || !then.has(b.url)).map(b => now.get(b.url) ?? b), ...bookmarks.filter(b => !back.has(b.url) && then.get(b.url) !== b)])     // not the same object: somebody has changed it
    }
    function setBookmarks(list) { bookmarks = list; Store.write("bookmarks.json", JSON.stringify(list, null, 1)) }
    function toggleMark(url, title, icon) {
        setBookmarks(isMarked(url) ? bookmarks.filter(b => b.url !== url) : [...bookmarks, { url, title: title || url, icon: icon ?? "" }])
    }
    // shortcut: a JSON file with the last 5,000 pages, SQLite when someone needs more
    function visit(url, title, icon) {
        if (!keeps || !/^https?:/.test(url)) return
        const old = history.find(h => h.url === url), n = (old?.n ?? 1) + (old && Date.now() - old.at > 60000 ? 1 : 0)   // how often, a new title doesn't count
        history = [{ url, title: title || url, icon: icon ?? "", at: Date.now(), n }, ...history.filter(h => h.url !== url)].slice(0, 5000)
        if (!save.running) { save.interval = Math.max(3000, written + 30000 - Date.now()); save.start() }
        if (icon && bookmarks.some(b => b.url === url && !b.icon)) changeMark(url, { icon })   // imported ones have none
    }
    /// Remembers a download that has ended. The rows of this run show the live ones, so `files` stays as it was at the start.
    property var ended: []
    function addFile(d) {
        if (!keeps) return
        ended = [{ url: d.url.toString(), downloadFileName: d.downloadFileName, downloadDirectory: d.downloadDirectory, receivedBytes: d.receivedBytes, state: d.state, interruptReasonString: d.interruptReasonString ?? "", at: Date.now() }, ...ended]
        Store.write("downloads.json", JSON.stringify([...ended, ...files].slice(0, 300)))
    }
    function takeFiles() { return { files, ended } }
    function giveFiles(old) { files = old.files; ended = [...ended, ...old.ended]; if (!Cfg.priv) Store.write("downloads.json", JSON.stringify([...ended, ...files].slice(0, 300))) }
    function forgetFiles() { files = ended = []; if (!Cfg.priv) Store.write("downloads.json", "[]") }
    function setHistory(list) { history = list; save.start(); flush() }   // at once: what is deleted must be gone
    function flush() { if (save.running) { save.stop(); Store.write("history.json", JSON.stringify(history)) } }
    property double written: 0
    Timer { id: save; onTriggered: { lib.written = Date.now(); Store.write("history.json", JSON.stringify(lib.history)) } }   // it is written whole, so not after every page

    // hosts that are visited often, without www, and where each really is
    property var hosts: []
    property var origins: ({})
    property var hostsOf: null         // the history they were taken from
    /// What a visited page is worth when several fit: how often they were there, and lately counts more.
    function worth(p) { const days = (Date.now() - (p.at ?? 0)) / 864e5; return (p.n ?? 1) * (days < 4 ? 4 : days < 14 ? 2 : days < 60 ? 1 : 0.3) }
    function hostOf(url) { return (/^https?:\/\/(?:www\.)?([^\/?#@]+)(?=[\/?#]|$)/.exec(url) ?? ["", ""])[1] }
    function hostLike(text) {
        const start = text.toLowerCase()
        if (!/^[^\s\/?#@]+$/.test(start) || /^[\d.:]+$|^localhost/.test(start)) return ""   // nobody wants another device than the one they typed
        if (hostsOf !== history) {
            const count = Object.create(null), value = Object.create(null), from = Object.create(null), engine = hostOf(Cfg.searchUrl)
            for (const list of [bookmarks, history]) for (const p of list) {
                const host = hostOf(p.url)
                if (!host || host === engine) continue     // every search is a page of its own
                count[host] = (count[host] ?? 0) + (list === bookmarks ? 5 : p.n ?? 1)
                value[host] = (value[host] ?? 0) + (list === bookmarks ? 5 : worth(p))
                if (!from[host]?.startsWith("https:")) from[host] = p.url.match(/^\w+:\/\/[^\/?#]+/)[0]
            }
            origins = from
            hosts = Object.keys(count).filter(h => count[h] > 2).sort((a, b) => value[b] - value[a])
            hostsOf = history
        }
        return origins[start] ? "" : hosts.find(h => h.startsWith(start)) ?? ""
    }
    /// "yt lofi" searches YouTube: the first word is one of their shortcuts and something comes after it.
    function shortcutOf(text) {
        const [, key, words] = /^\s*(\S+)\s+(\S.*)$/.exec(text) ?? []
        for (const line of key ? Cfg.v.shortcuts.split("\n") : []) {
            const [, name, url] = /^\s*(\S+)\s+(https?:\/\/\S*%s\S*)\s*$/.exec(line) ?? []
            if (name?.toLowerCase() === key.toLowerCase()) return { words, url, site: hostOf(url) }
        }
        return null
    }
    /// Where a completed name really is, with www perhaps. Never without encryption.
    function safeOf(host) { const from = origins[host.toLowerCase()]; return typeof from === "string" && from.startsWith("https:") ? from : host }
    /// For searching: "skola" finds Škola. Kept with each entry, because thousands of them are looked through at every key.
    function plain(text) { return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    function plainOf(p) {
        // hidden, so it is neither saved nor copied. Not in a WeakMap: Qt 6.12 crashes when it looks at keys that are gone
        if (p.plain === undefined) Object.defineProperty(p, "plain", { value: plain(p.title + " " + p.url + " " + (p.folder ?? "")) })
        return p.plain
    }
    /// Pages to offer while something is being typed. It never leaves this computer.
    function suggest(text, tabs) {
        const words = plain(text).split(/\s+/).filter(w => w)
        if (!words.length) return []
        const fits = p => { const all = plainOf(p); return words.every(w => all.includes(w)) }
        const seen = new Set(), found = []
        const often = history.filter(fits).sort((a, b) => worth(b) - worth(a))
        // something of each kind first, then whatever there is
        for (const [kind, list, most] of [["tab", tabs, 2], ["bookmark", bookmarks, 3], ["history", often, 7], ["tab", tabs, 7], ["bookmark", bookmarks, 7]]) {
            let n = 0
            for (const p of list) {
                if (found.length >= 7 || n >= most) break
                if (!seen.has(p.url) && fits(p)) { n++; seen.add(p.url); found.push({ kind, url: p.url, title: p.title, tab: p.tab ?? -1 }) }
            }
        }
        return found
    }

    // An AI's answer. Only the tags written here ever reach the screen. Everything in it is escaped first, because
    // a hostile page could make the AI write a picture whose address leaks what was read.
    function pretty(text, links) {
        // what is done already waits outside the text, so that signs inside an address or code aren't taken for formatting
        const done = [], keep = html => `\u0001${done.push(html) - 1}\u0001`, put = part => part.replace(/\u0001(\d+)\u0001/g, (all, n) => put(done[n]))
        text = text.replace(/\u0001/g, "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
            .replace(/^```.*\n([\s\S]*?)\n?```$/gm, (all, code) => keep(`<code>${code.replace(/ /g, "&nbsp;").replace(/\n/g, "<br>")}</code>`))
        if (links) {   // nothing is loaded until the user presses one, and the site stands beside its name
            const link = (url, name) => { const site = Store.honest(url.replace(/&amp;/g, "&")).replace(/^https?:\/\/(www\.)?|[/?#].*$/g, ""); return keep(`<a href="${url}" style="color:${Cfg.accent}">`) + name + "</a>" + (name.includes(site) ? "" : ` (${site})`) }
            text = text.replace(/\[([^\]\n]+)\]\((https?:\/\/[^\s)]+)\)|(https?:\/\/(?:(?!&(?:gt|lt|quot);)[^\s<)])*[^\s<).,;:!?&])/g, (all, name, url, bare) => bare ? keep(link(bare, bare.length > 60 ? bare.slice(0, 59) + "…" : bare)) : link(url, name))
        }
        return put(text.replace(/`([^`\n]+)`/g, (all, code) => keep(`<code>${code}</code>`))
            .replace(/^#{1,6} +(.+?)[ #]*$\n*/gm, (all, title) => `<b><u style="text-transform:uppercase">${title.replace(/\*\*|__/g, "")}</u></b>\n`)
            .replace(/^(\s*)[-*] +/gm, "$1•&nbsp;").replace(/\*\*([^*\n]+)\*\*/g, "<b>$1</b>").replace(/__(?=\S)(.+?)__/g, "<u>$1</u>").replace(/\n/g, "<br>"))
    }
}
