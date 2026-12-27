// Shows the article of a page and nothing else. Runs in a world of its own, after Mozilla's Readability.
// The page stays as it is, only hidden, so closing the reader brings back exactly what was there.
look => {
    const root = document.documentElement, body = document.body
    if (globalThis.reader) { globalThis.reader.close(); return "closed" }
    // as nodes, not as text: text would be parsed once more and could turn into something else
    const found = new Readability(document.cloneNode(true), { serializer: el => el }).parse()
    if (!found?.content || !found.textContent.trim()) return ""
    const make = (tag, text, name) => { const el = document.createElement(tag); if (text) el.textContent = text; if (name) el.className = name; return el }
    const host = make("div"), inside = host.attachShadow({ mode: "closed" }), sheet = new CSSStyleSheet()
    host.style.cssText = `all: initial; display: block; min-height: 100vh; background: ${look.back}`
    sheet.replaceSync(`
        main { max-width: 42rem; margin: 0 auto; padding: 3.5rem 1.5rem 6rem; font: 1.2rem/1.65 ${look.font}; color: ${look.text}; overflow-wrap: break-word; }
        h1 { font-size: 2.1rem; line-height: 1.2; margin: 0 0 .6rem; } h2, h3, h4 { line-height: 1.3; margin: 2rem 0 .6rem; }
        .by { color: ${look.soft}; font-size: 1rem; margin: 0 0 2rem; } a { color: ${look.accent}; }
        img, video, svg, iframe { max-width: 100%; height: auto; border-radius: 6px; } figure { margin: 1.5rem 0; } figcaption { color: ${look.soft}; font-size: .95rem; }
        blockquote { margin: 1.5rem 0; padding-left: 1rem; border-left: 3px solid ${look.accent}; } hr { border: 0; border-top: 1px solid ${look.line}; }
        pre { overflow: auto; padding: .8rem; background: ${look.box}; border-radius: 6px; } code, pre { font-size: .95rem; }
        table { display: block; overflow: auto; border-collapse: collapse; } td, th { border: 1px solid ${look.line}; padding: .3rem .6rem; }`)
    inside.adoptedStyleSheets = [sheet]
    const main = make("main"), minutes = Math.max(1, Math.round(found.textContent.trim().split(/\s+/).length / 220))
    main.lang = found.lang || root.lang
    main.append(make("h1", found.title), make("p", [found.byline, found.siteName, minutes + " min"].filter(Boolean).join(" · "), "by"), found.content)
    inside.append(main)

    const before = { root: root.getAttribute("style"), body: body.getAttribute("style"), y: scrollY }
    const back = (el, style) => style === null ? el.removeAttribute("style") : el.setAttribute("style", style)
    root.style.setProperty("background", look.back, "important")
    root.style.setProperty("color-scheme", look.scheme, "important")   // the scroll bar too
    root.style.setProperty("overflow", "auto", "important")
    body.style.setProperty("display", "none", "important")
    root.append(host)
    scrollTo({ top: 0, behavior: "instant" })
    globalThis.reader = {
        text: found.title + "\n\n" + found.textContent,
        /// `other`: the site has put another article in its place, so where this one was read to means nothing
        close(other) { host.remove(); back(root, before.root); back(body, before.body); scrollTo({ top: other ? 0 : before.y, behavior: "instant" }); delete globalThis.reader }
    }
    return "open"
}
