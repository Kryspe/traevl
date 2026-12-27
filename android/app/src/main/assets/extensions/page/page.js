// The app asks for the text only when the user asks the AI about the page.
const port = browser.runtime.connectNative("traevl")
port.onMessage.addListener(m => port.postMessage({ id: m.id, text: (document.body?.innerText ?? "").slice(0, 60000) }))
