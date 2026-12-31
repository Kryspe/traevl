// Goes through what Dashlane and uBlock use of the browser and posts what it saw. The test compares it with real Firefox.
const out = { events: [] }, wait = ms => new Promise(r => setTimeout(r, ms)), ev = (...x) => out.events.push(x.join(" ")), path = u => { try { return new URL(u).pathname } catch { return u } }
let popup; const said = []
browser.runtime.onMessage.addListener((m, s) => { if (m.popup) { popup = m; return } said.push(m); if (m.hello) return Promise.resolve({ frameId: s.frameId, tab: s.tab?.id > 0, url: path(s.tab?.url), index: s.tab?.index }) })
browser.tabs.onCreated.addListener(t => ev("created", t.active)); browser.tabs.onRemoved.addListener((id, i) => ev("removed", i.isWindowClosing)); browser.tabs.onActivated.addListener(i => ev("activated", i.previousTabId > 0)); browser.tabs.onHighlighted.addListener(i => ev("highlighted", i.tabIds.length)); browser.tabs.onMoved.addListener((id, i) => ev("moved", i.fromIndex, i.toIndex))
browser.tabs.onUpdated.addListener((id, c, t) => { for (const k in c) if (["status", "url", "title", "pinned"].includes(k)) ev("updated", k, k === "url" ? path(c.url) : c[k]) })
browser.webNavigation.onCommitted.addListener(d => { if (d.url.includes(".test")) ev("committed", path(d.url), d.frameId === 0, d.tabId > 0) }); browser.webNavigation.onCompleted.addListener(d => { if (d.url.includes(".test")) ev("completed", path(d.url), d.frameId === 0) })
const step = async (name, f) => { try { out[name] = await Promise.race([f(), wait(6000).then(() => "too slow")]) } catch (e) { out[name] = "error: " + e.message } }
;(async () => {
    let first; for (let i = 0; i < 80 && !first; i++) { await wait(150); first = (await browser.tabs.query({ url: "*://news.test/*" })).find(t => t.status === "complete") }
    const base = first.url.replace(/\/[^/]*$/, ""), loaded = async (id, p) => { for (let i = 0; i < 60; i++) { const t = await browser.tabs.get(id); if (t.status === "complete" && path(t.url) === p) return t; await wait(80) } throw Error("not loaded " + p) }
    await wait(700); out.events.length = 0
    let t; await step("create", async () => { t = await browser.tabs.create({ url: base + "/form", active: true }); await loaded(t.id, "/form"); return [t.active, t.pinned, t.incognito, t.index === first.index + 1] })
    await wait(500)
    await step("sendMessage", () => browser.tabs.sendMessage(t.id, { ask: "fill", value: "me@example.org" }, { frameId: 0 }))
    await step("executeScript", () => browser.tabs.executeScript(t.id, { code: "document.querySelector('#u').value" }))
    await step("scripting", async () => (await browser.scripting.executeScript({ target: { tabId: t.id }, func: () => document.title })).map(r => [r.frameId, r.result]))
    await step("insertCSS", async () => { await browser.tabs.insertCSS(t.id, { code: "h1{display:none!important}", cssOrigin: "user" }); return browser.tabs.executeScript(t.id, { code: "getComputedStyle(document.querySelector('h1')).display" }) })
    await step("allFrames", async () => (await browser.tabs.executeScript(t.id, { code: "location.pathname", allFrames: true })).sort())
    await step("getAllFrames", async () => (await browser.webNavigation.getAllFrames({ tabId: t.id })).map(f => [path(f.url), f.parentFrameId]).sort())
    await step("update", async () => { await browser.tabs.update(t.id, { url: base + "/second" }); return path((await loaded(t.id, "/second")).url) })
    await step("goBack", async () => { await browser.tabs.goBack(t.id); return path((await loaded(t.id, "/form")).url) })
    await step("pin", async () => { const a = (await browser.tabs.update(t.id, { pinned: true })); return [a.pinned, a.index] })
    await step("unpin", async () => (await browser.tabs.update(t.id, { pinned: false })).pinned)
    await step("query", async () => [(await browser.tabs.query({ active: true, currentWindow: true })).map(x => path(x.url)), (await browser.tabs.query({ active: true, lastFocusedWindow: true })).length, (await browser.tabs.query({ title: "sign*" })).length])
    await step("badges", async () => { await browser.browserAction.setBadgeText({ text: "7" }); await browser.browserAction.setBadgeText({ text: "3", tabId: t.id }); return [await browser.browserAction.getBadgeText({ tabId: t.id }), await browser.browserAction.getBadgeText({})] })
    await step("badge after a new page", async () => { await browser.tabs.update(t.id, { url: base + "/second" }); await loaded(t.id, "/second"); return browser.browserAction.getBadgeText({ tabId: t.id }) })
    await step("window", async () => { const w = await browser.windows.getCurrent({ populate: true }), a = await browser.windows.getAll(); return [w.type, w.incognito, w.id > 0, w.tabs.length >= 2, a.length] })
    await step("block", async () => { const l = () => ({ cancel: true }); browser.webRequest.onBeforeRequest.addListener(l, { urls: ["*://*.test/no*"] }, ["blocking"]); const r = await browser.tabs.executeScript(t.id, { code: `fetch("/no").then(() => "came through", () => "blocked")` }); browser.webRequest.onBeforeRequest.removeListener(l); return r })
    await step("cookies", async () => { await browser.cookies.set({ url: base + "/", name: "a", value: "b" }); return (await browser.cookies.getAll({ url: base + "/" })).map(c => [c.name, c.value, c.storeId]) })
    await step("storage", async () => { await browser.storage.local.set({ x: { y: [1, 2] } }); return browser.storage.local.get("x") })
    await step("menus", async () => { await browser.contextMenus.removeAll(); return new Promise(r => { browser.contextMenus.create({ id: "m", title: "do", contexts: ["editable", "page"] }, () => r(browser.runtime.lastError?.message ?? "made")) }) })
    await step("commands", async () => (await browser.commands.getAll()).map(c => [c.name, c.shortcut]))
    await step("privacy", async () => (await browser.privacy.services.passwordSavingEnabled.get({})).levelOfControl)
    await step("idle", () => browser.idle.queryState(60))
    await step("options", async () => { await browser.runtime.openOptionsPage(); await wait(900); const o = (await browser.tabs.query({ active: true, currentWindow: true }))[0]; await browser.tabs.remove(o.id); return [path(o.url), o.title] })
    await step("remove", async () => { await browser.tabs.remove(t.id); await wait(300); return browser.tabs.get(t.id).then(() => "still there", () => "gone") })
    out.said = said.filter(m => m.answered).map(m => [m.path, m.answered.frameId === 0, m.answered.tab, m.answered.url]).filter(m => m[0] !== "/").slice(0, 2).sort()
    await wait(300); await fetch(base + "/addon", { method: "POST", body: JSON.stringify(out) })
})()
