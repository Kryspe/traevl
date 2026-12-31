// Passwords in the system keyring, the same ones Trævl uses. They travel through pipes only, never in arguments, files or messages of errors.
import { Subprocess } from "resource://gre/modules/Subprocess.sys.mjs"
const NAME = "traevl", lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { ExtensionPreferencesManager: "resource://gre/modules/ExtensionPreferencesManager.sys.mjs" })
/** Runs a program to its end: {ok, out, err}. */
export async function run(program, args, input) {
    const at = program.startsWith("/") ? program : await Subprocess.pathSearch(program), p = await Subprocess.call({ command: at, arguments: args, stderr: "pipe" })
    if (input !== undefined) await p.stdin.write(input); await p.stdin.close()
    const all = async s => { let t = "", x; while ((x = await s.readString())) t += x; return t }, [out, err] = await Promise.all([all(p.stdout), all(p.stderr)]); return { ok: (await p.wait()).exitCode === 0, out, err }
}
let line = Promise.resolve()
/** One after another. A question to unlock the keyring that nobody answers would hold up all others, so it ends after a while. */
const tool = (verb, attributes, input) => { const now = line.then(() => run("timeout", ["90", "secret-tool", ...verb, "--", "application", NAME, ...Object.entries(attributes).flat()], input)).catch(() => ({ ok: false, out: "", err: "" })); line = now; return now }
export const settled = () => line
/** The key of an AI service. An empty one removes it. */
export const key = async service => { const r = await tool(["lookup"], { service }); return r.ok ? r.out.trim() : "" }
export const saveKey = async (service, k) => (await (k ? tool(["store", "--label", `${NAME}: key for ${service}`], { service }, k) : tool(["clear"], { service }))).ok

// --- whose login it is ---
const HERE = /^(localhost|.*\.localhost|127\.0\.0\.1|::1)$/
/** What a page's logins are saved under: its host, on this computer with the port, because every port is another program. `trusted`: nobody on the way can read or change the page. */
export function site(address) {
    try { const u = Services.io.newURI(address), here = HERE.test(u.asciiHost); return /^https?$/.test(u.scheme) && u.asciiHost ? { host: here ? u.asciiHostPort : u.asciiHost.replace(/\.$/, ""), trusted: here || u.schemeIs("https"), origin: u.prePath.replace(/\/\/.*@/, "//") } : null } catch { return null }
}
export const hostOf = text => site(text.includes("://") ? text.trim() : "https://" + text.trim())?.host
const registered = h => { try { return h.includes(":") ? null : Services.eTLD.getBaseDomainFromHost(h) } catch { return null } } // numbers and this computer have none
// domains of one company with the same accounts
const SAME = [["google.com", "youtube.com", "gmail.com"], ["microsoft.com", "microsoftonline.com", "live.com", "office.com", "outlook.com"], ["apple.com", "icloud.com"], ["x.com", "twitter.com"], ["steampowered.com", "steamcommunity.com"], ["discord.com", "discordapp.com"], ["sony.com", "playstation.com"], ["seznam.cz", "szn.cz"]]
export const fits = (login, host) => { if (login.host === host) return true; const a = registered(host), b = registered(login.host); return !!a && !!b && (a === b || SAME.some(g => g.includes(a) && g.includes(b))) }
export const clean = user => [...user.replace(/\p{Cc}/gu, "")].slice(0, 300).join("").trim()
/** Kept under such a name until the user has said what to do with it, so that a password made here can't get lost. */
export const isDraft = user => user.includes("(not saved yet "), bare = user => user.replace(/ ?\(not saved yet \d+\)$/, "")

/** Names only: the tool writes them apart from the passwords. */
export function names(text) {
    const found = []; let host, user
    for (const l of text.split("\n")) { if (l.startsWith("attribute.host = ")) host = l.slice(17); else if (l.startsWith("attribute.user = ")) user = l.slice(17); if (host !== undefined && user !== undefined) { found.push({ host, user }); host = user = undefined } }
    return found.sort((a, b) => a.host < b.host ? -1 : a.host > b.host ? 1 : a.user < b.user ? -1 : 1)
}
export function csv(text) {
    const rows = []; let row = [], cell = "", quoted = false; text = text.replace(/^\ufeff/, "")
    for (let i = 0; i < text.length; i++) {
        const c = text[i]
        if (c === '"' && quoted && text[i + 1] === '"') { cell += '"'; i++ } else if (c === '"' && (quoted || !cell)) quoted = !quoted
        else if (c === "," && !quoted) { row.push(cell); cell = "" } else if (c === "\n" && !quoted) { row.push(cell); rows.push(row); row = []; cell = "" } else if (c !== "\r" || quoted) cell += c
    }
    if (cell || row.length) rows.push([...row, cell]); return rows
}
/** Chrome, Firefox and Dashlane name their columns in the first line. Apps and entries without an address are left out. Null: not such a list. */
export function parseLogins(text) {
    const [first = [], ...rows] = csv(text), at = first.map(n => n.trim().toLowerCase()), url = at.indexOf("url"), pass = at.indexOf("password"), users = ["username", "username2", "username3"].map(n => at.indexOf(n)).filter(i => i >= 0)
    if (url < 0 || pass < 0) return null
    return rows.map(r => ({ host: hostOf(r[url] ?? ""), user: users.map(i => clean(r[i] ?? "")).find(Boolean) ?? "", password: r[pass] ?? "" })).filter(l => l.host && l.password)
}
/** Groups of letters and digits that can't be mistaken for each other, 6 bits each. */
export function strong(longest = 20) {
    const SIGNS = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789+*=@#%?"
    for (;;) {
        const b = Cc["@mozilla.org/security/random-generator;1"].getService(Ci.nsIRandomGenerator).generateRandomBytes(20), t = b.map((x, i) => i === 6 || i === 13 ? "-" : SIGNS[x & 63]), s = [...t].slice(0, Math.max(8, Math.min(20, longest))).join("")
        if (/[a-z]/.test(s) && /[A-Z]/.test(s) && /[0-9]/.test(s)) return s // what most sites insist on
    }
}

const listeners = new Set
export const Vault = {
    state: "", saved: [], // "" not asked yet, "ready" or "missing"
    on(f, window) { listeners.add(f); window?.addEventListener("unload", () => listeners.delete(f), { once: true }) },
    async refresh() { const r = await tool(["search", "--all"], { kind: "login" }); this.state = r.ok ? "ready" : "missing"; this.saved = r.ok ? names(r.err) : []; for (const f of [...listeners]) try { f() } catch (e) { Cu.reportError(e) } },
    load() { return this.loading ??= this.refresh() },
    /** The logins for a host, its own ones first. */
    find(host) { return this.saved.filter(l => fits(l, host)).sort((a, b) => (b.host === host) - (a.host === host)) },
    async get({ host, user }) { const r = await tool(["lookup"], { kind: "login", host, user }); return r.ok ? r.out : "" },
    async store({ host, user }, password) { const r = await tool(["store", "--label", `Trævl: password for ${host}`], { kind: "login", host, user }, password); await this.refresh(); return r.ok },
    async clear({ host, user }) { await tool(["clear"], { kind: "login", host, user }); await this.refresh() },
    /** Does an extension such as Dashlane keep the passwords? Then nothing is offered twice. */
    async elsewhere() { try { await lazy.ExtensionPreferencesManager.ensureSettingsLoaded?.(); return (await lazy.ExtensionPreferencesManager.getSetting("services.passwordSavingEnabled"))?.value === false } catch { return false } },
    /** What to ask about a password that was just used: {host, user, update}, or null when nothing is new. */
    async news(host, user, password) {
        await this.load(); if (this.state !== "ready" || !password) return null
        const same = this.find(host).filter(l => (!user || l.user === user) && !isDraft(l.user)), own = same.filter(l => l.host === host), known = user || own.length === 1 ? own[0] : null
        if (known) return await this.get(known) === password ? null : { host, user: known.user, update: true }
        for (const l of same) if (l.host !== host && await this.get(l) === password) return null // only a login of this very host is changed: mail.example.com and shop.example.com can be two accounts
        return { host, user, update: false }
    },
    /** What is saved here is at least as new as the file. */
    async bring(text) {
        const l = parseLogins(text); if (!l) return null; await this.refresh(); if (this.state !== "ready") return { added: 0, had: 0, failed: l.length }
        const known = new Set(this.saved.map(x => x.host + " " + x.user)), n = { added: 0, had: 0, failed: 0 }
        for (const x of l) { const id = x.host + " " + x.user; if (known.has(id)) n.had++; else if (!n.failed && (await tool(["store", "--label", `Trævl: password for ${x.host}`], { kind: "login", host: x.host, user: x.user }, x.password)).ok) { known.add(id); n.added++ } else n.failed++ }
        await this.refresh(); return n
    },
}
