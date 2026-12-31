browser.tabs.query({ active: true, currentWindow: true }).then(t => browser.runtime.sendMessage({ popup: t.map(x => x.url), win: t[0]?.windowId }))
