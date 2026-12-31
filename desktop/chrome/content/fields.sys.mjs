// Finds sign-in forms, only on the page itself and never in frames. It says what happened and where; what goes in comes from the window.
const attribute = (e, k) => e.getAttribute(k) ?? "", uses = (e, what) => attribute(e, "autocomplete").toLowerCase().split(/\s+/).includes(what)
const shown = e => !e.disabled && !e.readOnly && e.getClientRects().length > 0 && e.checkVisibility({ visibilityProperty: true })
export class TraevlLoginsChild extends JSWindowActorChild {
    passwords = new WeakSet; offered = new WeakSet; field = null; name = ""; tabbed = -1e9; grabbed = -1e9 // passwords stay passwords while the page shows them as text
    isPassword(e) { return (e.type === "password" || this.passwords.has(e)) && !uses(e, "one-time-code") && !/\bcc-/.test(attribute(e, "autocomplete")) }
    isText(e) { return /^(text|email|tel)$/.test(e.type) && !this.passwords.has(e) && !uses(e, "one-time-code") }
    // some pages build every field as a part of its own (shadow roots), so there the whole page is searched
    inputs(root) { const deep = r => [...r.querySelectorAll("*")].flatMap(e => e.localName === "input" ? [e] : e.openOrClosedShadowRoot ? deep(e.openOrClosedShadowRoot) : []), here = [...root.querySelectorAll("input")]; return (here.length ? here : deep(this.document)).filter(shown) }
    isName(e) { // for forms that ask for the password later
        if (!this.isText(e)) return false; const own = attribute(e, "name") + " " + e.id, form = e.form ? ["id", "class", "action", "name"].map(k => attribute(e.form, k)).join(" ") : "", l = this.document.location
        return uses(e, "username") || /user.?(name|id)|login|identifi|uzivatel/i.test(own) || (e.type === "email" || uses(e, "email") || /e.?mail|jmeno/i.test(own)) && /log.?in|sign.?in|auth|account|session|prihl/i.test(l.host + l.pathname + " " + form)
    }
    parts(e) {
        const all = this.inputs(e.getRootNode()).filter(x => x.form === e.form), pass = all.filter(x => this.isPassword(x)), at = all.indexOf(pass[0]), text = x => this.isText(x)
        const user = all.find(x => text(x) && uses(x, "username")) ?? (at > 0 ? all.slice(0, at).findLast(text) : undefined) ?? (this.isName(e) ? e : undefined), joining = /sign.?up|regist|join|create/i.test(this.document.location.pathname)
        // Two passwords: a new one and again. Three: the old one first. Only a form for signing in can take a passkey, whatever it calls its password.
        const fresh = all.some(x => uses(x, "webauthn")) ? [] : pass.filter((x, i) => uses(x, "new-password") || !uses(x, "current-password") && (joining || pass.length === 2 || pass.length > 2 && i > 0))
        return { user, pass, fresh }
    }
    kind(e) { if (e?.localName !== "input" || !shown(e)) return ""; const p = this.parts(e); return p.fresh.includes(e) ? "new" : p.pass.includes(e) || p.user === e && (!p.pass.length || p.fresh.length < p.pass.length) ? "login" : "" }
    untouched(e) { const p = this.parts(e); return ![e, p.user, ...p.pass].some(x => x && (x.value || this.offered.has(x))) } // one click has filled them in: the next one shows the list
    tell(what, e = this.field) { this.sendAsyncMessage(what, e?.isConnected ? { kind: this.kind(e), asks: this.isPassword(e) && !e.value, empty: this.untouched(e), at: (({ left, top, width, height }) => ({ left, top, width, height }))(this.contentWindow.windowUtils.getElementBoundingScreenRect(e)), longest: e.maxLength } : {}) }
    show(e) { this.field = e; this.open = true; this.tell("open") }
    hide() { if (this.open) { this.open = this.listing = false; this.sendAsyncMessage("away", {}) } }
    /** Tells what is being sent, only after a click or a key, so that a page can't ask to save things by itself. */
    grab(e) {
        const now = Date.now(); if (!e || !this.document.hasValidTransientUserGestureActivation || now - this.grabbed < 1000) return; const p = this.parts(e), full = p.pass.filter(x => x.value); if (!full.length) return
        const hidden = [...this.document.querySelectorAll("input")].find(x => uses(x, "username") && x.value); this.grabbed = now
        this.sendAsyncMessage("login", { user: p.user?.value.trim() || hidden?.value.trim() || this.name, password: (full.find(x => p.fresh.includes(x)) ?? full[0]).value })
    }
    /** The rest is only listened to on pages with a sign-in form. */
    arm() { const d = this.document; if (this.armed === d) return; this.armed = d; for (const t of ["submit", "input", "scroll", "resize", "focusout"]) (t === "resize" ? this.contentWindow : d).addEventListener(t, this, { capture: true, mozSystemGroup: true, passive: true }) }
    handleEvent(e) {
        const at = e.composedTarget ?? e.target, input = at?.localName === "input" ? at : null
        switch (e.type) {
            case "DOMFormHasPassword": case "DOMInputPasswordAdded": case "DOMPossibleUsernameInputAdded": this.arm(); if (!this.near) { this.near = true; this.sendAsyncMessage("near", {}) } return
            case "focusin": {
                if (!input) return; if (input.type === "password") this.passwords.add(input); if (!this.kind(input)) return; this.arm(); this.field = input
                Date.now() - this.tabbed < 300 ? this.show(input) : this.sendAsyncMessage("near", {}); return // moving here with Tab opens the list, a page moving the focus by itself doesn't
            }
            case "focusout": if (input && this.isText(input) && this.kind(input)) this.name = input.value.trim(); return this.hide()
            case "click": {
                if (!e.isTrusted || e.button) return; if (this.kind(input)) return this.show(input)
                // forms without a real "submit" button
                const b = e.composedPath().find(x => x.matches?.("button, [role=button], input[type=button]")), says = (b?.innerText || b?.value || b?.getAttribute("aria-label") || "").trim(); if (says.length < 3 || /show|hide|forgot|reset|cancel|zobraz|skr[yý]|zapomen|zru[sš]/i.test(says)) return
                return this.grab(this.inputs(b.getRootNode()).findLast(x => this.isPassword(x) && x.value && x.compareDocumentPosition(b) & 4))
            }
            case "keydown":
                if (!e.isTrusted) return
                // the page keeps the keyboard while the list is open, but this comes before its own listeners. Enter still sends the form until something is picked
                if (this.listing && (/^(ArrowDown|ArrowUp|Escape)$/.test(e.key) || e.key === "Enter" && this.moved)) { e.preventDefault(); e.stopImmediatePropagation(); if (e.key.startsWith("Arrow")) this.moved = true; this.sendAsyncMessage("key", { key: e.key }) }
                else if (e.key === "Tab") this.tabbed = Date.now(); else if (e.key === "ArrowDown" && !this.open && this.kind(input)) this.show(input); else if (e.key === "Enter" && input && this.isPassword(input)) this.grab(input)
                return
            case "submit": return this.grab([...at.getRootNode().querySelectorAll("input")].find(x => x.form === at && this.isPassword(x) && shown(x) && x.value))
            case "input": if (e.isTrusted && !this.filling) this.hide(); return
            case "scroll": case "resize": return this.hide()
        }
    }
    receiveMessage({ name, data }) {
        if (name === "listing") { this.listing = this.open = data; this.moved = false; return null }
        if (name !== "fill" || !this.document || this.document.nodePrincipal.originNoSuffix !== data.origin) return null
        const all = this.inputs(this.document), e = this.field?.isConnected && this.kind(this.field) ? this.field : all.find(x => this.isPassword(x)) ?? all.find(x => this.kind(x) === "login"); if (!e) return null
        const p = this.parts(e), set = (x, v) => { this.filling = true; try { x.setUserInput(v) } finally { this.filling = false } }; this.open = this.listing = false
        if (data.fresh) { p.fresh.forEach(x => set(x, data.fresh)); return { user: p.user?.value.trim() || this.name } }
        if (data.unasked) { if (!this.untouched(e)) return {}; for (const x of [p.user, ...p.pass]) if (x) this.offered.add(x) } // typed while the answer was on its way
        if (p.user && data.user) set(p.user, data.user); const pass = p.pass.find(x => !p.fresh.includes(x)) ?? p.pass[0]; if (pass) set(pass, data.password)
        return { half: !pass || attribute(pass, "aria-hidden") === "true" } // the page asks for the password later
    }
}
