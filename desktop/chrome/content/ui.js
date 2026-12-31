"use strict"
// The pieces our window is made of: buttons, menus, questions above the page, dialogs and short notes.
const parts = ChromeUtils.importESModule("chrome://traevl/content/parts.sys.mjs"); parts.start()
const { PrivateBrowsingUtils } = ChromeUtils.importESModule("resource://gre/modules/PrivateBrowsingUtils.sys.mjs")
const PRIVATE = PrivateBrowsingUtils.isWindowPrivate(window)
/** Under a button, towards the middle of the window. */
const below = e => e.getBoundingClientRect().left > innerWidth / 2 ? "bottomright topright" : "bottomleft topleft"
/** A menu. A row is {name, icon, keys, run, off, bad, rows}, or null for a line. `rows` opens beside it. */
const Menu = window.Menu = {
    fill(popup, rows) {
        popup.replaceChildren(); popup.classList.toggle("has", rows.some(r => r?.icon || r?.tint))
        for (const r of rows.filter((r, i, a) => r || i && a[i - 1] && i < a.length - 1)) {
            if (!r) { popup.append(document.createXULElement("menuseparator")); continue }
            const m = document.createXULElement(r.rows ? "menu" : "menuitem"); m.setAttribute("label", r.name); if (ICONS[r.icon]) m.dataset.i = ICONS[r.icon]; if (r.tint) { m.dataset.i = "●"; m.style.setProperty("--tint", r.tint) }
            if (r.keys) m.setAttribute("acceltext", r.keys); if (r.off) m.setAttribute("disabled", "true"); if (r.bad) m.className = "bad"; if (r.id) m.id = r.id
            if (r.rows) { const p = document.createXULElement("menupopup"); this.fill(p, r.rows); m.append(p) } else m.addEventListener("command", e => { e.stopPropagation(); r.run?.(e) })
            popup.append(m)
        }
    },
    at(rows, where, popup = $("menu")) {
        popup.hidePopup(); this.fill(popup, rows)
        if (where instanceof Element) popup.openPopup(where, below(where), 0, 2); else popup.openPopupAtScreen(where.screenX, where.screenY, true)
    },
}

/** Questions of a page, above the page. Only we draw here, so no page can fake one or answer it. `gone` runs when it goes away without an answer. */
const Asks = window.Asks = {
    list: [],
    show({ browser, key, icon: name = "info-circle", text, choices = [], fields = [], buttons, gone, stays }) {
        if (key) this.list.filter(a => a.key === key && a.browser === browser).forEach(a => a.close())
        const picks = choices.map(c => c.of.length > 1 ? make("select", { ariaLabel: c.name }, c.of.map((n, i) => make("option", { value: i }, n))) : null), typed = fields.map(f => make("input", { type: "text", value: f.value, placeholder: f.name, ariaLabel: f.name, spellcheck: false })), a = { browser, key, stays, done: false }
        a.close = yes => { if (a.done) return; a.done = true; this.list = this.list.filter(x => x !== a); a.row.remove(); if (!yes) gone?.() }
        a.row = make("div", { className: "asks", role: "alertdialog", ariaLabel: text }, icon(name), make("p", {}, text), picks.filter(Boolean), typed, buttons.map(b => btn(b.icon, "", () => { a.close(true); b.run?.(fields.length ? typed.map(i => i.value) : picks.map(p => p ? +p.value : 0)) }, { text: b.name, cls: b.main ? "main" : "" })))
        this.list.push(a); $("asks").append(a.row); this.draw(); return a
    },
    draw() { const now = window.Tabs?.active?.linkedBrowser; for (const a of this.list) a.row.hidden = !!a.browser && a.browser !== now },
    left(browser, all) { this.list.filter(a => a.browser === browser && (all || !a.stays)).forEach(a => a.close()) }, // the page is gone
}
/** For the engine's own questions (security keys): the same bar, in the way they ask for it. */
window.PopupNotifications = {
    all: new Map(),
    show(browser, id, message, anchor, main, more = [], o = {}) {
        const n = { id, browser, remove: () => a.close() }, run = b => ({ name: b.label, main: b === main, run: () => { try { b.callback?.({ checkboxChecked: false, source: "button" }) } finally { over() } } }), over = () => { if (this.all.delete(id)) o.eventCallback?.("removed") }
        const a = Asks.show({ browser, key: id, icon: "key", text: message.replace("<>", o.name ?? "").replace("{}", o.secondName ?? ""), stays: o.persistent, gone: over, buttons: [main, ...more].filter(Boolean).map(run) }); this.all.set(id, n); return n
    },
    getNotification(id) { return this.all.get(id) ?? null }, remove(n) { n.remove() }, locationChange() {}, get isPanelOpen() { return false },
}

const Dialogs = window.Dialogs = {
    /** Shows a card in the middle and waits: {button, value, user, pass, checked, picked}. A browser's card is only there while its tab is. */
    card({ browser, title, text, list = [], icon: pic, fields = [], check, choose, buttons, focus = 0, till }) {
        return new Promise(done => {
            const inputs = fields.map(f => make("input", { type: f.secret ? "password" : "text", value: f.value ?? "", ariaLabel: f.name, placeholder: f.name })), box = check && make("input", { type: "checkbox", checked: !!check.on }), pick = choose && make("select", { size: Math.min(8, choose.length) }, choose.map((n, i) => make("option", { value: i, selected: !i }, n)))
            const end = button => { if (!veil.isConnected) return; veil.remove(); Dialogs.draw(); done({ button, values: inputs.map(i => i.value), checked: box?.checked, picked: pick ? +pick.value : 0 }); if (!Asks.quiet) window.Tabs?.active?.linkedBrowser.focus() }
            const foot = buttons.map((n, i) => btn("", "", () => end(i), { text: n, cls: i === 0 ? "main" : "" }))
            const card = make("div", { className: "dialog", role: "alertdialog", ariaLabel: title || text, tabIndex: -1 }, pic && make("img", { src: pic, className: "pic", alt: "" }), title && make("h2", {}, title), text && make("p", {}, text), list.length > 0 && make("ul", {}, list.map(l => make("li", {}, l))), inputs, pick, box && make("label", {}, box, check.name), make("footer", {}, foot))
            const veil = make("div", { className: "veil" }, card); veil.browser = browser
            card.onkeydown = e => { e.stopPropagation(); if (e.key === "Escape") end(Math.max(1, buttons.length > 1 ? 1 : 0)); else if (e.key === "Enter" && e.target.localName === "input") end(0); else if (e.key === "Tab") { const f = [...card.querySelectorAll("input,select,button")], at = f.indexOf(document.activeElement) + (e.shiftKey ? -1 : 1); e.preventDefault(); f.at(at % f.length).focus() } }
            $("dialogs").append(veil); this.draw(); till?.then(() => end(-1)); (inputs[0] ?? pick ?? foot[focus]).focus(); inputs[0]?.select()
        })
    },
    draw() { const now = window.Tabs?.active?.linkedBrowser; for (const v of $("dialogs").children) v.hidden = !!v.browser && v.browser !== now },
    /** alert, confirm, prompt and sign-in questions of pages, answered the way the engine wants it. */
    async open(browser, a, till) {
        const t = a.promptType, S = Services.prompt, words = { [S.BUTTON_TITLE_OK]: "OK", [S.BUTTON_TITLE_CANCEL]: "Cancel" }, ask = /^prompt/.test(t)
        const buttons = t === "alert" || t === "alertCheck" ? ["OK"] : a.inPermitUnload ? ["Leave", "Stay"] : t === "confirmEx" ? [a.button0Label, a.button1Label, a.button2Label].filter(Boolean) : [a.button0Label || "OK", a.button1Label || "Cancel"]
        const fields = t === "prompt" ? [{ name: "", value: a.value }] : t === "promptUserAndPass" ? [{ name: "User name", value: a.user }, { name: "Password", value: a.pass, secret: true }] : t === "promptPassword" ? [{ name: "Password", value: a.pass, secret: true }] : []
        const host = a.promptPrincipal ? parts.siteOf(a.promptPrincipal) : honestHost(browser.currentURI), r = await this.card({ browser, till, title: a.inPermitUnload ? "Leave this page?" : ask && t !== "prompt" ? a.title || "Sign in" : `${host || "This page"} says`, text: a.inPermitUnload ? "What you wrote there may not be saved." : a.text?.slice(0, 10000), fields, check: a.checkLabel && { name: a.checkLabel, on: a.checked }, choose: t === "select" ? a.list : null, buttons: buttons.length ? buttons : ["OK"] })
        const out = { ...a, ok: r.button === 0, buttonNumClicked: r.button < 0 ? 1 : r.button, checked: r.checked, promptAborted: r.button < 0, selected: r.picked }; delete out.promptPrincipal
        if (r.button === 0) { if (t === "prompt") out.value = r.values[0]; if (t === "promptUserAndPass") [out.user, out.pass] = r.values; if (t === "promptPassword") out.pass = r.values[0] }
        return out
    },
}

/** A short note at the bottom, with one thing to do about it perhaps. */
let toastTime = 0
window.toast = (text, action, run) => {
    const t = $("toast"), hide = () => { t.hidden = true }; clearTimeout(toastTime)
    t.replaceChildren(make("span", {}, text), action ? btn("", "", () => { hide(); run() }, { text: action, cls: "main" }) : btn("x", "Close", hide)); t.hidden = false
    toastTime = setTimeout(hide, action ? 9000 : 5000)
}
/** A note that points at a place on the page, such as “Please fill out this field”. */
window.tellAt = (text, r, position) => { const p = $("note"); if (!text) return p.hidePopup(); $("noteIn").textContent = text; if (r) p.openPopupAtScreenRect(position || "after_start", r.left, r.top, r.width, r.height, false, false) }
/** A small panel under a button, for the site and the like. */
function card(under, ...inside) { const p = $("card"); if (p.state === "open" && p.under === under) return p.hidePopup(); p.under = under; $("cardIn").replaceChildren(...inside.flat().filter(Boolean)); p.openPopup(under, below(under), 0, 4) }
