"use strict"
// The smallest pieces: icons, buttons, switches. The window uses them and so do our own pages.
const { Cfg, wear, honest, honestHost } = ChromeUtils.importESModule("chrome://traevl/content/cfg.sys.mjs"); window.Cfg = Cfg
const $ = id => document.getElementById(id)
const make = (tag, props = {}, ...inside) => { const e = document.createElementNS("http://www.w3.org/1999/xhtml", tag); for (const [k, v] of Object.entries(props)) k in e && k !== "role" ? e[k] = v : e.setAttribute(k, v); e.append(...inside.flat().filter(x => x != null && x !== false)); return e }
// a small cut of Tabler Icons (MIT)
const ICONS = Object.fromEntries("arrow-left ea19 arrow-right ea1f refresh eb13 x eb55 home eac1 search eb1c lock eae2 lock-open eae1 world eb54 star eb2e star-filled f6a6 download ea96 shield eb24 shield-off ecf8 sparkles f6d7 settings eb20 dots-vertical ea94 plus eb0b layout-sidebar eada history ebea bookmarks ed08 trash eb41 copy ea7a external-link ea99 folder eaad check ea5e chevron-right ea61 chevron-down ea5f palette eb01 adjustments ea03 eye-off ecf0 code ea77 keyboard ebd6 info-circle eac5 cpu ef8e key eac7 player-stop ed4a send eb1e zoom-in eb56 zoom-out eb57 printer eb0e volume eb51 volume-off f1c3 pencil eb04 moon eaf8 sun eb30 bell ea35 camera ea54 puzzle eb10 alert-triangle ea06 file eaa4 clock ea70 arrow-back-up eb77 microphone eaf0 map-pin eae8 device-desktop ea89 help eabf minus eaf2 maximize eaea clipboard ea6f pin ec9c file-search ed5d circle-half-2 eff3 arrow-up ea25 player-play ed46 user eb4d player-pause ed45 robot f00b book efc5 layout-columns ead4 bolt ea38".split(" ").map((x, i, a) => i % 2 ? null : [x, String.fromCodePoint(parseInt(a[i + 1], 16))]).filter(Boolean))
const icon = (name, cls = "") => make("span", { className: "i " + cls, "aria-hidden": "true" }, ICONS[name] ?? "")
/** A button. `text` is written on it, `hint` is its tooltip and what a screen reader says. */
function btn(name, hint, run, { text, cls = text ? "" : "q", id, on } = {}) {
    const b = make("button", { className: cls + (on ? " on" : ""), type: "button", ...(id && { id }) }, name && icon(name), text != null && make("span", {}, text))
    if (hint && hint !== text) { b.setAttribute(document.documentElement.localName === "window" ? "tooltiptext" : "title", hint); b.ariaLabel = hint } if (run) b.onclick = e => run(e, b); return b
}
const cut = (s, n) => s.length > n ? s.slice(0, n - 1) + "…" : s
/** {name, on, run}: a line with a switch. */
const lineSwitch = (name, on, run, hint) => { const b = btn("", "", () => { on = !on; b.setAttribute("aria-checked", on); b.classList.toggle("on", on); b.lastChild.textContent = on ? "On" : "Off"; run(on) }, { text: on ? "On" : "Off", on }); b.setAttribute("role", "switch"); b.setAttribute("aria-checked", on); b.ariaLabel = name; return make("div", { className: "row" }, make("div", {}, name, hint && make("p", {}, hint)), b) }
/** The text of an AI as elements: titles, lists, bold, underlined, code. Everything else in it stays text, because a hostile page could make the AI write a picture whose address leaks what was read. `open` makes links that somebody has to click, with the site beside their name. */
function pretty(text, open) {
    const out = document.createDocumentFragment(), H = (t, ...x) => make(t, {}, ...x)
    const link = (url, name) => { let host = ""; try { host = honestHost(Services.io.newURI(url)).replace(/^www\./, "") } catch {} const a = make("a", { href: url, title: url }, name ?? cut(url, 60)); a.onclick = a.onauxclick = e => { e.preventDefault(); open(url, e) }; return name && !name.includes(host) ? H("span", a, ` (${host})`) : a }
    const line = s => { const l = []; let at = 0; for (const m of s.matchAll(/`([^`\n]+)`|\*\*([^*\n]+)\*\*|__(?=\S)(.+?)__|\[([^\]\n]+)\]\((https?:\/\/[^\s)]+)\)|(https?:\/\/[^\s<>"]*[^\s<>".,;:!?)&*_`])/g)) { if ((m[4] || m[6]) && !open) continue; l.push(s.slice(at, m.index), m[1] ? H("code", m[1]) : m[2] ? H("b", line(m[2])) : m[3] ? H("u", line(m[3])) : m[4] ? link(m[5], m[4]) : link(m[6])); at = m.index + m[0].length } return [...l, s.slice(at)] }
    text.split(/^```.*\n([\s\S]*?)\n?(?:^```$|$(?![\s\S]))/m).forEach((part, i) => {
        if (i % 2) return out.append(H("pre", part)); let list = null
        for (const l of part.split("\n")) {
            const t = l.match(/^#{1,6} +(.+?)[ #]*$/), b = l.match(/^(\s*)[-*•] +(.*)$/); if (b) { if (!list) out.append(list = H("ul")); const x = H("li", line(b[2])); if (b[1].length > 1) x.className = "in"; list.append(x); continue }
            if (l.trim()) { list = null; out.append(t ? H("h4", line(t[1].replace(/\*\*|__/g, ""))) : H("p", line(l))) }
        }
    }); return out
}
