browser.runtime.onMessage.addListener(m => m.ask === "fill" ? (document.querySelector("#u") && (document.querySelector("#u").value = m.value), Promise.resolve({ from: location.pathname, filled: document.querySelector("#u")?.value })) : undefined)
browser.runtime.sendMessage({ hello: location.pathname }).then(r => browser.runtime.sendMessage({ answered: r, path: location.pathname }))
