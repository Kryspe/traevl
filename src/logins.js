// Finds sign-in forms. It runs in a world of its own on the page itself, never in frames, where the page can't see or change it.
// It tells the browser that something happened, but not what was typed: the browser comes for that.
if (window === top) {   // Ctrl and the mouse wheel, unless the page uses them itself as maps do. shortcut: not above a frame
    let turned = 0, last = 0
    addEventListener("wheel", event => event.ctrlKey && event.isTrusted && setTimeout(() => {   // later, because the page's own listeners come after this one
        if (event.defaultPrevented) return
        turned = turned * event.deltaY > 0 ? turned + event.deltaY : event.deltaY
        if (Math.abs(turned) < 50 || event.timeStamp - last < 60) return    // one notch can come in two parts
        last = event.timeStamp
        console.debug("NONCE " + JSON.stringify({ what: "zoom", by: turned < 0 ? 1 : -1 }))
        turned = 0
    }), { passive: true })
}
if (window === top && (location.protocol === "https:" || /(^|\.)localhost$|^127\.0\.0\.1$|^\[::1\]$/.test(location.hostname))) {
    let field = null, open = false, listing = false, moved = false, tabbed = -1e9, grabbed = -1e9, typed = null, name = ""
    // kept from the start: the part for AI agents later makes passwords look empty in this world
    const own = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value"), read = el => el ? own.get.call(el) : ""
    const passwords = new WeakSet     // they stay passwords while the page shows them as text
    const attribute = (el, key) => Element.prototype.getAttribute.call(el, key) ?? ""   // a form can hold a field called getAttribute
    const uses = (el, what) => attribute(el, "autocomplete").toLowerCase().split(/\s+/).includes(what)
    const shown = el => !el.disabled && !el.readOnly && el.getClientRects().length > 0 && el.checkVisibility({ visibilityProperty: true })
    const isPassword = el => (el.type === "password" || passwords.has(el)) && !uses(el, "one-time-code") && !/\bcc-/.test(attribute(el, "autocomplete"))
    const isText = el => /^(text|email|tel)$/.test(el.type) && !passwords.has(el) && !uses(el, "one-time-code")
    // some pages build every field as a part of its own (open shadow roots), so there the whole page is searched
    const deep = root => [...root.querySelectorAll("*")].flatMap(e => e instanceof HTMLInputElement ? [e] : e.shadowRoot ? deep(e.shadowRoot) : [])
    const inputs = root => (root === document && root.querySelector("input") ? [...root.querySelectorAll("input")] : deep(document)).filter(shown)

    function isName(el) {   // for forms that ask for the password later
        if (!isText(el)) return false
        const own = attribute(el, "name") + " " + el.id, form = el.form ? ["id", "class", "action", "name"].map(key => attribute(el.form, key)).join(" ") : ""
        return uses(el, "username") || /user.?(name|id)|login|identifi|uzivatel/i.test(own)
            || (el.type === "email" || uses(el, "email") || /e.?mail|jmeno/i.test(own)) && /log.?in|sign.?in|auth|account|session|prihl/i.test(location.host + location.pathname + " " + form)
    }
    function parts(el) {
        const all = inputs(el.getRootNode()).filter(e => e.form === el.form), pass = all.filter(isPassword), at = all.indexOf(pass[0])
        const user = all.find(e => isText(e) && uses(e, "username")) ?? (at > 0 ? all.slice(0, at).findLast(isText) : undefined) ?? (isName(el) ? el : undefined)
        const joining = /sign.?up|regist|join|create/i.test(location.pathname)
        // two passwords: a new one and again. Three: the old one first.
        // Only a form for signing in can take a passkey, whatever it calls its password (TikTok says a new one).
        const fresh = all.some(e => uses(e, "webauthn")) ? [] : pass.filter((e, i) => uses(e, "new-password") || !uses(e, "current-password") && (joining || pass.length === 2 || pass.length > 2 && i > 0))
        return { user, pass, fresh }
    }
    function kind(el) {
        if (!(el instanceof HTMLInputElement) || !shown(el)) return ""
        if (uses(el, "one-time-code")) return "code"
        const p = parts(el)
        if (p.fresh.includes(el)) return "new"
        return p.pass.includes(el) || p.user === el && (!p.pass.length || p.fresh.length < p.pass.length) ? "login" : ""
    }

    const offered = new WeakSet      // fields that one click has filled in: the next one shows the list
    const untouched = el => { const p = parts(el); return ![el, p.user, ...p.pass].some(e => read(e) || offered.has(e)) }
    function tell(what, el = field) {
        const box = el?.isConnected ? el.getBoundingClientRect() : { x: 0, y: 0, width: 0, height: 0 }
        // `asks`: for a password, and nothing is typed yet
        console.debug("NONCE " + JSON.stringify({ what, kind: el ? kind(el) : "", asks: !!el && isPassword(el) && !read(el), empty: !!el && untouched(el), x: box.x, y: box.y, width: box.width, height: box.height, longest: el?.maxLength ?? -1 }))
    }
    function show(el) { field = el; open = true; tell("open") }
    function hide() { if (open) { open = listing = false; tell("away") } }

    /// Keeps what is being sent until the browser takes it.
    function grab(el) {
        // only after a click or a key, so that a page can't ask to save things by itself
        if (!KEEP || !el || !navigator.userActivation.isActive || performance.now() - grabbed < 1000) return
        const p = parts(el), full = p.pass.filter(read)
        if (!full.length) return
        const password = read(full.find(e => p.fresh.includes(e)) ?? full[0])
        const hidden = [...document.querySelectorAll("input")].find(e => uses(e, "username") && read(e))
        typed = { user: read(p.user).trim() || read(hidden).trim() || name, password }
        grabbed = performance.now()
        tell("login")
    }

    // composedPath sees into the parts that pages are built from
    const target = event => event.composedPath()[0]
    addEventListener("focusin", event => {
        const el = target(event)
        if (el.type === "password") passwords.add(el)
        if (!kind(el)) return
        field = el
        // moving here with Tab opens the list, but a page moving the focus by itself doesn't
        performance.now() - tabbed < 300 ? show(el) : tell("near")
    }, true)
    // the browser gets the logins ready while people are still looking for the field
    addEventListener("load", () => { const el = inputs(document).filter(e => isPassword(e) || isName(e) || uses(e, "one-time-code")).slice(0, 8).find(e => /login|code/.test(kind(e))); if (el) tell("near", el) })
    addEventListener("focusout", event => { const el = target(event); if (el instanceof HTMLInputElement && isText(el) && kind(el)) name = read(el).trim(); hide() }, true)
    addEventListener("click", event => {
        if (!event.isTrusted) return
        const el = target(event)
        if (kind(el)) { show(el); return }
        // The words in an empty field can be a part of their own that lies over it. The page moves the focus on once it has seen the click.
        const { clientX: x, clientY: y } = event
        setTimeout(() => {
            if (open || !field?.isConnected || field.getRootNode().activeElement !== field || !kind(field)) return
            const box = field.getBoundingClientRect()
            if (x >= box.left && x <= box.right && y >= box.top && y <= box.bottom) show(field)
        }, 50)
        // forms without a real "submit" button
        const button = event.composedPath().find(e => e instanceof Element && e.matches("button, [role=button], input[type=button]"))
        const says = (button?.innerText || button?.value || (button && attribute(button, "aria-label")) || "").trim()
        if (says.length < 3 || /show|hide|forgot|reset|cancel|zobraz|skr[yý]|zapomen|zru[sš]/i.test(says)) return
        grab(inputs(button.getRootNode()).findLast(e => isPassword(e) && read(e) && e.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING))
    }, true)
    addEventListener("keydown", event => {
        if (!event.isTrusted) return
        const el = target(event)
        // the engine keeps these keys to itself, so the list gets them from here. Enter still sends the form until something is picked.
        if (listing && (/^(ArrowDown|ArrowUp|Escape)$/.test(event.key) || event.key === "Enter" && moved)) {
            event.preventDefault()
            event.stopImmediatePropagation()
            if (event.key.startsWith("Arrow")) moved = true
            tell(event.key)
        } else if (event.key === "Tab") tabbed = performance.now()
        else if (event.key === "ArrowDown" && !open && kind(el)) show(el)
        else if (event.key === "Enter" && el instanceof HTMLInputElement && isPassword(el)) grab(el)
    }, true)
    addEventListener("submit", event => { const form = target(event); grab([...form.getRootNode().querySelectorAll("input")].find(e => e.form === form && isPassword(e) && shown(e) && read(e))) }, true)
    addEventListener("input", event => { if (event.isTrusted) hide() }, true)
    addEventListener("scroll", hide, true)
    addEventListener("resize", hide)

    function set(el, value) {
        // the plain setter: frameworks put their own on the element, and must notice a change
        own.set.call(el, value)
        for (const type of ["input", "change"]) el.dispatchEvent(new Event(type, { bubbles: true, composed: type === "input" }))
    }
    globalThis.logins = {
        isPassword,
        list(on) { listing = open = on; moved = false },
        take() { const t = typed; typed = null; return t },
        /// Fills in {origin, user, password}, {origin, fresh} or {origin, code}. Says what it filled in.
        fill(given) {
            if (location.origin !== given.origin) return null
            const all = inputs(document)
            const el = field?.isConnected && kind(field) && (kind(field) === "code") === !!given.code ? field : given.code ? all.find(e => uses(e, "one-time-code")) : all.find(isPassword) ?? all.find(e => kind(e) === "login")
            if (!el) return null
            open = listing = false
            if (given.code) { set(el, given.code); return {} }
            const p = parts(el)
            if (given.fresh) { for (const e of p.fresh) set(e, given.fresh); return { user: read(p.user).trim() || name } }
            if (given.unasked && !untouched(el)) return {}      // typed while the answer was on its way
            if (given.unasked) for (const e of [p.user, ...p.pass]) if (e) offered.add(e)
            if (p.user && given.user) set(p.user, given.user)
            const pass = p.pass.find(e => !p.fresh.includes(e)) ?? p.pass[0]
            if (pass) set(pass, given.password)
            return { half: !pass || attribute(pass, "aria-hidden") === "true" }     // the page asks for the password later
        }
    }
}
