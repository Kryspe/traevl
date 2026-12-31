"use strict"
// Signing in: the list of logins under a field, and the question whether to save a new password. fields.sys.mjs watches the page, vault.sys.mjs has the passwords.
const V = ChromeUtils.importESModule("chrome://traevl/content/vault.sys.mjs"), { Vault } = V
const Logins = window.Logins = {
    rows: [], at: -1, filled: 0, later: null,
    /** The host whose logins may be used on this page now: none where others could read or change it, and none in tabs of agents. */
    site(b = Tabs.active.linkedBrowser) { const t = Tabs.of(b), s = b.contentPrincipal.isContentPrincipal && V.site(b.contentPrincipal.originNoSuffix); return s && s.trusted && !t?.job && !t?.lent ? s : null },
    mayAsk: async host => Cfg.v.savePasswords && !PRIVATE && !Cfg.v.neverSave.split(/\s+/).includes(host) && !await Vault.elsewhere(),
    /** News from the page. `actor` says which one, the page itself can't. */
    async hear(b, actor, what, data) {
        const s = this.site(b); if (!s) return; if (what === "login") return this.take(b, s, data); if (b !== Tabs.active.linkedBrowser) return
        this.actor = actor
        if (what === "near") Vault.load(); else if (what === "away") this.hide(); else if (what === "key") this.key(data.key)
        else if (what === "open") {
            await Vault.load(); if (b !== Tabs.active.linkedBrowser || Date.now() - this.filled < 600) return
            if (data.asks && data.kind === "login" && this.later?.origin === s.origin && Date.now() < this.later.until) { const l = this.later.login; this.later = null; return this.choose(l, s) }
            const all = Vault.find(s.host), sure = data.kind === "login" && data.empty && all.length === 1 && this.sure(all[0].host, s.host); if (sure) return this.choose(all[0], s, true)
            if (data.kind === "new") { if (Vault.state !== "ready" || !await this.mayAsk(s.host)) return; const text = V.strong(data.longest > 0 ? data.longest : 20); this.list([{ name: "Use a strong password", note: text, run: () => this.useStrong(text, s, b) }], data.at) }
            else this.list(all.map(l => ({ name: V.bare(l.user) || "No user name", note: l.host !== s.host ? l.host : "", run: () => this.choose(l, s) })), data.at)
        }
    },
    /** Is the only login there is really for this part of the site? Those of others can belong to somebody else. */
    sure(l, h) { const bare = n => n.replace(/^(www|accounts?|login|signin|auth|sso|id)\./, ""), whole = n => bare(n).split(".").length === 2; return l === h || bare(l) === bare(h) || h.endsWith("." + bare(l)) || whole(h) && whole(l) },
    list(rows, at) {
        const p = $("logins"); this.rows = rows; this.at = -1; if (!rows.length) return this.hide(); const since = Date.now()
        // whoever clicks twice shouldn't hit what has just appeared under the mouse
        $("loginsIn").replaceChildren(...rows.map(r => { const b = btn("key", "", () => { if (Date.now() - since > 350) { this.hide(); r.run() } }, { text: r.name, cls: "q" }); if (r.note) b.append(make("small", {}, r.note)); b.setAttribute("role", "option"); b.onmousedown = e => e.preventDefault(); return b }))
        p.openPopupAtScreenRect("after_start", at.left, at.top, at.width, at.height, false, false); this.actor.sendAsyncMessage("listing", true)
    },
    hide() { if (!this.rows.length) return; this.rows = []; $("logins").hidePopup(); try { this.actor.sendAsyncMessage("listing", false) } catch {} }, // the page may be gone
    key(k) { if (k === "Escape") return this.hide(); if (k === "Enter") { const r = this.rows[this.at]; this.hide(); return r?.run() } const n = this.rows.length; this.at = k === "ArrowDown" ? (this.at + 1) % n : (this.at + n - 1 - (this.at < 0 ? -1 : 0)) % n; [...$("loginsIn").children].forEach((b, i) => { b.classList.toggle("on", i === this.at); b.setAttribute("aria-selected", i === this.at) }) },
    /** Asked for with the keys or a button. */
    async open() {
        const s = this.site(); if (!s) return toast("Logins are only filled in on encrypted pages"); await Vault.load(); const manage = () => openPage("settings", "passwords"), all = Vault.find(s.host)
        if (!all.length) return toast("There is no login for " + s.host, "Passwords", manage); this.actor = Tabs.active.linkedBrowser.browsingContext.currentWindowGlobal.getActor("TraevlLogins")
        Menu.at([...all.map(l => ({ name: V.bare(l.user) || "No user name", icon: "key", keys: l.host !== s.host ? l.host : "", run: () => this.choose(l, s) })), null, { name: "Manage passwords", icon: "settings", run: manage }], $("site"))
    },
    async choose(login, s, unasked) {
        this.hide(); const { actor } = this, b = Tabs.active.linkedBrowser, password = await Vault.get(login); if (!password) return toast("The keyring didn't give the password"); if (this.site(b)?.origin !== s.origin) return
        if (unasked) this.filled = Date.now(); const done = await this.fill(actor, { origin: s.origin, unasked, user: V.bare(login.user), password }); if (done?.half) this.later = { login, origin: s.origin, until: Date.now() + 120000 }
    },
    async fill(actor, given) { let done; try { done = await actor.sendQuery("fill", given) } catch {} if (!done) toast("There is no sign-in form to fill in"); return done },
    /** Saved at once, under a name that says so, so that it can't get lost before the question is answered. */
    async useStrong(text, s, b) { const done = await this.fill(this.actor, { origin: s.origin, fresh: text }); if (!done) return; const draft = { host: s.host, user: `${V.clean(done.user)} (not saved yet ${Date.now() % 1e7})`.trim() }; this.ask(b, { host: s.host, user: V.clean(done.user), made: true, draft: await Vault.store(draft, text) ? draft : null }, text) },
    async take(b, s, { user, password }) {
        user = V.clean(user); const made = this.made?.host === s.host && this.made.password === password ? this.made : null
        if (made) return this.ask(b, { ...made.q, user: user || made.q.user }, password)
        if (!await this.mayAsk(s.host)) return; const q = await Vault.news(s.host, user, password); if (q) this.ask(b, q, password)
        else if (Vault.state === "missing" && !this.told) { this.told = true; toast("Passwords can't be saved, because no system keyring is running", "Why", () => openPage("settings", "passwords")) }
    },
    ask(b, q, password) {
        if (q.made) this.made = { host: q.host, password, q }; const over = () => { if (this.made?.password === password) this.made = null }
        const save = async ([user]) => { over(); const l = { host: q.host, user: q.update ? q.user : V.clean(user) }; if (!await Vault.store(l, password)) return this.ask(b, { ...q, user: l.user }, password), toast("The keyring refused, so the password isn't saved"); if (q.draft) await Vault.clear(q.draft); toast("Password saved") }
        Asks.show({ browser: b, key: "login", stays: true, icon: "key", text: q.made ? `Keep the password made for ${q.host}?` : `${q.update ? "Update" : "Save"} the password for ${q.host}?` + (q.update && q.user ? ` (${q.user})` : ""), fields: q.update ? [] : [{ name: "User name", value: q.user }],
            buttons: [{ name: q.update ? "Update" : "Save", main: true, run: save }, { name: q.made ? "Throw it away" : "Not now", run: () => { over(); if (q.draft) Vault.clear(q.draft) } }, !q.made && { name: "Never here", run: () => Cfg.set("neverSave", (Cfg.v.neverSave + " " + q.host).trim()) }].filter(Boolean) })
    },
}
