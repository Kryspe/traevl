"use strict"
// What our own pages share: the start page, bookmarks, history, downloads and settings. They run in the browser itself, so they cost no process.
const { marks, folderFor, browsers, bring, takeOver } = ChromeUtils.importESModule("chrome://traevl/content/places.sys.mjs"), { PlacesUtils } = ChromeUtils.importESModule("resource://gre/modules/PlacesUtils.sys.mjs")
const win = browsingContext.embedderElement.documentGlobal, PRIVATE = ChromeUtils.importESModule("resource://gre/modules/PrivateBrowsingUtils.sys.mjs").PrivateBrowsingUtils.isWindowPrivate(win)
const Pages = {}, put = wear(window), plain = s => s.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase(), short = url => { try { return honest(url).replace(/^https?:\/\/(www\.)?|\/$/g, "") } catch { return url } }
const go = (url, e) => { const back = e && (e.button === 1 || e.ctrlKey); back ? win.Tabs.add(url, { active: false, opener: win.Tabs.of(browsingContext.embedderElement) }) : win.Tabs.go(url) }
/** A line with a page: its icon, name, address and what can be done with it. */
function pageLine(p, note, ...buttons) {
    const r = make("div", { className: "line", tabIndex: 0, role: "link", ariaLabel: p.title || p.url }, make("img", { className: "pic", alt: "", loading: "lazy", src: "page-icon:" + p.url }), make("span", { className: "name" }, p.title || short(p.url)), make("span", { className: "dim" }, short(p.url)), note && make("span", { className: "dim note" }, note), buttons)
    r.onclick = r.onauxclick = e => { if (e.button < 2 && !e.target.closest("button")) go(p.url, e) }; r.onkeydown = e => { if (e.target !== r) return; if (e.key === "Enter") go(p.url, e); const n = e.key === "ArrowDown" ? r.nextElementSibling : e.key === "ArrowUp" ? r.previousElementSibling : null; if (n) { e.preventDefault(); (n.classList.contains("line") ? n : e.key === "ArrowDown" ? n.nextElementSibling : n.previousElementSibling)?.focus() } }
    r.title = p.url; return r
}
/** The browsers on this computer to bring bookmarks and history from. */
function bringRow() {
    const box = make("div", { className: "flow" }, make("span", { className: "dim" }, "Looking…"))
    browsers().then(l => box.replaceChildren(...l.map(b => btn("download", b.path, async (e, n) => { n.disabled = true; try { const r = await bring(b), o = b.own && await takeOver(b, win); win.toast(`${r.marks} bookmarks and ${r.pages} pages of history came from ${b.name}${o ? `, with your settings and ${o.tabs} open tabs` : ""}`) } catch (x) { Cu.reportError(x); win.toast("That couldn't be read. Close that browser and try again.") } n.disabled = false }, { text: b.own ? b.name + ", with settings and tabs" : b.name })), ...(l.length ? [] : [make("span", { className: "dim" }, "No other browser found here.")])))
    return box
}
const Themes = [["dark", "Dark"], ["oled", "Black"], ["light", "Light"], ["system", "As the system"]]
function themeRow() {
    const { look } = ChromeUtils.importESModule("chrome://traevl/content/cfg.sys.mjs"), box = make("div", { className: "themes", role: "radiogroup", ariaLabel: "Theme" }), draw = () => box.replaceChildren(...Themes.map(([id, name]) => { const c = look({ ...Cfg.v, theme: id }, !matchMedia("(-moz-system-dark-theme)").matches), b = make("button", { className: "theme", role: "radio", type: "button" }, make("i", { style: `background: ${c["--bg"]}; border-color: ${c["--line-soft"]}` }, make("i", { style: `background: ${c["--surface2"]}` }), make("i", { style: `background: ${c["--accent"]}` })), name); b.setAttribute("aria-checked", Cfg.v.theme === id); b.onclick = () => { Cfg.set("theme", id); box.querySelector("[aria-checked=true]").focus() }; return b }))
    draw(); Cfg.on(c => { if (c.includes("theme") || c.includes("accent")) draw() }, window); return box
}
/** A switch. */
function toggle(name, on, run) { const b = make("button", { className: "switch", type: "button", role: "switch", ariaLabel: name }, make("i")); b.setAttribute("aria-checked", !!on); b.onclick = () => { const to = b.getAttribute("aria-checked") !== "true"; b.setAttribute("aria-checked", to); run(to) }; return b }
