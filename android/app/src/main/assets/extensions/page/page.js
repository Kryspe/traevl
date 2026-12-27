// The app asks for the text only when the user asks the AI about the page.
let port
function connect() {
  const p = port = browser.runtime.connectNative("traevl")
  p.onMessage.addListener(m => p.postMessage({ id: m.id, text: (document.body?.innerText ?? "").slice(0, 60000) }))
}
connect()
// a page that the user goes back to is still there and isn't loaded again
addEventListener("pagehide", () => port.disconnect())
addEventListener("pageshow", e => { if (e.persisted) connect() })
