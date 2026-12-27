// Runs among the page's own scripts. The engine can only refuse a request, so a refused script that has a harmless
// stand-in is replaced here: the stand-in runs when the script would have failed, and the page is told that it loaded.
const ready = new Map(), held = new Map()
const replace = (element, run) => { try { run() } catch {} element.dispatchEvent(new Event("load")) }
document.addEventListener(NAME, e => {
    e.stopImmediatePropagation()
    const { url, run } = e.detail
    ready.set(url, run)
    for (const element of held.get(url) ?? []) replace(element, run)
    held.delete(url)
}, true)
addEventListener("error", e => {
    const script = e.target
    if (!e.isTrusted || !(script instanceof HTMLScriptElement) || !script.src) return
    e.stopImmediatePropagation()
    if (ready.has(script.src)) return replace(script, ready.get(script.src))
    held.set(script.src, [...held.get(script.src) ?? [], script])
    setTimeout(() => { if (held.delete(script.src)) script.dispatchEvent(new Event("error")) }, 100)
}, true)
