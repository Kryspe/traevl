// For the tests in test/ only: installs extensions named in TRAEVL_XPI, then runs TRAEVL_PROBE and sends its answer to TRAEVL_REPORT.
if (Services.env.get("TRAEVL_REPORT") && !window.arguments?.[0]?.wrappedJSObject) addEventListener("load", async () => {
    const say = (...x) => dump("PROBE " + x.join(" ") + "\n"), { AddonManager } = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs")
    try {
        while (!window.Tabs?.active) await new Promise(r => setTimeout(r, 50))
        for (const p of Services.env.get("TRAEVL_XPI").split(":").filter(Boolean)) {
            const f = Cc["@mozilla.org/file/local;1"].createInstance(Ci.nsIFile); f.initWithPath(p)
            const a = await AddonManager.installTemporaryAddon(f); say("installed", a.id, a.version, "active", a.isActive)
        }
        const code = Services.env.get("TRAEVL_PROBE")
        if (!code) return setTimeout(() => { for (const p of Cu.getGlobalForObject(Services).WebExtensionPolicy.getActiveExtensions()) say("running", p.id, "background", p.extension?.backgroundState) }, 6000)
        let answer
        try { const box = Cu.Sandbox(Services.scriptSecurityManager.getSystemPrincipal(), { wantGlobalProperties: ["ChromeUtils", "fetch"], sandboxPrototype: window }); answer = await Cu.evalInSandbox(`(async () => {${code}})()`, box) } catch (e) { answer = { error: String(e), stack: e.stack } }
        await fetch(Services.env.get("TRAEVL_REPORT"), { method: "POST", body: JSON.stringify(answer) })
    } catch (e) { say("error", e, e.stack) }
}, { once: true })
