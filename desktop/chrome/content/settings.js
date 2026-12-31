"use strict"
// Every setting is a row in `PAGES`. The search, "Reset" and the page itself are all made from that one table.
// `about` waits behind an i, `warn` is always there. What follows a "more" row is shown after a click on it.
const v = () => Cfg.v, opt = (...l) => l, fontsHere = new Set(Cc["@mozilla.org/gfx/fontenumerator;1"].createInstance(Ci.nsIFontEnumerator).EnumerateFonts(null, null)), CD = Ci.nsIClearDataService
const wipe = flags => new Promise(r => Services.clearData.deleteData(flags, { onDataDeleted: r })), sure = async (title, text, yes) => (await win.Dialogs.card({ title, text, buttons: [yes, "Cancel"] })).button === 0
const names = { "desktop-notification": "send notifications", geolocation: "know your location", camera: "use the camera", microphone: "use the microphone", popup: "open pop-up windows", "persistent-storage": "keep files here", "local-network": "reach your network", "loopback-network": "reach this computer", midi: "use MIDI devices", xr: "use a headset", "autoplay-media": "play by itself" }
const AI = ChromeUtils.importESModule("chrome://traevl/content/ai.sys.mjs")
const PAGES = [
    { id: "general", name: "General", icon: "home", rows: [
        { head: "Start" },
        { key: "startWith", type: "pick", name: "Open with", options: opt(["home", "New tab page"], ["tabs", "Tabs from last time"], ["page", "A page of my own"]) },
        { key: "homeUrl", type: "text", name: "My page", about: "Used for new tabs and the home button.", hint: "https://example.com", when: () => v().startWith === "page" },
        { type: "standard", name: "Default browser", about: "Links from other programs open here.", when: () => !PRIVATE },
        { head: "Search" },
        { key: "search", type: "pick", name: "Search with", about: "Used when you type words in the address field.", options: Cfg.SEARCHES.map(([id, n]) => [id, n]) },
        { key: "searchUrl", type: "text", name: "Address of my search", warn: "Write %s where the words go.", hint: "https://example.com/?q=%s", when: () => v().search === "custom" },
        { key: "shortcuts", type: "lines", name: "Search shortcuts", words: "keyword bang youtube github wikipedia yt gh", about: "“yt lofi” in the address field searches YouTube. One on each line: a short word, then the address with %s where the words go." },
        { head: "Writing" },
        { key: "spell", name: "Check spelling", words: "spellcheck dictionary language grammar pravopis", about: "Words that aren't in the dictionary get a wavy line. Click one with the right button to correct it. What you write never leaves this computer." },
        { type: "dictionaries", name: "Dictionaries", words: "spelling language", when: () => v().spell },
        { head: "Files and bookmarks" },
        { key: "downloadFolder", type: "folder", name: "Save files to" },
        { key: "askWhere", name: "Ask where to save each file" },
        { type: "bring", wide: true, name: "Bring bookmarks and history from another browser", words: "import firefox librewolf chrome brave edge traevl", about: "Nothing changes there, and what you already have here stays. Passwords have their own import." },
        { type: "more" },
        { head: "New tab page" },
        { key: "homeSearch", name: "Search field" }, { key: "homeBookmarks", name: "Bookmarks" }, { key: "homeRecent", name: "Recently visited pages" },
    ] },
    { id: "look", name: "Appearance", icon: "palette", rows: [
        { type: "themes", key: "theme", wide: true, name: "Theme", words: "dark light black white night mode colour color" },
        { type: "accent", key: "accent", wide: true, name: "Accent colour", words: "color wheel" },
        { key: "font", type: "pick", name: "Font", options: ["Source Sans 3", ...["Inter", "Inter Tight", "JetBrains Mono", "Noto Sans", "Cantarell", "Ubuntu", "DejaVu Sans", "Atkinson Hyperlegible", "OpenDyslexic"].filter(f => fontsHere.has(f))].map(f => [f, f]) },
        { key: "fontSize", type: "slider", name: "Text size", from: 80, to: 160, step: 5, unit: " %" },
        { key: "density", type: "pick", name: "Spacing", options: opt(["compact", "Compact"], ["normal", "Normal"], ["spacious", "Spacious"]) },
        { key: "corners", type: "pick", name: "Corners", options: opt(["square", "Square"], ["soft", "Soft"], ["round", "Round"]) },
        { key: "forceDark", name: "Make all sites dark", about: "Also sites that have no dark version. Some may look odd." },
        { type: "more" },
        { key: "motion", name: "Animations" },
        { key: "titleBar", name: "Title bar of the window", about: "For desktops that don't tile windows, so that you can grab it." },
    ] },
    { id: "bars", name: "Tabs and toolbar", icon: "layout-sidebar", rows: [
        { head: "Tabs" },
        { key: "tabs", type: "pick", name: "Where tabs are", options: opt(["left", "On the left"], ["right", "On the right"], ["top", "At the top"]) },
        { key: "closeButtons", type: "pick", name: "Close button", options: opt(["all", "On every tab"], ["active", "On the open tab"], ["hover", "Under the mouse"]) },
        { key: "newTabNext", name: "Open new tabs next to the current one" },
        { key: "confirmClose", name: "Ask before closing several tabs" },
        { head: "Bars" },
        { key: "sidebar", name: "Sidebar", about: "When it is hidden, it comes out as you move the mouse to the edge.", when: () => v().tabs !== "top" },
        { key: "bookmarksBar", name: "Bookmarks bar" },
        { head: "Loaded tabs" },
        { type: "memory", name: "In use now", words: "memory ram", about: "The memory of the browser and all its pages, without program files that other programs share. A paused tab shows at once but uses no processor. One that isn't loaded is grey and loads when you click it." },
        { key: "keepTabs", type: "pick", name: "Always keep loaded", words: "memory ram unload sleep", about: "They also load by themselves when the browser starts. More tabs need more memory.", options: [[1, "Only the open tab"], ...[3, 5, 10, 20, 40].map(n => [n, `The last ${n} I used`]), [100000, "All tabs"]] },
        { key: "sleep", type: "pick", name: "Unload the others after", words: "memory ram sleep free", about: "Counted from when you last looked at the tab. One with something typed in it stays loaded.", options: opt([5, "5 minutes"], [15, "15 minutes"], [30, "30 minutes"], [120, "2 hours"], [480, "8 hours"], [1440, "A day"], [0, "Never"]), when: () => v().keepTabs < 100000 },
        { key: "freeze", name: "Pause tabs I'm not looking at", words: "freeze background", about: "After a quarter of an hour. They stay loaded but use no processor. Tabs that play sound keep going. Turn it off if a chat or a game has to run in the background." },
        { key: "awake", type: "text", wide: true, name: "Sites that never sleep", words: "memory pause freeze unload background chat", about: "For chats, music and mail that must go on in the background. A right click on a tab does the same.", hint: "discord.com mail.google.com" },
        { type: "more" },
        { key: "sidebarWidth", type: "slider", name: "Width of the sidebar", from: 170, to: 420, step: 10, unit: " px" },
        { key: "showNav", name: "Bookmarks, history, downloads and settings in the sidebar" },
        { head: "Buttons in the toolbar" },
        { key: "toolbarLabels", name: "Names next to the icons" }, { key: "btnHome", name: "Home" }, { key: "btnBookmark", name: "Bookmark star" }, { key: "btnZoom", name: "Zoom, when it isn't normal" }, { key: "btnDownloads", name: "Downloads" }, { key: "btnAi", name: "Ask AI and agents" },
    ] },
    { id: "privacy", name: "Privacy", icon: "shield", gap: true, rows: [
        { head: "Ads and tracking" },
        { key: "blocker", type: "pick", name: "Ad blocker", words: "block ads adblock youtube ublock brave fast start memory ram light", about: "Full is uBlock Origin: it blocks the most, also in YouTube, and hides the empty boxes. Light is the blocker inside Firefox: Trævl opens in half the time and takes 100 to 200 MB less, but empty boxes and ads inside videos can stay.", options: opt(["full", "Full, uBlock Origin"], ["light", "Light, faster start"]) },
        { type: "ublock", name: "uBlock Origin", words: "block ads adblock youtube filters lists rules cookie banner consent", about: "Its own page has the filter lists, your own rules and the sites where nothing is blocked. To hide cookie questions, turn on “Cookie notices” among its lists.", when: () => v().blocker === "full" },
        { key: "strict", name: "Block known trackers in the engine too", about: "Firefox's lists, and tracking codes taken off addresses. On a site where something breaks, turn it off with the lock in the address field." },
        { key: "blockCookies", name: "Keep cookies of other sites apart", words: "third party cookie", about: "A company that is on many sites gets a new jar on each of them, so it can't follow you. Sign-in windows still work." },
        { key: "shield", name: "Look like everybody else", words: "fingerprint fingerprinting tor mullvad letterbox resist timezone canvas fonts", about: "Sites see a common computer with even window sizes, a few fonts, light pages and Iceland's clock, and must ask before they reach your home network. Scrolling is less smooth. Where a site breaks, turn it off with the lock in the address field." },
        { key: "disguise", when: () => !v().shield, name: "Make this computer harder to recognise", words: "fingerprint fingerprinting canvas webgl audio fonts tracking", about: "Sites see only common fonts, a general graphics card and slightly changed pictures and sound." },
        { key: "https", name: "Open only encrypted pages", words: "https secure", about: "Every site is asked for an encrypted connection anyway. With this, a page without one opens only after you agree." },
        { key: "secureDns", name: "Encrypt the lookup of sites", words: "dns encrypted doh quad9 provider", about: "Names of sites go encrypted to Quad9, a Swiss foundation, not to your internet provider. Turn it off where a school or hotel network blocks it." },
        { head: "What stays on this computer" },
        { key: "remember", name: "Stay signed in after closing", about: "When off, cookies, history and tabs are forgotten each time you close the browser." },
        { key: "history", name: "Remember history", when: () => v().remember },
        { type: "clear", wide: true, name: "Delete browsing data", words: "sign out log out cookies sign-ins history downloads cache clear forget" },
        { type: "more" },
        { head: "Sites may ask to use", about: "When off, they are refused without asking." },
        { key: "askCamera", name: "Camera and microphone" }, { key: "askLocation", name: "Location" }, { key: "askNotifications", name: "Notifications" }, { key: "askScreen", name: "Screen sharing" },
        { type: "decided", wide: true, name: "Sites you have decided about", words: "permissions" },
        { head: "Fine tuning" },
        { key: "gpc", name: "Tell sites not to sell my data", about: "Sends Global Privacy Control." },
        { key: "hideIp", name: "Hide my local address in video calls" },
        { key: "dnsPrefetch", name: "Look up links before I click them", about: "A little faster, tells your internet provider more." },
    ] },
    { id: "sites", name: "Websites", icon: "world", rows: [
        { key: "zoom", type: "slider", name: "Zoom", words: "page size", from: 50, to: 200, step: 5, unit: " %" },
        { key: "language", type: "text", name: "Languages for sites", words: "translate interface", about: "In order of preference. Empty means English. The browser itself is only in English for now.", hint: "cs-CZ, cs, en" },
        { key: "autoplay", name: "Videos may start with sound before you click", words: "autoplay play by themselves" },
        { key: "popups", name: "Pop-up windows" },
        { key: "protectedVideo", name: "Protected video", words: "drm widevine netflix spotify disney hbo max", about: "For Netflix, Spotify and other paid services. The first of them downloads Widevine, a closed program by Google." },
        { key: "pdf", name: "Open PDF files in the browser", about: "When off, they are downloaded." },
        { type: "more" },
        { key: "smoothScroll", name: "Smooth scrolling", words: "touchpad glide momentum inertia kinetic wheel" },
        { key: "swipe", type: "pick", name: "Swipe sideways with two fingers", words: "touchpad gesture history", options: opt(["on", "Back and forward"], ["flipped", "The other way round"], ["off", "Off"]) },
        { key: "plainRed", name: "Red address on unencrypted pages" },
        { key: "images", name: "Load images" },
        { key: "javascript", name: "JavaScript", warn: "Most sites don't work without it." },
    ] },
    { id: "passwords", name: "Passwords", icon: "key", rows: [
        { type: "passwords", wide: true, name: "Saved passwords", words: "logins sign in import csv keyring dashlane chrome firefox", about: "They live in your system keyring, encrypted by the desktop and shared with the older Trævl. Click a field on a sign-in page to fill one in." },
        { key: "savePasswords", name: "Offer to save passwords", words: "remember logins", about: "Asked after you sign in somewhere, never in private windows. An extension such as Dashlane can turn this off to do it itself." },
        { key: "neverSave", type: "text", wide: true, name: "Never ask on these sites", hint: "bank.example forum.example", when: () => v().savePasswords },
    ] },
    { id: "ai", name: "Ask AI", icon: "sparkles", rows: [
        { head: "Your AI", about: "Connect one or several and switch between them in the panel (" + win.Keys.of("ask") + "). Keys are stored in your system keyring, not in a file." },
        ...AI.PRESETS.filter(p => !p.far).map(p => ({ type: "service", wide: true, name: "", words: p.name, service: p.id })),
        { head: "Asking" },
        { key: "aiPage", name: "Let the AI read the page you ask about", about: "Only when you ask, never on its own." },
        { key: "aiExtra", type: "text", wide: true, name: "Always tell it this", hint: "For example: explain things as if I were 15" },
        { key: "aiPrompts", type: "lines", name: "Quick questions", about: "One on each line. They are buttons in the Ask AI panel." },
        { type: "more" },
        ...AI.PRESETS.filter(p => p.far).map(p => ({ type: "service", wide: true, name: "", words: p.name, service: p.id })),
        { head: "Fine tuning" },
        { key: "aiChars", type: "pick", name: "How much of a long page it reads", about: "More costs more with a paid service and is slower on this computer.", options: opt([0, "Automatic"], [6000, "Beginning, about 2 pages"], [20000, "About 7 pages"], [60000, "About 20 pages"], [200000, "About 65 pages"]) },
        { key: "aiFont", type: "slider", name: "Text size of answers", from: 80, to: 160, step: 5, unit: " %" },
        { key: "aiEnter", name: "Enter sends the question", about: "When off, Ctrl+Enter sends it and Enter starts a new line." },
        { key: "aiIgpu", name: "Ollama: use the graphics chip in the processor", words: "gpu igpu", about: "Faster on newer laptops. Ollama leaves it off because some chips are unstable. Applies when the browser starts Ollama itself." },
    ] },
    { id: "extend", name: "Extensions and agents", icon: "puzzle", rows: [
        { head: "AI agents", about: "They work in their own tabs behind yours, signed in where you are. They see one of yours only when you give it: right click on the tab. Never in private windows." },
        { key: "agent", name: "Let an agent use this browser", words: "mcp browser-mcp claude automation control connect" },
        { type: "note", when: () => v().agent, text: () => PRIVATE ? "Not in this private window." : win.Hub.explained },
        { key: "agentAsk", type: "pick", name: "An agent asks me", words: "permission allow confirm autonomous", when: () => v().agent, about: "Risky steps are paying, sending, publishing, deleting, signing in, giving access, handing over a file and running code. With Never it does all of that on its own, and a dishonest page could talk it into it.", options: opt(["never", "Never"], ["risky", "Before risky steps"], ["sites", "Also on every new site"]) },
        { key: "agentModel", type: "pick", name: "Model for jobs given here", words: "sonnet opus haiku claude", when: () => v().agent, about: "Jobs from the Agents panel are done by the Claude Code on this computer, with your account there. It gets this browser and nothing else: no files and no commands.", options: opt(["claude-haiku-5-5", "Haiku 5.5, quick"], ["claude-sonnet-5-6", "Sonnet 5.6"], ["claude-opus-5-6", "Opus 5.6, thorough"]) },
        { key: "agentEffort", type: "pick", name: "How hard it thinks", words: "effort", when: () => v().agent, options: opt(["low", "Little, quickest"], ["medium", "Normal"], ["high", "A lot, slower"]) },
        { key: "agentBlocked", type: "text", wide: true, name: "Sites an agent must never see", words: "blocked mcp", when: () => v().agent, about: "They are left out of its lists too, with everything under them. The blocked sites from browser-mcp's own list always count.", hint: "bank.com mail.example.com" },
        { key: "agentEval", name: "Let an agent run its own code on pages", words: "eval javascript mcp", when: () => v().agent, about: "Handy for developers. Code can read everything on a page, also a password that is filled in." },
        { head: "Extensions" },
        { type: "extensions", wide: true, name: "Extensions", words: "add-ons addons dashlane ublock", about: "Everything from Firefox's shop works here: open a page there and click “Add to Firefox”." },
        { type: "go", name: "Manage them", words: "remove update permissions", text: "Open", icon: "puzzle", run: () => win.openExtensions() },
        { type: "go", name: "Find more", text: "addons.mozilla.org", icon: "external-link", run: () => win.Tabs.add("https://addons.mozilla.org/firefox/extensions/") },
        { head: "Your own scripts and styles", about: "Put a .js or .css file in the folder and it runs on pages. Lines such as // @match https://example.com/* say on which ones, as in Tampermonkey. In a style they stand in the first /* comment */." },
        { key: "scripts", name: "Run my scripts and styles", words: "userscript tampermonkey css" },
        { type: "scripts", name: "Scripts folder", when: () => v().scripts },
    ] },
    { id: "keys", name: "Shortcuts", icon: "keyboard", gap: true, rows: [
        { type: "note", text: "Click a shortcut, then press the new keys. Ctrl+1 to Ctrl+8 open that tab, Ctrl+9 the last one." },
        ...win.Keys.all.map(a => ({ type: "shortcut", name: a.name, action: a.id })),
    ] },
    { id: "advanced", name: "Advanced", icon: "adjustments", rows: [
        { head: "Engine" },
        { key: "pace", type: "pick", name: "Pictures a second", words: "fps hz refresh rate smooth fast 144 240 battery power", about: "Fewer keep the computer cooler while things move. Automatic draws as many as the screen shows while you scroll, point or type, and 60 when you only watch.", options: opt(["auto", "Automatic"], ["screen", "As many as the screen shows"], ["120", "120"], ["60", "60"]) },
        { key: "batteryPace", type: "pick", name: "On battery", words: "fps hz power laptop energy pictures a second", options: opt(["screen", "No change"], ["120", "At most 120"], ["60", "At most 60"]) },
        { key: "cacheMb", type: "slider", name: "Size of the cache", words: "saved parts of sites disk space", from: 50, to: 1000, step: 50, unit: " MB" },
        { head: "For developers" },
        { key: "userAgent", type: "text", wide: true, name: "User agent", about: "How the browser introduces itself. Empty means the normal one.", hint: Cc["@mozilla.org/network/protocol;1?name=http"].getService(Ci.nsIHttpProtocolHandler).userAgent },
        { type: "go", name: "All settings of the engine", words: "about:config flags preferences", warn: "A wrong one can break things.", text: "Open", icon: "code", run: () => win.Tabs.add("about:config") },
        { type: "go", name: "Processes and what they use", words: "task manager memory processor about:processes", text: "Open", icon: "adjustments", run: () => win.Tabs.add("about:processes") },
        { type: "go", name: "Copy all settings of Trævl", words: "backup export", text: "Copy", icon: "copy", run: () => win.copy(Services.prefs.getStringPref("traevl.settings", "{}")) },
    ] },
    { id: "about", name: "Help and about", icon: "info-circle", rows: [
        { type: "about", name: "" },
        { head: "Page looks broken?" }, { type: "note", text: "Click the lock in the address field and turn off the protection there. With the full ad blocker also click uBlock's shield in the toolbar and turn it off for that site." },
        { head: "A video doesn't play?" }, { type: "note", text: "Netflix, Spotify and similar services need Protected video, in Websites." },
        { head: "Made with" }, { type: "note", text: "Firefox's engine Gecko and its parts by Mozilla (MPL 2.0), Tabler Icons (MIT), Source Sans 3 by Adobe (OFL 1.1)." },
    ] },
]
const kinds = {
    toggle: r => toggle(r.name, v()[r.key], on => Cfg.set(r.key, on)),
    pick: r => { const s = make("select", { ariaLabel: r.name }, r.options.map(([x, n]) => make("option", { value: x }, n))), show = () => { s.value = v()[r.key] }; show(); s.onchange = () => Cfg.set(r.key, typeof Cfg.DEFAULTS[r.key] === "number" ? +s.value : s.value); return s },
    text: r => { const i = make("input", { type: "text", value: v()[r.key], placeholder: r.hint ?? "", ariaLabel: r.name, spellcheck: false }); i.onchange = () => Cfg.set(r.key, i.value.trim()); return i },
    lines: r => { const i = make("textarea", { value: v()[r.key], ariaLabel: r.name, spellcheck: false }); i.onchange = () => Cfg.set(r.key, i.value); return i },
    slider: r => { const i = make("input", { type: "range", min: r.from, max: r.to, step: r.step, value: v()[r.key], ariaLabel: r.name }), o = make("output", {}, v()[r.key] + r.unit); i.oninput = () => { o.textContent = i.value + r.unit }; i.onchange = () => Cfg.set(r.key, +i.value); return make("span", {}, i, o) },
    folder: r => { const at = make("span", { className: "dim" }, v()[r.key]); if (!v()[r.key]) ChromeUtils.importESModule("resource://gre/modules/Downloads.sys.mjs").Downloads.getSystemDownloadsDirectory().then(d => { at.textContent = d }); return make("span", { className: "flow" }, at, btn("folder", "", () => { const p = Cc["@mozilla.org/filepicker;1"].createInstance(Ci.nsIFilePicker); p.init(win.browsingContext, r.name, p.modeGetFolder); p.open(x => { if (x === p.returnOK) { Cfg.set(r.key, p.file.path); at.textContent = p.file.path } }) }, { text: "Change" })) },
    themes: themeRow, bring: bringRow, accent: wheel,
    go: r => btn(r.icon, "", r.run, { text: r.text }), note: r => make("p", {}, typeof r.text === "function" ? r.text() : r.text),
    dictionaries: () => { const l = Cc["@mozilla.org/spellchecker/engine;1"].getService(Ci.mozISpellCheckingEngine).getDictionaryList(), say = new Intl.DisplayNames(undefined, { type: "language" }); return make("span", { className: "flow" }, make("span", { className: "dim" }, l.length ? l.map(x => { try { return say.of(x.replace("_", "-")) } catch { return x } }).join(", ") : "None yet"), btn("plus", "", () => win.Tabs.add("https://addons.mozilla.org/firefox/language-tools/"), { text: "Get one" })) },
    scripts: () => { const S = ChromeUtils.importESModule("chrome://traevl/content/scripts.sys.mjs"); return make("span", { className: "flow" }, btn("folder", "", async () => { await IOUtils.makeDirectory(S.FOLDER, { ignoreExisting: true }); win.showFile(S.FOLDER) }, { text: "Open folder" }), btn("refresh", "", async () => { const n = await S.loadScripts(); win.toast(n === 1 ? "1 script loaded. Reload pages to see it." : n + " scripts loaded. Reload pages to see them.") }, { text: "Load again" })) },
    memory: () => {
        const n = make("b", { className: "accent" }), what = make("p", { className: "dim" }), look = async () => { const p = await ChromeUtils.requestProcInfo(), all = [p, ...p.children].reduce((s, x) => s + x.memory, 0), t = [...Services.wm.getEnumerator("navigator:browser")].flatMap(w => w.Tabs?.all ?? []), off = t.filter(x => x.asleep).length, still = t.filter(x => x.rests).length; n.textContent = Math.round(all / 1048576) + " MB"; what.textContent = `${t.length - off} loaded${still ? `, ${still} of them paused` : ""}, ${off} not loaded` }
        look(); return make("div", {}, make("span", { className: "flow" }, n, btn("refresh", "Look again", look), btn("", "", async () => { await win.Tabs.freeAll(); setTimeout(look, 1500) }, { text: "Unload hidden tabs" })), what)
    },
    ublock: () => { const box = make("span", { className: "flow" }); (async () => { const { AddonManager } = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs"), a = await AddonManager.getAddonByID("uBlock0@raymondhill.net"), p = WebExtensionPolicy.getByID("uBlock0@raymondhill.net"); box.replaceChildren(...(a?.isActive && p ? [make("span", { className: "ok" }, "On, version " + a.version), btn("settings", "", () => win.Tabs.add(p.getURL("dashboard.html")), { text: "Its settings" })] : [make("span", { className: "bad" }, a ? "Turned off" : "Not installed"), a ? btn("", "", () => win.openExtensions(), { text: "Turn on" }) : btn("plus", "", () => win.Tabs.add("https://addons.mozilla.org/firefox/addon/ublock-origin/"), { text: "Get it" })])) })(); return box },
    extensions: () => { const box = make("div"); const draw = async () => { const { AddonManager } = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs"), l = (await AddonManager.getAddonsByTypes(["extension"])).filter(a => !a.isBuiltin && !a.hidden).sort((a, b) => a.name.localeCompare(b.name)); box.replaceChildren(...(l.length ? l.map(a => make("div", { className: "set" }, make("div", { className: "what flow" }, a.iconURL && make("img", { className: "pic", alt: "", src: a.iconURL }), make("b", {}, a.name), make("small", { className: "dim" }, a.version)), toggle(a.name, a.isActive, on => on ? a.enable() : a.disable()))) : [make("p", { className: "dim" }, "None yet.")])) }; draw(); return box },
    clear: () => make("div", { className: "flow" }, btn("history", "", async () => { if (await sure("Delete the history?", "The list of closed tabs goes too.", "Delete")) { await wipe(CD.CLEAR_HISTORY); forgetTabs(); win.toast("History deleted") } }, { text: "History" }),
        btn("user", "", async () => { if (await sure("Sign out of all sites?", "Drafts and offline files that sites keep here go too.", "Sign out")) { await wipe(CD.CLEAR_COOKIES_AND_SITE_DATA | CD.CLEAR_AUTH_CACHE | CD.CLEAR_AUTH_TOKENS); win.toast("Signed out everywhere. Reload pages that are open.") } }, { text: "Cookies and sign-ins" }),
        btn("file", "Saved parts of sites, so that they open faster", async () => { await wipe(CD.CLEAR_ALL_CACHES); win.toast("Cache deleted") }, { text: "Cache" }),
        btn("trash", "", async () => { if (await sure("Delete the history, sign-ins and all that sites stored?", "Bookmarks, saved passwords, extensions and settings stay.", "Delete")) { await wipe(CD.CLEAR_HISTORY | CD.CLEAR_COOKIES_AND_SITE_DATA | CD.CLEAR_ALL_CACHES | CD.CLEAR_AUTH_CACHE | CD.CLEAR_AUTH_TOKENS | CD.CLEAR_DOWNLOADS | CD.CLEAR_PERMISSIONS); Cfg.set("zooms", {}); forgetTabs(); win.toast("Everything is gone. Reload pages that are open.") } }, { text: "Everything", cls: "bad" })),
    decided: () => { const box = make("div"), P = Services.perms, draw = () => { const l = P.all.filter(p => names[p.type] && !p.principal.schemeIs("moz-extension") && !p.principal.schemeIs("chrome")); box.replaceChildren(...(l.length ? l.map(p => make("div", { className: "set" }, make("span", {}, `${short(p.principal.originNoSuffix)} ${p.capability === P.ALLOW_ACTION ? "may" : "may not"} ${names[p.type]}`), btn("", "", () => { P.removePermission(p); draw() }, { text: "Forget" }))) : [make("p", { className: "dim" }, "None yet.")])) }; draw(); return box },
    shortcut: r => {
        const K = win.Keys, b = btn("", "Change the shortcut for " + r.name, () => { b.textContent = "Press the keys…"; b.classList.add("on"); K.catching = e => {
            if (/^(Control|Shift|Alt|Meta|AltGraph)$/.test(e.key)) return; if (e.key === "Escape") return show(); if (!/^F\d+$/.test(e.key) && !(e.ctrlKey || e.altKey || e.metaKey)) return win.toast("Add Ctrl or Alt, otherwise you couldn't type that letter")
            const t = K.text(e), other = K.all.find(a => a.id !== r.action && (v().keys[a.id] ?? a.keys).split(" ").includes(t)); if (other) win.toast(`${t} already does “${other.name}”`); else { const { [r.action]: _, ...rest } = v().keys; Cfg.set("keys", K.all.find(a => a.id === r.action).keys === t ? rest : { ...rest, [r.action]: t }) } show()
        } }, { text: "", cls: "" }), back = btn("arrow-back-up", "Back to the original", () => { const { [r.action]: _, ...rest } = v().keys; Cfg.set("keys", rest); show() }), show = () => { K.catching = null; b.classList.remove("on"); b.textContent = K.of(r.action); back.hidden = !v().keys[r.action] }
        b.onblur = () => { if (K.catching) show() }; show(); return make("span", { className: "flow" }, back, b)
    },
    passwords: () => {
        const { Vault, bare } = ChromeUtils.importESModule("chrome://traevl/content/vault.sys.mjs"), box = make("div"), list = make("div", { className: "logins" }), find = make("input", { type: "text", ariaLabel: "Search saved passwords", spellcheck: false }); let shown = null
        const note = make("p", { className: "bad", hidden: true }, "No system keyring is running, so passwords can't be saved. Install libsecret and GNOME Keyring, KWallet or KeePassXC. They are never written to an ordinary file.")
        const bring = btn("file", "Bring a CSV file from Chrome, Firefox or Dashlane", () => { const p = Cc["@mozilla.org/filepicker;1"].createInstance(Ci.nsIFilePicker); p.init(win.browsingContext, "Passwords exported from Chrome, Firefox or Dashlane", p.modeOpen); p.appendFilter("Passwords", "*.csv"); p.appendFilters(p.filterAll); p.open(async x => { if (x === p.returnOK) bringPasswords(p.file.path) }) }, { text: "Import" })
        const get = async (l, then) => { const s = await Vault.get(l); s ? then(s) : win.toast("The keyring didn't give the password") }
        const draw = () => {
            const w = plain(find.value.trim()), all = Vault.saved.filter(l => plain(l.host + " " + l.user).includes(w)); note.hidden = Vault.state !== "missing"; bring.hidden = PRIVATE || Vault.state !== "ready"; find.placeholder = `Search ${Vault.saved.length} saved ${Vault.saved.length === 1 ? "password" : "passwords"}`
            list.replaceChildren(...all.map(l => { const id = l.host + " " + l.user, open = shown?.id === id; return make("div", { className: "set" }, make("div", { className: "what" }, make("b", {}, l.host), make("p", { className: open ? "accent" : "" }, open ? shown.text : l.user || "No user name")), make("span", { className: "flow" },
                btn("", `${open ? "Hide" : "Show"} the password for ${l.host}`, () => { if (open) { shown = null; draw() } else get(l, text => { shown = { id, text }; draw() }) }, { text: open ? "Hide" : "Show" }), btn("copy", "Copy the password", () => get(l, text => { const c = Cc["@mozilla.org/widget/clipboardhelper;1"].getService(Ci.nsIClipboardHelper); c.copyString(text, null, c.SENSITIVE); win.toast("Password copied") })),
                !PRIVATE && btn("trash", "Remove", async () => { if (await sure(`Remove the password for ${l.host}?`, bare(l.user) ? `The one of ${bare(l.user)}. This can't be undone.` : "This can't be undone.", "Remove")) await Vault.clear(l) }))) }))
        }
        find.oninput = draw; Vault.on(() => list.isConnected && draw(), window); Vault.refresh().then(draw); draw(); box.append(note, make("div", { className: "flow" }, find, bring), list); return box
    },
    service: serviceCard,
    standard: () => { const box = make("span"); (async () => { const yes = await win.Standard?.is(); box.replaceChildren(yes ? make("span", { className: "ok" }, "This is your default browser") : btn("", "", async () => { box.replaceChildren(make("span", { className: "dim" }, await win.Standard?.make() ? "This is your default browser" : "That didn't work")) }, { text: "Make it my default" })) })(); return box },
    about: () => make("div", {}, make("h2", { style: "margin-top: 0" }, "Trævl"), make("p", { className: "dim" }, `On Firefox's engine, Gecko ${Services.appinfo.platformVersion}, installed with the system and updated with it.`), btn("copy", "", () => win.copy(`Trævl on Gecko ${Services.appinfo.platformVersion}, build ${Services.appinfo.platformBuildID}\nSystem: ${Services.sysinfo.getProperty("name")} ${Services.sysinfo.getProperty("version")}\nTabs: ${win.Tabs.all.length}`), { text: "Copy details for a bug report" })),
}
const cards = {} // which are open and what they found, so that drawing them again changes nothing
/** One AI service: connect it, choose its model, use it. */
function serviceCard(r) {
    const id = r.service, c = cards[id] ??= { names: [] }, box = make("div", { className: "service" })
    const connect = async typed => {
        const s = AI.service(id), k = AI.keyOf(s); c.wrong = ""; if (s.key && !s.optionalKey && !c.place && !typed) { c.wrong = "Paste your key first."; return draw() } if (!s.url && s.kind !== "claude-code") { c.wrong = "Type the address of the server first."; return draw() }
        c.busy = true; draw(); const turn = c.turn = {}
        try { if (typed) { c.place = await AI.saveKey(k, typed, PRIVATE); c.changing = false } const l = await AI.models(s); if (c.turn !== turn) return; c.names = l; c.refused = false; const known = n => l.some(m => m.name === n); if (s.model && known(s.model)) use(s.model); else if (l.length === 1 || s.kind === "ollama" && l.length) use(l[0].name) } catch (e) { if (c.turn !== turn) return; c.wrong = e.message.replace(/ (Check|Choose) .*Settings → Ask AI\./, ""); c.refused = /didn't accept the key/.test(e.message) }
        c.busy = false; draw()
    }
    const use = model => { AI.setService(id, { model, on: true }); if (!Cfg.v.services[Cfg.v.aiService]?.on) Cfg.set("aiService", id); draw() }
    const open = async () => { c.open = !c.open; c.changing = false; c.wrong = ""; draw(); if (!c.open) return; const s = AI.service(id); if (s.needs && !await AI.findProgram(s.needs)) { c.missing = true; return draw() } if (s.key) { c.place = (await AI.findKey(AI.keyOf(s))).place; draw() } if (s.on || !s.key) connect() }
    const draw = () => {
        const s = AI.service(id), active = AI.current()?.id === id, out = [], head = btn(s.local ? "cpu" : s.key ? "key" : "sparkles", "", open, { cls: "q head" }); head.append(make("span", {}, make("b", {}, s.name), make("small", {}, s.on ? AI.shortModel(s.model) : s.about)), make("small", { className: s.on ? "accent" : "" }, active ? "In use" : s.on ? "Connected" : ""), icon(c.open ? "chevron-down" : "chevron-right")); head.setAttribute("aria-expanded", !!c.open); box.classList.toggle("on", active)
        if (c.open) {
            if (c.missing) out.push(make("p", {}, "Claude Code isn't installed on this computer. Install it, sign in once in a terminal, then come back here."))
            // the address can change: a key is for one server, so neither a saved one nor what is typed goes to another
            if (s.editUrl) { const u = make("input", { type: "text", value: s.url, placeholder: "https://my-server.example/v1", ariaLabel: "Address", spellcheck: false }); u.onchange = async () => { const before = AI.keyOf(s), url = u.value.trim(); AI.setService(id, { url, ...(AI.keyOf({ ...s, url }) !== before && { on: false }) }); c.names = []; c.wrong = ""; c.turn = null; c.busy = false; c.place = s.key ? (await AI.findKey(AI.keyOf(AI.service(id)))).place : ""; draw() }; out.push(u); if (/^http:/.test(s.url) && !AI.isLocal(s)) out.push(make("p", { className: "bad" }, "This address starts with http://, so others on the network could read what you send.")) }
            let key; if (s.key && (!c.place || c.refused || c.changing)) { key = make("input", { type: "password", placeholder: s.optionalKey ? "Key, if the server wants one" : "Paste your key", ariaLabel: "Key for " + s.name }); key.onkeydown = e => { if (e.key === "Enter") connect(key.value.trim()) }; out.push(make("div", { className: "flow" }, key, s.keys && btn("external-link", "", () => win.Tabs.add(s.keys), { text: "Get a key" }))) }
            else if (s.key) out.push(make("div", { className: "flow" }, icon("lock", "ok"), make("span", { className: "dim" }, c.place === "keyring" ? "Saved in your system keyring." : PRIVATE ? "Kept only until you close this private window." : "Kept only until you close the browser, because no system keyring is running."), btn("", "", () => { c.changing = true; c.names = []; draw() }, { text: "Change key" })))
            if (!c.names.length && !c.missing) { const b = btn("", "", () => connect(key?.value.trim()), { text: c.busy ? "Connecting…" : "Connect", cls: "main" }); b.disabled = !!c.busy; out.push(b) }
            if (c.wrong) out.push(make("p", { className: "bad", role: "alert" }, c.wrong))
            if (c.names.length) { const m = make("select", { ariaLabel: "Model" }, !s.on && make("option", { value: "" }, "Choose a model to finish"), c.names.map(n => make("option", { value: n.name, selected: !!s.on && s.model === n.name }, n.name + (n.size ? `, ${(n.size / 1e9).toFixed(1)} GB` : "")))); m.onchange = () => m.value && use(m.value); out.push(make("div", { className: "flow" }, make("span", { className: "dim" }, "Model"), m)) }
            if (s.on && s.effort) { const e = make("select", { ariaLabel: "How hard it thinks" }, [["low", "Quick"], ["medium", "Balanced"], ["high", "Thorough, slower"]].map(([v, n]) => make("option", { value: v, selected: (s.effortLevel || "low") === v }, n))); e.onchange = () => AI.setService(id, { effortLevel: e.value }); out.push(make("div", { className: "flow" }, make("span", { className: "dim" }, "How hard it thinks"), e)) }
            if (s.on) out.push(make("div", { className: "flow" }, active ? btn("sparkles", "", () => win.Ask.show("ask"), { text: "Try it", cls: "main" }) : btn("", "", () => { Cfg.set("aiService", id); draw() }, { text: "Use this one", cls: "main" }), btn("", "", async () => { const had = c.place; if (s.key) await AI.saveKey(AI.keyOf(s), "", PRIVATE); AI.setService(id, { on: false }); cards[id] = { names: [] }; win.toast(s.name + " disconnected" + (had ? ", its key was deleted" : "")); drawRows() }, { text: "Disconnect", cls: "bad" })))
        }
        box.replaceChildren(head, ...out)
    }
    draw(); return box
}
async function bringPasswords(path) {
    const { Vault } = ChromeUtils.importESModule("chrome://traevl/content/vault.sys.mjs"); let n = null; try { n = await Vault.bring(await IOUtils.readUTF8(path)) } catch {}
    win.toast(!n ? "There are no passwords in that file. Export them as CSV." : (n.failed ? `${n.added} added, ${n.failed} couldn't be saved in the keyring` : `${n.added} added${n.had ? `, ${n.had} were already here` : ""}`) + ". Delete the file now, anyone can read it.")
}
const forgetTabs = () => { win.Session.closed.length = 0; win.Session.touch() }
/** Around the wheel the colour changes, towards the middle it fades to grey, the slider makes it lighter. The whole browser wears it while it is dragged. */
function wheel() {
    const M = ChromeUtils.importESModule("chrome://traevl/content/cfg.sys.mjs"), dot = make("i"), disc = make("div", { className: "disc", tabIndex: 0, role: "slider", ariaLabel: "Colour wheel. Left and right change the colour, up and down its strength." }, dot), shade = make("input", { type: "range", className: "shade", min: 15, max: 90, ariaLabel: "How light" }), code = make("input", { type: "text", ariaLabel: "Colour code", spellcheck: false, style: "width: 110px" })
    let h, s, l; const wear = c => { for (const w of [...Services.wm.getEnumerator("navigator:browser")]) w.wear0?.(c); put(c) }, now = () => M.fromHsl(h, s, l)
    const draw = c => { const L = l * 100; disc.style.background = `radial-gradient(closest-side, hsl(0 0% ${L}%), hsl(0 0% ${L}% / 0)), conic-gradient(from 90deg, ${[0, 60, 120, 180, 240, 300, 360].map(a => `hsl(${a} 100% ${L}%)`).join(", ")})`; dot.style.left = 50 + s * 50 * Math.cos(h * 2 * Math.PI) + "%"; dot.style.top = 50 + s * 50 * Math.sin(h * 2 * Math.PI) + "%"; dot.style.background = c; shade.value = L; if (document.activeElement !== code) code.value = c }
    const take = c => { [h, s, l] = M.hsl(c); draw(c) }, keep = () => Cfg.set("accent", now()), first = () => take(/^#[0-9a-f]{6}$/i.test(v().accent) ? v().accent : getComputedStyle(document.documentElement).getPropertyValue("--accent"))
    const at = e => { const r = disc.getBoundingClientRect(), x = (e.clientX - r.left) / r.width * 2 - 1, y = (e.clientY - r.top) / r.height * 2 - 1; h = (Math.atan2(y, x) / 2 / Math.PI + 1) % 1; s = Math.min(1, Math.hypot(x, y)); draw(now()); wear(now()) }
    disc.onpointerdown = e => { disc.setPointerCapture(e.pointerId); at(e); disc.onpointermove = at; disc.onpointerup = () => { disc.onpointermove = disc.onpointerup = null; keep() } }
    disc.onkeydown = e => { const t = { ArrowLeft: -1, ArrowRight: 1 }[e.key] ?? 0, m = { ArrowUp: 1, ArrowDown: -1 }[e.key] ?? 0; if (!t && !m) return; e.preventDefault(); h = (h + t / 72 + 1) % 1; s = Math.max(0, Math.min(1, s + m / 20)); draw(now()); keep() }
    shade.oninput = () => { l = shade.value / 100; draw(now()); wear(now()) }; shade.onchange = keep; code.onchange = () => { const c = code.value.trim().replace(/^#?/, "#").toLowerCase(); if (/^#[0-9a-f]{6}$/.test(c)) { take(c); keep() } else code.value = now() }
    const few = [["", "Teal"], ["#6ea8fe", "Blue"], ["#b197fc", "Violet"], ["#f783ac", "Pink"], ["#ff8787", "Red"], ["#8ce99a", "Green"], ["#a9b8b4", "Grey"]].map(([c, n]) => { const b = btn("", n, () => { Cfg.set("accent", c); first() }, { cls: "swatch" }); b.style.background = c || "#5fe0c0"; return b })
    first(); return make("div", { className: "wheel" }, disc, make("div", {}, make("span", { className: "flow" }, few), shade, make("span", { className: "flow" }, code)))
}
let filter = "", more = false
function row(r) {
    const type = r.type ?? "toggle"
    if (r.head) { const h = make("h2", {}, r.head); return r.about ? make("div", {}, h, make("p", { className: "dim" }, r.about)) : h }
    if (type === "more") return btn("chevron-down", "", () => { more = true; drawRows() }, { text: "More settings" })
    if (type === "note") { const p = kinds.note(r); p.className = "dim"; return p }
    const told = make("p", { hidden: !(filter && r.about) && !r.warn }, [filter && r.about, r.warn].filter(Boolean).join(" ")), i = r.about && !filter && btn("info-circle", r.about, () => { const on = i.classList.toggle("on"); told.textContent = [on && r.about, r.warn].filter(Boolean).join(" "); told.hidden = !told.textContent })
    return make("div", { className: "set" + (r.wide || type === "lines" ? " wide" : "") }, r.name && make("div", { className: "what" }, make("b", {}, r.name), i, told), kinds[type](r))
}
let page = "general"
/** The name of the page, and "Reset" once something on it was changed. */
function head() {
    const now = PAGES.find(p => p.id === page), own = now.rows.filter(r => r.key && JSON.stringify(v()[r.key]) !== JSON.stringify(Cfg.DEFAULTS[r.key])).map(r => r.key), keys = page === "keys" ? Object.keys(v().keys).length ? ["keys"] : [] : own
    return make("header", {}, make("h1", {}, filter ? "Results" : now.name), !filter && keys.length > 0 && btn("arrow-back-up", "Put the settings on this page back to normal", () => { const was = v(); Cfg.replace({ ...was, ...Object.fromEntries(keys.map(k => [k, Cfg.DEFAULTS[k]])) }); drawRows(); win.toast("These settings are back to normal", "Undo", () => { Cfg.replace({ ...v(), ...Object.fromEntries(keys.map(k => [k, was[k]])) }); drawRows() }) }, { text: "Reset", cls: "q" }))
}
function drawRows() {
    const box = $("rows"), now = PAGES.find(p => p.id === page), out = []; let list
    if (filter) { const w = plain(filter).split(/\s+/); list = PAGES.flatMap(p => { const hits = p.rows.filter(r => r.name && w.every(x => plain([r.name, r.words, r.about, p.name, ...(r.options ?? []).map(o => o[1])].join(" ")).includes(x))); return hits.length ? [{ head: p.name }, ...hits] : [] }) }
    else { const i = now.rows.findIndex(r => r.type === "more"); list = i < 0 ? now.rows : more ? now.rows.filter(r => r.type !== "more") : now.rows.slice(0, i + 1) }
    for (const r of list) if (!r.when || r.when()) out.push(row(r)); if (!out.length) out.push(make("p", { className: "dim" }, `No setting matches “${filter}”.`))
    box.replaceChildren(head(), ...out)
    for (const b of $("pagesList").querySelectorAll("button")) { const on = !filter && b.dataset.id === page; b.classList.toggle("on", on); on ? b.setAttribute("aria-current", "page") : b.removeAttribute("aria-current") }
}
Pages.settings = part => {
    if (PAGES.some(p => p.id === part)) { if (part !== page) more = false; page = part; filter = "" } document.title = "Settings"
    if (!$("pagesList")) {
        const s = make("input", { type: "search", placeholder: "Search settings", ariaLabel: "Search settings" }); s.oninput = () => { filter = s.value.trim(); drawRows(); scrollTo(0, 0) }
        document.body.className = "settings"; document.body.replaceChildren(make("nav", { id: "pagesList", ariaLabel: "Settings" }, s, PAGES.map(p => { const b = btn(p.icon, "", () => { s.value = filter = ""; location.hash = "settings/" + p.id; if (page === p.id) drawRows() }, { text: p.name, cls: "q" + (p.gap ? " gap" : "") }); b.dataset.id = p.id; b.title = p.name; return b })), make("section", { id: "rows" })); s.focus()
    } else $("pagesList").querySelector("input").value = filter
    drawRows(); scrollTo(0, 0)
}
const shape = new Set(["startWith", "search", "blocker", "spell", "remember", "shield", "tabs", "keepTabs", "font", "savePasswords", "aiService"]) // rows come or go with these
Cfg.on((changed, before) => { if (document.body.className !== "settings") return; $("rows").firstChild.replaceWith(head()); const own = document.activeElement?.closest?.(".set"), name = own?.querySelector("b")?.textContent; if (changed.some(k => shape.has(k)) || !own) setTimeout(() => { drawRows(); if (name) [...document.querySelectorAll(".set")].find(s => s.querySelector("b")?.textContent === name)?.querySelector("select, input, .switch, [aria-checked=true]")?.focus() }, 50) }, window) // an open drop-down has to close first
Pages.welcome = () => {
    document.title = "Welcome"; document.body.className = "welcome"; const done = part => { Cfg.set("welcomed", true); part ? location.hash = "settings/" + part : win.goHome0() }
    const choice = (name, about, is, run) => { const b = make("button", { className: "choice", type: "button", role: "radio" }, name, make("small", {}, about)); b.setAttribute("aria-checked", is); b.onclick = run; return b }
    document.body.replaceChildren(...[make("h1", {}, "Welcome"), make("p", { className: "dim" }, "A few quick choices. You can change all of them later in Settings."), make("h2", {}, "How should it look?"), themeRow(),
        make("h2", {}, "When you close the browser"), make("div", { role: "radiogroup" }, choice("Stay signed in", "Keeps cookies, history and tabs on this computer, like most browsers.", v().remember, () => { Cfg.set("remember", true); Pages.welcome() }), choice("Forget everything", "You sign in again each time. Nothing about the sites you visit stays on the disk.", !v().remember, () => { Cfg.set("remember", false); Pages.welcome() })),
        make("h2", {}, "Bring bookmarks and history (optional)"), bringRow(), make("h2", {}, "Passwords and AI (optional)"), make("div", { className: "flow" }, PAGES.some(p => p.id === "passwords") && btn("key", "", () => done("passwords"), { text: "Bring my passwords" }), PAGES.some(p => p.id === "ai") && btn("sparkles", "", () => done("ai"), { text: "Connect an AI" })), make("p", { style: "margin-top: 28px" }, btn("check", "", () => done(), { text: "Done", cls: "main" }))])
}
const route = () => { stop(); stop = () => {}; const [name, part] = location.hash.slice(1).split("/"); (Pages[name] ?? Pages.settings)(part) }
addEventListener("hashchange", route); route()
