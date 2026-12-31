// Bookmarks and history: the flat list our pages show, and bringing them from other browsers. Those files are only copied, never changed.
const lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { PlacesUtils: "resource://gre/modules/PlacesUtils.sys.mjs", Sqlite: "resource://gre/modules/Sqlite.sys.mjs" })
const roots = () => { const B = lazy.PlacesUtils.bookmarks; return [B.toolbarGuid, B.menuGuid, B.unfiledGuid, B.mobileGuid] }
/** Every bookmark with the path of its folder: [{guid, url, title, folder}]. Those at the top come first. */
export async function marks() {
    const out = [], walk = (node, path) => { for (const c of node?.children ?? []) if (c.uri) { if (!c.uri.startsWith("place:")) out.push({ guid: c.guid, url: c.uri, title: c.title || c.uri, folder: path }) } else if (c.children || c.typeCode === 2) walk(c, path ? path + " / " + c.title : c.title || "Folder") }
    for (const r of roots()) walk(await lazy.PlacesUtils.promiseBookmarksTree(r), ""); return out.sort((a, b) => !!a.folder - !!b.folder) // stable, so the order inside stays
}
/** The folder with this path, made when it isn't there. Without a path it is the bookmarks bar. */
export async function folderFor(path) {
    const B = lazy.PlacesUtils.bookmarks, names = path.split(" / ").map(s => s.trim()).filter(Boolean)
    if (!names.length) return B.toolbarGuid
    const find = async (at, [name, ...rest]) => { const inside = []; await B.fetch({ parentGuid: at }, b => inside.push(b)); const f = inside.find(b => b.type === B.TYPE_FOLDER && b.title === name); return f ? rest.length ? find(f.guid, rest) : f.guid : null }
    for (const r of roots()) { const f = await find(r, names); if (f) return f }
    let at = B.toolbarGuid; for (const name of names) at = await find(at, [name]) ?? (await B.insert({ parentGuid: at, type: B.TYPE_FOLDER, title: name })).guid; return at
}
const HOMES = [["Trævl", ".local/share/traevl"], ["Firefox", ".mozilla/firefox"], ["Firefox", ".config/mozilla/firefox"], ["Firefox", ".var/app/org.mozilla.firefox/.mozilla/firefox"], ["Firefox", "snap/firefox/common/.mozilla/firefox"], ["LibreWolf", ".librewolf"], ["LibreWolf", ".config/librewolf/librewolf"], ["LibreWolf", ".var/app/io.gitlab.librewolf-community/.librewolf"], ["Zen", ".zen"], ["Zen", ".config/zen"], ["Zen", ".var/app/app.zen_browser.zen/.zen"], ["Floorp", ".floorp"], ["Waterfox", ".waterfox"],
    ["Chrome", ".config/google-chrome"], ["Chrome", ".var/app/com.google.Chrome/config/google-chrome"], ["Chromium", ".config/chromium"], ["Chromium", ".var/app/org.chromium.Chromium/config/chromium"], ["Brave", ".config/BraveSoftware/Brave-Browser"], ["Brave", ".var/app/com.brave.Browser/config/BraveSoftware/Brave-Browser"], ["Edge", ".config/microsoft-edge"], ["Vivaldi", ".config/vivaldi"], ["Opera", ".config/opera"]]
/** Profiles with something in them, the last used first: [{name, path}]. */
export async function browsers(home = Services.dirsvc.get("Home", Ci.nsIFile).path) {
    const found = [], own = PathUtils.profileDir
    for (const [name, rel] of HOMES) {
        const root = PathUtils.join(home, ...rel.split("/")), inside = await IOUtils.getChildren(root).catch(() => null); if (!inside) continue
        for (const p of name === "Trævl" ? [root] : [root, ...inside]) {
            if (/Guest Profile$|System Profile$/.test(p) || p === own) continue
            const times = await Promise.all(["places.sqlite", "History", "Bookmarks", "history.json"].map(f => IOUtils.stat(PathUtils.join(p, f)).then(s => s.type === "regular" ? s.lastModified : 0, () => 0))), at = Math.max(...times); if (at) found.push({ name, path: p, at })
        }
    }
    found.sort((a, b) => b.at - a.at); const label = f => found.filter(x => x.name === f.name).length > 1 ? `${f.name} (${PathUtils.filename(f.path).replace(/^[^.]*\.(?=.)/, "")})` : f.name // Firefox puts random letters before the name
    return found.map(f => ({ name: label(f), path: f.path, own: f.name === "Trævl" }))
}
const web = u => /^https?:\/\//.test(u ?? "")
/** What a profile holds: {marks: [{url, title, folder}], visits: [{url, title, at}]}. */
export async function read({ path, own }) {
    const at = f => PathUtils.join(path, f), json = f => IOUtils.readJSON(at(f)).catch(() => null)
    if (own) return { marks: (await json("bookmarks.json") ?? []).filter(b => web(b?.url)).map(b => ({ url: b.url, title: b.title, folder: b.folder ?? "" })), visits: (await json("history.json") ?? []).filter(v => web(v?.url) && v.at).map(v => ({ url: v.url, title: v.title, at: +v.at })) }
    if (await IOUtils.exists(at("places.sqlite"))) return ask(at("places.sqlite"), {
        marks: `WITH RECURSIVE f(id, path) AS (SELECT id, '' FROM moz_bookmarks WHERE guid IN ('menu________', 'toolbar_____', 'unfiled_____', 'mobile______') UNION ALL SELECT b.id, f.path || iif(f.path = '', '', ' / ') || ifnull(b.title, '') FROM moz_bookmarks b JOIN f ON b.parent = f.id WHERE b.type = 2)
            SELECT p.url AS url, coalesce(nullif(b.title, ''), nullif(p.title, ''), p.url) AS title, f.path AS folder FROM moz_bookmarks b JOIN f ON b.parent = f.id JOIN moz_places p ON p.id = b.fk WHERE b.type = 1 AND substr(p.url, 1, 4) = 'http' ORDER BY f.path, b.position`,
        visits: "SELECT url, title, last_visit_date / 1000 AS at FROM moz_places WHERE hidden = 0 AND last_visit_date > 0 AND substr(url, 1, 4) = 'http' ORDER BY last_visit_date DESC LIMIT 5000" })
    const out = { marks: [], visits: [] }, file = await json("Bookmarks"), walk = (n, p) => { for (const c of n?.children ?? []) if (c.type === "folder") walk(c, p ? p + " / " + c.name : c.name); else if (web(c.url)) out.marks.push({ url: c.url, title: c.name || c.url, folder: p }) }
    for (const r of ["bookmark_bar", "other", "synced"]) walk(file?.roots?.[r], "")
    if (await IOUtils.exists(at("History"))) out.visits = (await ask(at("History"), { visits: "SELECT url, title, last_visit_time / 1000 - 11644473600000 AS at FROM urls WHERE hidden = 0 AND last_visit_time > 0 AND substr(url, 1, 4) = 'http' ORDER BY last_visit_time DESC LIMIT 5000" })).visits
    return out
}
/** Asks a private copy, because a running browser keeps its own file locked. */
async function ask(file, questions) {
    const dir = await IOUtils.createUniqueDirectory(PathUtils.tempDir, "traevl-bring", 0o700), copy = PathUtils.join(dir, "copy.sqlite")
    try {
        await IOUtils.copy(file, copy); await IOUtils.copy(file + "-wal", copy + "-wal").catch(() => {}) // the latest changes wait in a file next to it
        const db = await lazy.Sqlite.openConnection({ path: copy }), out = {}
        try { for (const [k, q] of Object.entries(questions)) out[k] = (await db.execute(q)).map(r => Object.fromEntries(["url", "title", ...(k === "marks" ? ["folder"] : ["at"])].map(n => [n, r.getResultByName(n)]))).filter(x => web(x.url)) } finally { await db.close() }
        return out
    } finally { await IOUtils.remove(dir, { recursive: true, ignoreAbsent: true }) }
}
/** From the Trævl before this one also the settings, the scripts and the open tabs. They land in the window `win`, not loaded until they are opened. What is set there replaces what is set here. */
export async function takeOver({ path }, win) {
    const { Cfg, fitting } = ChromeUtils.importESModule("chrome://traevl/content/cfg.sys.mjs"), { FOLDER } = ChromeUtils.importESModule("chrome://traevl/content/scripts.sys.mjs")
    const config = PathUtils.join(Services.dirsvc.get("Home", Ci.nsIFile).path, ".config", "traevl"), json = (...p) => IOUtils.readJSON(PathUtils.join(...p)).catch(() => null)
    const { welcomed, ...set } = fitting(await json(config, "settings.json") ?? {}); Cfg.replace({ ...Cfg.v, ...set })
    for (const f of await IOUtils.getChildren(PathUtils.join(config, "scripts")).catch(() => [])) if (/\.(js|css)$/.test(f)) { const to = PathUtils.join(FOLDER, PathUtils.filename(f)); await IOUtils.makeDirectory(FOLDER, { ignoreExisting: true }); if (!await IOUtils.exists(to)) await IOUtils.copy(f, to) }
    const open = await json(path, "session.json"), have = new Set(win.Tabs.all.flatMap(t => [t.url, t.wants])), tabs = (Array.isArray(open) ? open : []).filter(t => web(t?.url) && !t.job && !have.has(t.url) && have.add(t.url)) // those of agents belong to jobs that aren't here
    for (const t of tabs) win.Tabs.add(null, { active: false, pinned: !!t.pinned, space: win.Tabs.spaceOf(t.space ?? ""), state: { url: t.url, title: String(t.title || t.url), pinned: !!t.pinned, used: +t.used || 0, entries: [] } }); win.setTimeout(() => win.Tabs.warm(), 1500)
    return { settings: Object.keys(set).length, tabs: tabs.length }
}
/** Adds what isn't here yet. Says how many bookmarks and pages came. */
export async function bring(from) {
    const { marks: theirs, visits } = await read(from), P = lazy.PlacesUtils, have = new Set((await marks()).map(b => b.url)), fresh = theirs.filter(b => { try { b.url = new URL(b.url).href } catch { return false } return !have.has(b.url) && have.add(b.url) })
    for (const path of new Set(fresh.map(b => b.folder))) await P.bookmarks.insertTree({ guid: await folderFor(path), children: fresh.filter(b => b.folder === path).map(b => ({ url: b.url, title: b.title })) })
    const pages = visits.filter(v => URL.canParse(v.url)).map(v => ({ url: v.url, title: v.title || undefined, visits: [{ date: new Date(Math.min(v.at, Date.now())) }] }))
    if (pages.length) await P.history.insertMany(pages); return { marks: fresh.length, pages: pages.length }
}
