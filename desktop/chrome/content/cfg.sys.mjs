// Every setting, what it is unless the user changes it, and what follows from it for the engine and the look.
const PREF = "traevl.settings", P = Services.prefs, D = P.getDefaultBranch("")
export const SEARCHES = [["duckduckgo", "DuckDuckGo", "https://duckduckgo.com/?q=%s"], ["brave", "Brave Search", "https://search.brave.com/search?q=%s"], ["startpage", "Startpage", "https://www.startpage.com/sp/search?query=%s"], ["ecosia", "Ecosia", "https://www.ecosia.org/search?q=%s"],
    ["google", "Google", "https://www.google.com/search?q=%s"], ["bing", "Bing", "https://www.bing.com/search?q=%s"], ["seznam", "Seznam", "https://search.seznam.cz/?q=%s"], ["wikipedia", "Wikipedia", "https://en.wikipedia.org/w/index.php?search=%s"], ["custom", "My own…", ""]]
export const DEFAULTS = {
    welcomed: false, startWith: "tabs", homeUrl: "", search: "duckduckgo", searchUrl: "",
    shortcuts: "yt https://www.youtube.com/results?search_query=%s\ngh https://github.com/search?q=%s\nw https://en.wikipedia.org/w/index.php?search=%s",
    spaces: [], confirmClose: false, homeSearch: true, homeBookmarks: true, homeRecent: true,
    theme: "dark", accent: "", corners: "soft", density: "normal", font: "Source Sans 3", fontSize: 100, motion: true, titleBar: false,
    tabs: "left", sidebar: true, sidebarTop: false, sidebarWidth: 240, toolbarLabels: false, showNav: true, bookmarksBar: false,
    btnHome: true, btnBookmark: true, btnDownloads: true, btnAi: true, btnZoom: true, closeButtons: "all", newTabNext: false,
    zoom: 100, zooms: {}, forceDark: false, images: true, javascript: true, autoplay: false, smoothScroll: true, swipe: "on", pdf: true, popups: false, protectedVideo: true, language: "", spell: true, awake: "",
    remember: true, history: true, blockCookies: true, gpc: true, shield: true, disguise: true, secureDns: true, https: true, hideIp: true, dnsPrefetch: false, strict: true, blocker: "full",
    askNotifications: true, askCamera: true, askLocation: true, askScreen: true, plainRed: true, savePasswords: true, neverSave: "",
    downloadFolder: "", askWhere: false,
    aiService: "", services: {}, aiPage: true, aiExtra: "", aiPrompts: "Summarise this page\nWhat are the key points?\nExplain this simply", aiEnter: true, aiWidth: 380, aiFont: 100, aiChars: 0, aiIgpu: false,
    agent: true, agentPaused: false, agentEval: true, agentBlocked: "", agentAsk: "risky", agentModel: "claude-sonnet-5-6", agentEffort: "medium",
    keepTabs: 10, sleep: 120, freeze: true, freezeAfter: 15, pace: "auto", batteryPace: "60", cacheMb: 200, userAgent: "", scripts: true, keys: {},
}
const listeners = new Set()
/** Only what we know, and only of the right kind: another one would break the window. */
export const fitting = saved => Object.fromEntries(Object.entries(saved ?? {}).filter(([k, x]) => k in DEFAULTS && x !== null && typeof x === typeof DEFAULTS[k] && Array.isArray(x) === Array.isArray(DEFAULTS[k])))
const load = () => {
    let saved = {}; try { saved = JSON.parse(P.getStringPref(PREF, "{}")) } catch {}
    return { ...DEFAULTS, ...fitting(saved) }
}
export const Cfg = {
    v: load(), DEFAULTS, SEARCHES,
    set(key, value) { this.replace({ ...this.v, [key]: value }) },
    replace(all) {
        const before = this.v, same = (a, b) => JSON.stringify(a) === JSON.stringify(b), changed = Object.keys(DEFAULTS).filter(k => !same(before[k], all[k])); if (!changed.length) return
        this.v = all; P.setStringPref(PREF, JSON.stringify(Object.fromEntries(Object.keys(DEFAULTS).filter(k => !same(all[k], DEFAULTS[k])).map(k => [k, all[k]]))))
        engine(all); for (const l of [...listeners]) try { l(changed, before) } catch (e) { Cu.reportError(e) }
    },
    on(f, window) { listeners.add(f); window?.addEventListener("unload", () => listeners.delete(f), { once: true }) },
    get searchUrl() { return SEARCHES.find(s => s[0] === this.v.search)?.[2] || this.v.searchUrl || SEARCHES[0][2] },
    get searchName() { const s = SEARCHES.find(s => s[0] === this.v.search); return s?.[2] ? s[1] : "your search service" },
}

const odd = h => /[^\x00-\x7fÀ-žȘ-ț]|[×÷ıĸĿŀŉ]/.test(h) && /\.[a-z]+$/.test(h)
/** The name of a site as it may be shown. The engine spells mixed alphabets as xn--, here every letter that isn't ours is, so that gıthub.com can't pass for another site. A name that is foreign to its end (пример.рф) stays. */
export const honestHost = uri => { try { const h = uri.displayHost; return odd(h) ? uri.asciiHost : h } catch { return "" } }
/** An address as it may be shown. https://mybank.cz@evil.com is evil.com: what stands before the @ is only a name to sign in with. */
export function honest(url) {
    let u = url; try { if (!(u instanceof Ci.nsIURI)) u = Services.io.newURI(url); if (u.hasUserPass ?? u.userPass) u = u.mutate().setUserPass("").finalize() } catch {}
    try { return u.displaySpec.replace(u.displayHost, honestHost(u)) } catch { return u?.displaySpec ?? String(url) } // about: and the like have no host
}

/** Sites see the Firefox this engine comes from. Our own name would break some of them, and nobody else would have it. */
const UA = Cc["@mozilla.org/network/protocol;1?name=http"].getService(Ci.nsIHttpProtocolHandler).userAgent.replace(/ [^ ]+$/, ` Firefox/${parseInt(Services.appinfo.platformVersion)}.0`)
/** Fonts most Linux computers have. Only these exist then: which others are installed tells computers apart better than nearly anything else. */
const FONTS = ["Sans", "Sans Mono", "Serif"].map(f => "DejaVu " + f).concat(["Mono", "Sans", "Serif"].map(f => "Liberation " + f), ["Color Emoji", "Sans", "Sans Mono", "Serif", "Sans Math", "Sans Symbols", "Sans Symbols 2", ...["Arabic", "Hebrew", "Devanagari", "Thai"].flatMap(l => ["Sans " + l, "Serif " + l]), ...["JP", "KR", "SC", "TC", "HK"].flatMap(l => ["Sans CJK " + l, "Serif CJK " + l, "Sans Mono CJK " + l])].map(f => "Noto " + f)).join(",")
/** What the settings mean for the engine. On the default branch: nothing is left behind in the profile. */
function engine(v) {
    const set = (name, value) => { try { typeof value === "boolean" ? D.setBoolPref(name, value) : typeof value === "number" ? D.setIntPref(name, value) : D.setStringPref(name, value) } catch (e) { Cu.reportError(name + ": " + e) } }
    const all = {
        "javascript.enabled": v.javascript, "permissions.default.image": v.images ? 1 : 2, "media.autoplay.default": v.autoplay ? 0 : 1, "general.smoothScroll": v.smoothScroll, "pdfjs.disabled": !v.pdf, "dom.disable_open_during_load": !v.popups,
        "media.eme.enabled": v.protectedVideo, "layout.spellcheckDefault": v.spell ? 1 : 0, "widget.disable-swipe-tracker": v.swipe === "off", "browser.cache.disk.capacity": v.cacheMb * 1024, "browser.cache.disk.smart_size.enabled": false,
        // privacy
        "network.cookie.cookieBehavior": v.blockCookies ? 5 : 0, "privacy.globalprivacycontrol.enabled": v.gpc, "privacy.fingerprintingProtection": v.disguise, "dom.security.https_only_mode": v.https, "dom.security.https_first": true,
        // everybody looks the same, as in Tor and Mullvad Browser; the even sizes of pages are in window.css
        "privacy.resistFingerprinting": v.shield, "privacy.spoof_english": v.shield && !v.language ? 2 : 1, "font.system.whitelist": v.shield ? FONTS : "", "media.peerconnection.ice.no_host": v.shield, "media.peerconnection.ice.proxy_only_if_behind_proxy": v.shield,
        "network.lna.enabled": true, "network.lna.blocking": v.shield, "network.lna.websocket.enabled": v.shield, // a site asks before it reaches this computer or the home network
        // names of sites are looked up encrypted and never fall back to the provider; names of the home network stay at home
        "network.trr.mode": v.secureDns ? 3 : 5, "network.trr.uri": "https://dns.quad9.net/dns-query", "network.trr.excluded-domains": "lan,home,home.arpa,internal,intranet,localdomain,fritz.box",
        "media.peerconnection.ice.default_address_only": v.hideIp, "network.dns.disablePrefetch": !v.dnsPrefetch, "network.predictor.enabled": false, "network.prefetch-next": v.dnsPrefetch, "network.http.speculative-parallel-limit": v.dnsPrefetch ? 6 : 0,
        "places.history.enabled": v.remember && v.history, "network.IDN_show_punycode": false,
        // the lists of trackers and what is stripped from addresses, as in Firefox's strict protection
        ...Object.fromEntries(["privacy.trackingprotection.enabled", "privacy.trackingprotection.socialtracking.enabled", "privacy.trackingprotection.emailtracking.enabled", "privacy.query_stripping.enabled", "privacy.bounceTrackingProtection.enabled",
            "network.http.referer.disallowCrossSiteRelaxingDefault.top_navigation"].map(n => [n, v.strict])), // the last one: the next site learns which site you come from, never which page, even where a page allows it
        "privacy.query_stripping.strip_list": "utm_source utm_medium utm_campaign utm_term utm_content utm_id igshid igsh", // beside the list Firefox brings
        // no reports, no sponsored things, no studies
        ...Object.fromEntries(["toolkit.telemetry.enabled", "toolkit.telemetry.unified", "datareporting.healthreport.uploadEnabled", "datareporting.policy.dataSubmissionEnabled", "datareporting.usage.uploadEnabled", "app.normandy.enabled", "app.shield.optoutstudies.enabled", "browser.discovery.enabled", "extensions.getAddons.showPane", "extensions.htmlaboutaddons.recommendations.enabled", "network.captive-portal-service.enabled", "network.connectivity-service.enabled", "browser.ml.enable", "dom.private-attribution.submission.enabled", "signon.rememberSignons", "signon.autofillForms", "browser.formfill.enable"].map(n => [n, false])),
        "layout.css.prefers-color-scheme.content-override": v.theme === "system" ? 2 : v.theme === "light" ? 1 : 0, "print.prefer_system_dialog": true, "browser.download.useDownloadDir": !v.askWhere, "browser.download.folderList": v.downloadFolder ? 2 : 1, "browser.download.dir": v.downloadFolder,
        "browser.download.always_ask_before_handling_new_types": false, "browser.tabs.unloadOnLowMemory": false,
    }
    for (const [k, x] of Object.entries(all)) set(k, x)
    D.setStringPref("general.useragent.override", v.userAgent || UA)
    v.language ? P.setStringPref("intl.accept_languages", v.language) : P.clearUserPref("intl.accept_languages")
}
engine(Cfg.v)
/** Where the user turned the protection off with the lock, the site sees this computer as it is. */
const spare = () => D.setStringPref("privacy.resistFingerprinting.exemptedDomains", Services.perms.all.filter(p => /^trackingprotection(-pb)?$/.test(p.type) && p.capability === Services.perms.ALLOW_ACTION).flatMap(p => { try { return [p.principal.host, "*." + p.principal.host] } catch { return [] } }).join(","))
Services.obs.addObserver({ observe: p => { if (!p || p.QueryInterface(Ci.nsIPermission).type.startsWith("trackingprotection")) spare() } }, "perm-changed"); spare()

// --- the look, the same rules as in Trævl ---
const rgb = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16) / 255), hex = c => "#" + c.map(x => Math.round(Math.min(1, Math.max(0, x)) * 255).toString(16).padStart(2, "0")).join("")
export const hsl = c => { const [r, g, b] = rgb(c), M = Math.max(r, g, b), m = Math.min(r, g, b), d = M - m, l = (M + m) / 2; return [d ? ((M === r ? (g - b) / d + 6 : M === g ? (b - r) / d + 2 : (r - g) / d + 4) % 6) / 6 : 0, d ? d / (1 - Math.abs(2 * l - 1)) : 0, l] }
export const fromHsl = (h, s, l) => hex([0, 8, 4].map(n => { const k = (n + h * 12) % 12; return l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1)) }))
const bright = c => { const [r, g, b] = rgb(c).map(x => x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4); return 0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05 }
export const contrast = (a, b) => { a = bright(a); b = bright(b); return Math.max(a, b) / Math.min(a, b) } // as WCAG counts it
/** The CSS variables for these settings. `trying` is a colour being dragged in the wheel. */
export function look(v, systemLight, trying) {
    const light = v.theme === "light" || v.theme === "system" && systemLight, oled = v.theme === "oled", code = (trying || v.accent).toLowerCase(), tinted = /^#[0-9a-f]{6}$/.test(code), bg = light ? "#f4fbf9" : "#000000"
    const [ah, as] = tinted ? hsl(code) : [], tone = c => { if (!tinted) return c; const [, s, l] = hsl(c); return fromHsl(ah, s * Math.min(1, as / 0.6), l) }
    const soft = c => { const a = light ? 0.16 : 0.2, b = rgb(bg); return hex(rgb(c).map((x, i) => x * a + b[i] * (1 - a))) }, surface2 = tone(light ? "#d9ece7" : oled ? "#071614" : "#0d2421")
    const readable = c => { let [h, s, l] = hsl(c), now = c; for (; l >= 0 && l <= 1 && Math.min(contrast(now, soft(now)), contrast(now, surface2)) < 4.5; l += light ? -0.01 : 0.01) now = fromHsl(h, s, l); return now } // lighter or darker only as far as words written in it need
    const accent = tinted ? readable(code) : light ? "#086354" : "#5fe0c0", scale = v.fontSize / 100
    return {
        "--bg": bg, "--surface": tone(light ? "#e6f4f0" : oled ? "#000000" : "#071614"), "--surface2": surface2, "--surface3": tone(light ? "#c9e2db" : oled ? "#0d2421" : "#143531"), "--text": light ? "#06211c" : "#e4fff8", "--text2": tone(light ? "#27493f" : "#a9dccf"), "--text3": tone(light ? "#44665c" : "#74b3a5"),
        "--line": tone(light ? "#a5cbc1" : "#146a60"), "--line-soft": tone(light ? "#cbe3dc" : "#0c3a36"), "--accent": accent, "--accent-text": contrast(accent, "#00211a") > contrast(accent, "#ffffff") ? "#00211a" : "#ffffff", "--accent-soft": soft(accent), "--bad": light ? "#b3261e" : "#f07070", "--ok": light ? "#0a6b45" : "#4fd09a",
        "--radius": v.corners === "square" ? "0px" : v.corners === "round" ? "14px" : "6px", "--row": Math.round((v.density === "compact" ? 30 : v.density === "spacious" ? 44 : 36) * Math.max(1, scale)) + "px", "--gap": v.density === "compact" ? "4px" : v.density === "spacious" ? "12px" : "8px",
        "--size": 15 * scale + "px", "--small": 13 * scale + "px", "--font": `"${v.font.replace(/["\\]/g, "")}", "Source Sans 3", sans-serif`, "--motion": v.motion ? "120ms" : "0ms", "color-scheme": light ? "light" : "dark",
    }
}
/** Puts the look on a page of ours and keeps it there when the settings change. */
export function wear(window) {
    const m = window.matchMedia("(-moz-system-dark-theme)"), put = trying => { for (const [k, x] of Object.entries(look(Cfg.v, !m.matches, trying))) window.document.documentElement.style.setProperty(k, x); window.document.documentElement.toggleAttribute("shield", Cfg.v.shield) }
    put(); m.addEventListener("change", () => put()); Cfg.on(() => put(), window); return put
}
