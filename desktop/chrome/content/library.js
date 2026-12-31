"use strict"
// Bookmarks, history and downloads.
const day = at => { const zero = d => new Date(d).setHours(0, 0, 0, 0), n = Math.round((zero(Date.now()) - zero(at)) / 86400000); return n === 0 ? "Today" : n === 1 ? "Yesterday" : new Date(at).toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long", year: "numeric" }) }
const clock = at => new Date(at).toLocaleTimeString("en-GB", { hour: "numeric", minute: "2-digit" })
function library(kind, { tools = [], empty, rows }) {
    const list = make("div", { className: "list" }), field = make("input", { type: "search", placeholder: "Search " + kind, ariaLabel: "Search " + kind }); let turn = 0, count = 200, time
    const draw = async () => {
        const now = ++turn, words = plain(field.value.trim()), all = await rows(words.split(/\s+/), count + 1); if (now !== turn) return; let last = null; const out = []
        for (const r of all.slice(0, count)) { if (r.head !== last && (last = r.head)) out.push(make("h3", {}, last)); out.push(r.line) }
        if (all.length > count) out.push(btn("chevron-down", "", () => { count += 400; draw() }, { text: "Show more" })); const y = scrollY; list.replaceChildren(...(out.length ? out : [make("p", { className: "dim" }, words ? `Nothing here matches “${field.value.trim()}”.` : empty)])); scrollTo(0, y)
    }
    field.oninput = () => { clearTimeout(time); count = 200; time = setTimeout(draw, 80) }; field.onkeydown = e => { const f = list.querySelector(".line"); if (e.key === "ArrowDown") { e.preventDefault(); f?.focus() } else if (e.key === "Enter" && field.value) f?.click() }
    document.title = kind[0].toUpperCase() + kind.slice(1); document.body.className = "library"
    document.body.replaceChildren(make("header", {}, make("nav", {}, [["bookmarks", "Bookmarks"], ["history", "History"], ["downloads", "Downloads"]].map(([id, n]) => { const b = btn(id === "downloads" ? "download" : id, "", () => { location.hash = id }, { text: n, cls: "q", on: id === kind }); if (id === kind) b.setAttribute("aria-current", "page"); return b })), make("div", { className: "flow" }, field, tools)), list)
    draw(); field.focus(); return draw
}
const watch = (names, f) => { PlacesUtils.observers.addListener(names, f); const end = () => PlacesUtils.observers.removeListener(names, f); addEventListener("unload", end, { once: true }); return end }
let stop = () => {}
Pages.bookmarks = () => {
    const B = PlacesUtils.bookmarks
    const draw = library("bookmarks", {
        empty: "No bookmarks yet. Click the star in the address field to save a page, or bring them from another browser.",
        tools: [btn("", "", async () => { const by = new Intl.Collator().compare; for (const g of [B.toolbarGuid, B.menuGuid, B.unfiledGuid]) { const l = []; await B.fetch({ parentGuid: g }, b => l.push(b)); await B.reorder(g, l.sort((a, b) => by(a.title, b.title)).map(b => b.guid)) } draw() }, { text: "Sort A to Z" }), btn("download", "", () => { location.hash = "settings/general" }, { text: "Bring from a browser" })],
        rows: async words => (await marks()).filter(b => { const t = plain(b.title + " " + b.url + " " + b.folder); return words.every(w => t.includes(w)) }).map(b => ({ head: b.folder, line: pageLine(b, "", btn("pencil", "Edit", async () => { await win.Marks.edit(await B.fetch(b.guid), b.folder) }), btn("x", "Remove", () => win.Marks.remove([b.guid]))) }))
    }); stop = watch(["bookmark-added", "bookmark-removed", "bookmark-moved", "bookmark-title-changed", "bookmark-url-changed"], () => draw())
}
Pages.history = () => {
    const H = PlacesUtils.history; let time
    const draw = library("history", {
        empty: PRIVATE ? "A private window keeps no history." : Cfg.v.history && Cfg.v.remember ? "No history yet." : "History is turned off in Settings, Privacy.",
        tools: [btn("trash", "", async () => { if ((await win.Dialogs.card({ title: "Delete the whole history?", text: "The list of closed tabs goes too. Bookmarks and sign-ins stay.", buttons: ["Delete", "Cancel"] })).button === 0) { await H.clear(); win.Session.closed.length = 0; win.Session.touch(); win.toast("History deleted") } }, { text: "Delete all", cls: "bad" })],
        rows: async (words, n) => { const w = words.filter(Boolean).slice(0, 6), db = await PlacesUtils.promiseDBConnection(), rows = await db.execute(`SELECT url, title, last_visit_date / 1000 AS at FROM moz_places WHERE hidden = 0 AND last_visit_date > 0 AND substr(url, 1, 7) <> 'chrome:'${w.map((_, i) => ` AND (url LIKE :w${i} ESCAPE '\\' OR title LIKE :w${i} ESCAPE '\\')`).join("")} ORDER BY last_visit_date DESC LIMIT ${+n}`, Object.fromEntries(w.map((x, i) => ["w" + i, "%" + x.replace(/[%_\\]/g, "\\$&") + "%"])))
            return rows.map(r => { const p = { url: r.getResultByName("url"), title: r.getResultByName("title") }, at = r.getResultByName("at"); return { head: day(at), line: pageLine(p, clock(at), btn("x", "Remove from history", async () => { const was = await H.fetch(p.url, { includeVisits: true }); await H.remove(p.url); win.toast("Removed from history", "Undo", () => was && H.insert({ url: was.url, title: was.title, visits: was.visits.map(v => ({ date: v.date, transition: v.transition })) })) })) } }) }
    }); stop = watch(["page-visited", "page-removed", "history-cleared", "page-title-changed"], () => { clearTimeout(time); time = setTimeout(draw, 300) })
}
Pages.downloads = async () => {
    const { Downloads } = ChromeUtils.importESModule("resource://gre/modules/Downloads.sys.mjs"), { DownloadHistory } = ChromeUtils.importESModule("resource://gre/modules/DownloadHistory.sys.mjs"), list = await DownloadHistory.getList({ type: PRIVATE ? Downloads.PRIVATE : Downloads.PUBLIC, maxHistoryResults: 500 }), { size, span } = win, mine = await Downloads.getList(PRIVATE ? Downloads.PRIVATE : Downloads.PUBLIC); let time
    // those of this run are in the engine's list, older ones are notes in the history
    const forget = async d => { if (d.finalize) { await mine.remove(d); await d.finalize(true) } if (!PRIVATE) await PlacesUtils.history.remove(d.source.url) }
    const name = d => { try { return PathUtils.filename(d.target.path) } catch { return short(d.source.url) } }, date = d => +(d.endTime ?? d.startTime ?? 0)
    const line = d => {
        const on = !d.stopped, done = d.succeeded, there = done && d.target.exists !== false, r = win.Loads.rate.get(d.download ?? d), speed = r?.speed, full = d.hasProgress && d.totalBytes > 0
        const text = on ? [size(d.currentBytes) + (full ? " of " + size(d.totalBytes) : ""), speed && size(speed) + "/s", speed && full && span((d.totalBytes - d.currentBytes) / speed) + " left"].filter(Boolean).join(", ") : done ? there ? `${d.target.size ? size(d.target.size) + ", " : ""}from ${short(new URL(d.source.url).host || d.source.url)}` : "The file isn't there any more" : d.canceled ? d.hasPartialData ? `Paused at ${size(d.currentBytes)}` : "Cancelled" : "It couldn't be downloaded" + (d.error?.becauseTargetFailed ? ". Is there room on the disk?" : "")
        const say = e => { Cu.reportError(e); win.toast("That didn't work") }, l = make("div", { className: "line file", tabIndex: 0 }, icon(there ? "check" : on ? "download" : "alert-triangle", there ? "ok" : on ? "accent" : "bad"), make("span", { className: "name" }, name(d), make("small", { className: "dim" }, text), on && full && make("i", { className: "bar", style: `--done: ${d.currentBytes / d.totalBytes * 100}%` })),
            on && btn("", "", () => d.cancel(), { text: d.hasPartialData || d.tryToKeepPartialData ? "Pause" : "Cancel" }), !on && !done && btn("", "", () => d.start().catch(() => {}), { text: d.hasPartialData ? "Resume" : "Try again" }), there && btn("", "", () => win.showFile(d.target.path), { text: "Open" }), there && btn("folder", "Show in the folder", () => win.showFile(d.target.path, true)), btn("x", on ? "Cancel and forget" : "Take off the list. The file stays.", async () => { try { await forget(d) } catch (e) { say(e) } }))
        l.ondblclick = e => { if (there && !e.target.closest("button")) win.showFile(d.target.path) }; return l
    }
    const draw = library("downloads", {
        empty: "Nothing here yet. What you download is listed here.",
        tools: [btn("trash", "The files stay where they are", async () => { for (const d of await list.getAll()) if (d.stopped) await forget(d); draw() }, { text: "Clear the list" }), btn("folder", "", async () => win.showFile(await Downloads.getPreferredDownloadsDirectory()), { text: "Open the folder" })],
        rows: async words => (await list.getAll()).filter(d => words.every(w => plain(name(d) + " " + d.source.url).includes(w))).sort((a, b) => !b.stopped - !a.stopped || date(b) - date(a)).map(d => ({ head: day(date(d) || Date.now()), line: line(d) }))
    })
    const soon = () => { time ??= setTimeout(() => { time = null; draw() }, 250) }, view = { onDownloadAdded: soon, onDownloadChanged: soon, onDownloadRemoved: soon }; await list.addView(view); const end = () => list.removeView(view); addEventListener("unload", end, { once: true }); stop = end
    for (const d of await list.getAll()) if (d.succeeded) d.refresh?.().catch(() => {}) // is the file still there
}
