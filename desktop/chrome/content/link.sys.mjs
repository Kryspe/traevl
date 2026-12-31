// The connection to browser-mcp, made by the browser itself: an agent's MCP server listens on this computer, we connect to it and answer what it asks.
// Address, token and page scripts come from the folder that browser-mcp prepares for its extension, so they always fit the installed server.
// The token stays in this file: it is never sent, shown or logged.
Cu.importGlobalProperties(["crypto"])
const lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { setTimeout: "resource://gre/modules/Timer.sys.mjs", clearTimeout: "resource://gre/modules/Timer.sys.mjs" })
const ORIGIN = "builtin-agent://browser" // says honestly what connects
const FOLDER = PathUtils.join(Services.env.get("XDG_DATA_HOME") || PathUtils.join(Services.dirsvc.get("Home", Ci.nsIFile).path, ".local", "share"), "browser-mcp", "extension")
const random = () => btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(16)))), bytes = t => new TextEncoder().encode(t)
const hex = b => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, "0")).join(""), unhex = t => new Uint8Array((String(t).match(/../g) ?? []).map(x => parseInt(x, 16)))

/** A page script of browser-mcp. */
export const source = name => IOUtils.readUTF8(PathUtils.join(FOLDER, name)).catch(() => "")
/** {endpoint, token, blocked, server}, or nothing where browser-mcp isn't installed. */
async function config() { try { return JSON.parse((await IOUtils.readUTF8(PathUtils.join(FOLDER, "config.js"))).trim().replace(/^const CONFIG =/, "").replace(/;$/, "")) } catch { return null } }
export const blocked = async () => { const b = (await config())?.blocked; return Array.isArray(b) ? b.filter(x => typeof x === "string") : [] }
/** Where the installed browser-mcp is, or "". */
export const server = async () => { const s = (await config())?.server; return typeof s === "string" && await IOUtils.exists(s).catch(() => false) ? s : "" }
export const freePort = () => { const s = Cc["@mozilla.org/network/server-socket;1"].createInstance(Ci.nsIServerSocket); s.init(-1, true, -1); const { port } = s; s.close(); return port }
/** Only a server on this computer is ever contacted: {host, port}. */
export function local(endpoint) { try { const u = new URL(endpoint); if (u.protocol !== "ws:" || !/^(localhost|127(\.\d{1,3}){3}|\[::1\])$/.test(u.hostname)) return null; return { host: u.hostname === "localhost" ? "127.0.0.1" : u.hostname, port: +u.port || 80 } } catch { return null } }

/** Does anybody listen there? Asked first, because the engine makes a socket that failed wait longer every time. */
const listens = ({ host, port }) => new Promise(done => {
    const t = Cc["@mozilla.org/network/socket-transport-service;1"].getService(Ci.nsISocketTransportService).createTransport([], host.replace(/[[\]]/g, ""), port, null, null), out = t.openOutputStream(Ci.nsITransport.OPEN_UNBUFFERED, 0, 0).QueryInterface(Ci.nsIAsyncOutputStream)
    const end = yes => { try { t.close(Cr.NS_OK) } catch {} done(yes) }
    t.setTimeout(Ci.nsISocketTransport.TIMEOUT_CONNECT, 2); out.asyncWait({ onOutputStreamReady() { try { out.write("", 0); end(t.isAlive()) } catch { end(false) } } }, 0, 0, Services.tm.currentThread)
})

/** One browser-mcp server. `changed` hears missing, waiting, connected, refused or stranger. Port 0 is the one browser-mcp was set up with, another one belongs to a job of ours. */
export class Link {
    constructor({ port = 0, name, changed, heard }) { Object.assign(this, { port, name, changed, heard, id: random(), over: false }); this.run() }
    async run() {
        for (let pause = 300; !this.over;) {
            const end = await this.talk().catch(e => { Cu.reportError(e); return "waiting" }); this.socket = null; if (this.over) return; this.changed(end); if (end === "missing") return // people without browser-mcp pay nothing for it
            await new Promise(r => { this.wake = r; this.time = lazy.setTimeout(r, pause) }); pause = this.port ? 300 : this.met ? 300 : Math.min(pause * 2, 10000); this.met = false // as patient as the extension: later every 10 s
        }
    }
    async talk() {
        const c = await config(), to = this.port ? { host: "127.0.0.1", port: this.port } : local(c?.endpoint); if (!to || typeof c.token !== "string" || !c.token) return "missing"
        if (!await listens(to) || this.over) return "waiting"
        // with both ends of the connection in the proof: a program that got in between has another one, so it can't pass the proof on
        const key = await crypto.subtle.importKey("raw", bytes(c.token), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]), ours = random(); let from = 0, trusted = false
        const says = (side, theirs) => bytes(`${side}:${to.host}:${from}:${to.port}|${ours}|${theirs}`)
        const ch = this.socket = Cc["@mozilla.org/network/protocol;1?name=ws"].getService(Ci.nsIWebSocketProtocolHandler).newWebSocketChannel(), send = m => ch.sendMsg(JSON.stringify(m))
        const seen = { observe(r) { try { if (r.QueryInterface(Ci.nsIChannel).notificationCallbacks?.QueryInterface(Ci.nsIWebSocketChannel) === ch) from = r.QueryInterface(Ci.nsIHttpChannelInternal).localPort } catch {} } } // another request
        ch.initLoadInfo(null, Services.scriptSecurityManager.getSystemPrincipal(), null, Ci.nsILoadInfo.SEC_ALLOW_CROSS_ORIGIN_SEC_CONTEXT_IS_NULL, Ci.nsIContentPolicy.TYPE_WEBSOCKET); ch.loadInfo.allowDeprecatedSystemRequests = true // it stays on this computer
        return new Promise(done => {
            const late = lazy.setTimeout(() => end(from ? "stranger" : "waiting"), 6000), end = how => { if (end.done) return; end.done = true; lazy.clearTimeout(late); Services.obs.removeObserver(seen, "http-on-examine-response"); try { ch.close(1000, "") } catch {} this.met = trusted; done(how) }
            const hear = async m => {
                if (m.t === "auth" && !trusted) {
                    if (!await crypto.subtle.verify("HMAC", key, unhex(m.proof), says("server", m.sn))) return end("stranger")
                    send({ t: "auth", proof: hex(await crypto.subtle.sign("HMAC", key, says("client", m.sn))) }); lazy.clearTimeout(late); trusted = true; this.changed("connected")
                } else if (trusted) this.heard(m)
            }
            Services.obs.addObserver(seen, "http-on-examine-response"); let turn = Promise.resolve()
            ch.asyncOpen(Services.io.newURI(`ws://${to.host}:${to.port}`), ORIGIN, {}, 0, {
                QueryInterface: ChromeUtils.generateQI(["nsIWebSocketListener"]),
                onStart: () => send({ t: "hello", cn: ours, id: this.id, name: this.name, family: "chromium", version: "1", bound: true, can: ["jobs", "changes"] }), // the family without real keys: those are the user's
                onMessageAvailable: (x, text) => { let m; try { m = JSON.parse(text) } catch { return } turn = turn.then(() => hear(m)).catch(e => Cu.reportError(e)) },
                onBinaryMessageAvailable() {}, onAcknowledge() {}, onServerClose() { end("waiting") }, onStop: () => end("waiting"),
            }, null)
        })
    }
    answer(m) { try { this.socket?.sendMsg(JSON.stringify(m)) } catch {} } // it is gone, and with it whoever asked
    stop() { this.over = true; lazy.clearTimeout(this.time); this.wake?.(); try { this.socket?.close(1000, "") } catch {} }
}
