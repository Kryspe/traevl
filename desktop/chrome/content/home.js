"use strict"
// The start page.
const tile = p => { const b = make("button", { className: "tile", type: "button", title: p.url }, make("img", { alt: "", src: "page-icon:" + p.url }), make("span", {}, p.title)); b.onclick = b.onauxclick = e => { if (e.button < 2) go(p.url, e) }; return b }
async function draw() {
    const v = Cfg.v, list = v.homeBookmarks ? (await marks()).slice(0, 15) : [], box = make("input", { type: "search", ariaLabel: "Search", placeholder: `Search with ${Cfg.searchName} or type an address`, spellcheck: false })
    const recent = v.homeRecent && !PRIVATE ? (await (await PlacesUtils.promiseDBConnection()).execute("SELECT url, title FROM moz_places WHERE hidden = 0 AND last_visit_date > 0 AND substr(url, 1, 4) = 'http' ORDER BY last_visit_date DESC LIMIT 6")).map(r => ({ url: r.getResultByName("url"), title: r.getResultByName("title") })) : []
    box.oninput = () => { const t = box.value; box.value = ""; win.typeAddress(t) } // there it is completed
    document.body.className = "home"
    document.body.replaceChildren(...[v.homeSearch && make("label", { className: "search" }, icon("search"), box), make("div", { className: "flow" }, !v.welcomed && btn("player-play", "", () => win.openPage("welcome"), { text: "Set up Trævl", cls: "main" }), win.Ask && btn("sparkles", "", () => win.Ask.toggle("ask"), { text: win.Ask.now ? "Ask AI" : "Connect an AI" })),
        list.length > 0 && make("h2", {}, "Bookmarks"), v.homeBookmarks && (list.length ? make("div", { className: "tiles" }, list.map(tile)) : make("p", { className: "dim" }, "Your bookmarks will be here.")), recent.length > 0 && make("h2", {}, "Recently visited"), recent.map(p => pageLine(p)),
        PRIVATE && make("p", { className: "dim" }, "Private window: history, cookies and site data are forgotten when you close it. Your school, employer or internet provider can still see which sites you visit.")].flat().filter(Boolean))
}
draw(); Cfg.on(draw, window)
