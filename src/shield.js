// Runs in every page before its own scripts, in a world the page can't see. Hides what the filters name.
(({ css, procedural, secret, ask }) => {
    const sheet = new CSSStyleSheet()
    const hide = list => { for (const s of list) try { sheet.insertRule(s + " { display: none !important }", sheet.cssRules.length) } catch {} }
    const wear = () => { if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet] }
    self.shieldHide = hide      // the browser calls it with its answer
    hide(css)
    wear()

    const test = (rule, text) => {
        const m = /^\/(.+)\/([a-z]*)$/s.exec(rule)
        return m ? new RegExp(m[1], m[2]).test(text) : text.includes(rule)
    }
    const look = (pseudo, e, rule) => {
        const at = rule.indexOf(":"), value = getComputedStyle(e, pseudo)[rule.slice(0, at).trim()], want = rule.slice(at + 1).trim()
        return value !== undefined && (want[0] === "/" ? test(want, value) : value === want)
    }
    const steps = {
        "css-selector": (e, s) => {
            if (e === document) return [...document.querySelectorAll(s)]
            const by = s.trimStart()[0]
            if (by === "+" || by === "~") return e.parentElement ? [...e.parentElement.querySelectorAll(`:scope > :nth-child(${[...e.parentElement.children].indexOf(e) + 1})${s}`)] : []
            return by === ">" || s !== s.trimStart() ? [...e.querySelectorAll(":scope" + s)] : e.matches(s) ? [e] : []
        },
        "has-text": (e, s) => test(s, e.textContent) ? [e] : [],
        "matches-path": (e, s) => test(s, location.pathname + location.search) ? [e] : [],
        "matches-css": (e, s) => look(null, e, s) ? [e] : [],
        "matches-css-before": (e, s) => look("::before", e, s) ? [e] : [],
        "matches-css-after": (e, s) => look("::after", e, s) ? [e] : [],
        "matches-attr": (e, s) => {
            const [name, value] = (s.match(/^("[^"]*"|\/.+?\/|[^=]+)(?:=(.*))?$/s) ?? []).slice(1).map(p => p?.replace(/^"(.*)"$/s, "$1"))
            const fits = (rule, text) => /^\/.+\/[a-z]*$/s.test(rule) ? test(rule, text) : rule === text
            return name && [...e.attributes].some(a => fits(name, a.name) && (value === undefined || fits(value, a.value))) ? [e] : []
        },
        "min-text-length": (e, s) => e.textContent.length >= +s ? [e] : [],
        "upward": (e, s) => {
            if (!/^\d+$/.test(s)) e = e.parentElement?.closest(s)
            else for (let n = +s; n && e; n--) e = e.parentElement
            return e ? [e] : []
        },
        "xpath": (e, s) => { const all = document.evaluate(s, e, null, 7, null); return Array.from({ length: all.snapshotLength }, (_, i) => all.snapshotItem(i)) }
    }
    const act = (e, action) => {
        if (!action) e.style?.setProperty("display", "none", "important")
        else if (action.type === "remove") e.remove()
        else if (action.type === "remove-attr") e.removeAttribute(action.arg)
        else if (action.type === "remove-class") e.classList.remove(action.arg)
        else if (action.type === "style") for (const part of action.arg.split(";")) {
            const at = part.indexOf(":"), value = part.slice(at + 1)
            if (at > 0) e.style.setProperty(part.slice(0, at).trim(), value.replace("!important", "").trim(), "important")
        }
    }
    const judge = () => {
        for (const { selector, action } of procedural) try {
            let found = [document]
            for (const { type, arg } of selector) { found = found.flatMap(e => steps[type](e, arg)); if (!found.length) break }
            for (const e of new Set(found)) if (e !== document) act(e, action)
        } catch {}
    }

    // general rules are thousands, so only those are fetched whose class or id is really here
    const seen = new Set()
    let fresh = [], waiting = 0, everything = true
    const collect = e => {
        for (const name of [e.id && "#" + e.id, ...Array.from(e.classList ?? [], c => "." + c)])
            if (name && !seen.has(name)) { seen.add(name); fresh.push(name) }
    }
    const work = () => {
        waiting = 0
        if (ask && everything) { everything = false; document.querySelectorAll("[id], [class]").forEach(collect) }
        wear()
        if (fresh.length) console.debug(secret + "hide" + JSON.stringify(fresh.splice(0)))
        if (procedural.length) judge()
    }
    if (!ask && !procedural.length) return
    new MutationObserver(list => {
        if (ask && !everything) for (const m of list) {
            if (m.type === "attributes") collect(m.target)
            else for (const e of m.addedNodes) if (e.nodeType === 1) { collect(e); e.querySelectorAll("[id], [class]").forEach(collect) }
        }
        if (!waiting && (fresh.length || everything || procedural.length)) waiting = setTimeout(work, document.readyState === "complete" ? 300 : 60)
    }).observe(document, { childList: true, subtree: true, attributes: ask, attributeFilter: ask ? ["id", "class"] : undefined })
})(DATA)
