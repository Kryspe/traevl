import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import QtWebEngine
import traevl

// Every setting is a row in `pages`. The search, "reset" and the page itself are all made from that one table.
Rectangle {
    id: set
    required property var win
    color: Cfg.bg
    property string filter: ""
    readonly property var fonts: [...Qt.fontFamilies(), ...Store.fonts().split("\n").map(f => f.trim())]
    readonly property bool named: width > 560   // room for words in the list of pages
    property string page: win.settingsPage || "general"
    Connections { target: set.win; function onSettingsPageChanged() { if (set.win.settingsPage) { set.page = set.win.settingsPage; search.clear() } } }
    Component.onDestruction: win.settingsPage = ""
    onPageChanged: { more = false; list.positionViewAtBeginning() }

    // `about` waits behind an i, `warn` is always there. What follows a "more" row is shown after a click on it.
    readonly property var pages: [
        { id: "general", name: "General", glyph: "home", rows: [
            { head: "Start" },
            { key: "startWith", type: "pick", name: "Open with", options: [{ value: "home", name: "New tab page" }, { value: "tabs", name: "Tabs from last time" }, { value: "page", name: "A page of my own" }] },
            { key: "homeUrl", type: "text", name: "My page", about: "Used for new tabs and the home button.", hint: "https://example.com", when: () => Cfg.v.startWith === "page" },
            { type: "default", name: "Default browser", about: "Links from other programs open here." },
            { head: "Search" },
            { key: "search", type: "pick", name: "Search with", about: "Used when you type words in the address field.", options: Cfg.searches },
            { key: "searchUrl", type: "text", name: "Address of my search", warn: "Write %s where the words go.", hint: "https://example.com/?q=%s", when: () => Cfg.v.search === "custom" },
            { key: "shortcuts", type: "lines", name: "Search shortcuts", words: "keyword bang youtube github wikipedia yt gh", about: "“yt lofi” in the address field searches YouTube. One on each line: a short word, then the address with %s where the words go." },
            { head: "Writing" },
            { type: "spell", name: "Check spelling in", words: "spelling spellcheck dictionary language grammar pravopis", about: "Words that aren't in the dictionary get a wavy line. Click one with the right button to correct it. The dictionaries of LibreOffice are downloaded once, and what you write never leaves this computer." },
            { head: "Files and bookmarks" },
            { key: "downloadFolder", type: "folder", name: "Save files to" },
            { key: "askWhere", name: "Ask where to save each file" },
            { type: "import", name: "Bring bookmarks and history from another browser", words: "import firefox librewolf chrome brave edge html", about: "Nothing changes there, and what you already have here stays. Passwords have their own import." },
            { type: "more" },
            { head: "New tab page" },
            { key: "homeSearch", name: "Search field" },
            { key: "homeBookmarks", name: "Bookmarks" },
            { key: "homeRecent", name: "Recently visited pages" }
        ] },
        { id: "look", name: "Appearance", glyph: "palette", rows: [
            { key: "theme", type: "themes", name: "Theme", words: "dark light black white night mode colour color" },
            { key: "accent", type: "accent", name: "Accent colour", words: "color wheel" },
            { key: "font", type: "pick", name: "Font", options: ["Source Sans 3", ...["Inter", "Inter Tight", "JetBrains Mono", "Noto Sans", "Cantarell", "Ubuntu", "DejaVu Sans", "Atkinson Hyperlegible", "OpenDyslexic"].filter(f => set.fonts.includes(f))].map(f => ({ value: f, name: f })), restart: f => f !== "Source Sans 3" && !Qt.fontFamilies().includes(f) },
            { key: "fontSize", type: "slider", name: "Text size", from: 80, to: 160, step: 5, unit: " %" },
            { key: "density", type: "pick", name: "Spacing", options: [{ value: "compact", name: "Compact" }, { value: "normal", name: "Normal" }, { value: "spacious", name: "Spacious" }] },
            { key: "corners", type: "pick", name: "Corners", options: [{ value: "square", name: "Square" }, { value: "soft", name: "Soft" }, { value: "round", name: "Round" }] },
            { key: "forceDark", name: "Make all sites dark", about: "Also sites that have no dark version. Some may look odd." },
            { type: "more" },
            { key: "motion", name: "Animations" },
            { key: "titleBar", type: "pick", name: "Title bar of the window", about: "Automatic hides it on desktops that tile windows, such as niri or Hyprland.", options: [{ value: "auto", name: "Automatic" }, { value: "on", name: "Show" }, { value: "off", name: "Hide" }] }
        ] },
        { id: "bars", name: "Tabs and toolbar", glyph: "layout-sidebar", rows: [
            { head: "Tabs" },
            { key: "tabs", type: "pick", name: "Where tabs are", options: [{ value: "left", name: "On the left" }, { value: "right", name: "On the right" }, { value: "top", name: "At the top" }] },
            { key: "closeButtons", type: "pick", name: "Close button", options: [{ value: "all", name: "On every tab" }, { value: "active", name: "On the open tab" }, { value: "hover", name: "Under the mouse" }] },
            { key: "newTabNext", name: "Open new tabs next to the current one" },
            { key: "confirmClose", name: "Ask before closing several tabs" },
            { head: "Bars" },
            { key: "sidebar", name: "Sidebar", when: () => Cfg.v.tabs !== "top" },
            { key: "sidebarTop", name: "Sidebar too", about: "Bookmarks, history, downloads and settings. They are in the menu as well.", when: () => Cfg.v.tabs === "top" },
            { key: "bookmarksBar", name: "Bookmarks bar" },
            { head: "Loaded tabs" },
            { type: "memory", name: "In use now", words: "memory ram", about: "The memory of the browser and all its tabs, without program files that other programs share. A paused tab shows at once but uses no processor. One that isn't loaded is grey and loads when you click it." },
            { key: "keepTabs", type: "pick", name: "Always keep loaded", words: "memory ram unload sleep", about: "They also load by themselves when the browser starts. More tabs need more memory.", options: [{ value: 1, name: "Only the open tab" }, ...[3, 5, 10, 20, 40].map(n => ({ value: n, name: `The last ${n} I used` })), { value: 100000, name: "All tabs" }], when: () => Cfg.v.freeze },
            { key: "sleep", type: "pick", name: "Unload the others after", words: "memory ram sleep free", about: "Counted from when you last looked at the tab. One with something typed in it stays loaded.", options: [{ value: 5, name: "5 minutes" }, { value: 15, name: "15 minutes" }, { value: 30, name: "30 minutes" }, { value: 120, name: "2 hours" }, { value: 480, name: "8 hours" }, { value: 1440, name: "A day" }, { value: 0, name: "Never" }], when: () => Cfg.v.freeze && Cfg.v.keepTabs < 100000 },
            { key: "freeze", name: "Pause tabs I'm not looking at", words: "freeze background", about: "After a quarter of an hour. They stay loaded but use no processor. Tabs that play sound keep going. Turn it off if a chat or a game has to run in the background, then no tab is unloaded either." },
            { key: "awake", type: "text", name: "Sites that never sleep", words: "memory pause freeze unload background chat", about: "For chats, music and mail that must go on in the background. A right click on a tab does the same.", hint: "discord.com mail.google.com", wide: true },
            { type: "more" },
            { key: "sidebarWidth", type: "slider", name: "Width of the sidebar", from: 170, to: 420, step: 10, unit: " px" },
            { key: "showNav", name: "Bookmarks, history, downloads and settings in the sidebar" },
            { head: "Buttons in the toolbar" },
            { key: "toolbarLabels", name: "Names next to the icons", about: "When the window is wide enough." },
            { key: "btnHome", name: "Home" },
            { key: "btnBookmark", name: "Bookmark star" },
            { key: "btnShield", name: "Ad blocking shield" },
            { key: "btnZoom", name: "Zoom, when it isn't normal" },
            { key: "btnDownloads", name: "Downloads" },
            { key: "btnAi", name: "Ask AI" }
        ] },
        { id: "privacy", name: "Privacy", glyph: "shield", gap: true, rows: [
            { head: "Ads and tracking" },
            { key: "blockAds", name: "Block ads and trackers", words: "ublock origin adblock youtube", about: "The filters of uBlock Origin, looked at for changes every day." },
            { type: "note", text: () => set.win.blocker.listed ? `${set.win.blocker.listed.toLocaleString(Qt.locale(), "f", 0)} rules, ${set.win.blocker.total} blocked since the start` : "The filters haven't been downloaded yet, so nothing is blocked. It is tried again at each start.", when: () => Cfg.v.blockAds },
            { key: "cookieBars", name: "Hide cookie questions", words: "banner consent gdpr", about: "Nothing is agreed to, the bar is only put away. On a few sites something may stop working.", when: () => Cfg.v.blockAds },
            { key: "blockCookies", name: "Block cookies of other sites", about: "Stops companies from following you between sites. A few sign-in windows may need it off." },
            { key: "disguise", name: "Make this computer harder to recognise", words: "fingerprint fingerprinting canvas webgl audio fonts tracking", about: "Sites see only common fonts, a general graphics card and slightly changed pictures and sound. Not on sites where nothing is blocked.", restart: true },
            { key: "isolate", name: "Keep sites apart", words: "site isolation process security", about: "Ads and videos of other sites inside a page get a process of their own, so they can't get at the page. Uses a little more memory.", restart: true },
            { key: "https", name: "Open only encrypted pages", words: "https secure", about: "Asks every site for an encrypted connection. The few that have none won't open. Devices at home are left alone." },
            { key: "allowed", type: "text", name: "Sites where nothing is blocked", hint: "example.com another.org", wide: true },
            { key: "localPages", type: "text", name: "Pages on this computer that may read other files", words: "local file html folder", about: "Each was allowed when it wanted the styles and pictures beside it.", wide: true, when: () => Cfg.v.localPages !== "" },
            { head: "What stays on this computer" },
            { key: "remember", name: "Stay signed in after closing", about: "When off, cookies, history and tabs are forgotten.", restart: true },
            { key: "history", name: "Remember history", when: () => Cfg.v.remember },
            { type: "clear", name: "Delete browsing data", words: "sign out log out cookies sign-ins history downloads cache clear forget" },
            { type: "more" },
            { head: "Sites may ask to use", about: "When off, they are refused without asking." },
            { key: "askCamera", name: "Camera and microphone" },
            { key: "askLocation", name: "Location" },
            { key: "askNotifications", name: "Notifications" },
            { key: "askClipboard", name: "Clipboard" },
            { key: "askScreen", name: "Screen sharing" },
            { type: "permissions", name: "Sites you have decided about" },
            { head: "Filters", when: () => Cfg.v.blockAds },
            { key: "filterLanguages", type: "text", name: "Also block ads on sites in", words: "czech german regional", about: "Two-letter language codes. Empty means the language of your system.", hint: "cs de", when: () => Cfg.v.blockAds },
            { key: "filterOwn", type: "lines", name: "My own filters", words: "ublock rules", about: "One on each line, written as in uBlock Origin. For example: example.com##.newsletter", when: () => Cfg.v.blockAds },
            { key: "filterUrls", type: "lines", name: "More filter lists", words: "ublock subscribe", about: "Addresses of lists, one on each line.", when: () => Cfg.v.blockAds },
            { head: "Fine tuning" },
            { key: "gpc", name: "Tell sites not to sell my data", about: "Sends Global Privacy Control." },
            { key: "hideIp", name: "Hide my local address in video calls" },
            { key: "canvas", name: "Let sites read back pictures they draw", about: "Turning it off makes you harder to recognise, but breaks some editors and maps." },
            { key: "dnsPrefetch", name: "Look up links before I click them", about: "A little faster, tells your internet provider more." }
        ] },
        { id: "passwords", name: "Passwords", glyph: "key", rows: [
            { head: "In this browser", about: "Click the field for the user name or password and choose a login, or use the key in the address field. Nothing is filled in by itself. Passwords are kept in your system keyring, not in a file." },
            { key: "savePasswords", name: "Offer to save passwords", words: "login manager remember", about: "Asks after you sign in to a site. Never in private windows." },
            { type: "passwords", name: "Saved passwords", words: "login manager import csv keyring show copy remove" },
            { key: "neverSave", type: "text", name: "Sites where it never asks", hint: "example.com another.org", wide: true, when: () => Cfg.v.savePasswords },
            { head: "Dashlane", about: "Your Dashlane logins and one-time codes can be filled in too. They are only read: new passwords are saved in the keyring." },
            { type: "dashlane", name: "Connection", words: "dashlane dcli password manager login" }
        ] },
        { id: "ai", name: "Ask AI", glyph: "sparkles", rows: [
            { head: "Your AI", about: "Connect one or several and switch between them in the Ask AI panel. Keys are stored in your system keyring, not in a file." },
            ...services.filter(p => p.near),
            { head: "Asking" },
            { key: "aiPage", name: "Let the AI read the page you ask about", about: "Only when you ask, never on its own." },
            { key: "aiExtra", type: "text", name: "Always tell it this", hint: "For example: explain things as if I were 15", wide: true },
            { key: "aiPrompts", type: "lines", name: "Quick questions", about: "One on each line. They are buttons in the Ask AI panel." },
            { type: "more" },
            ...services.filter(p => !p.near),
            { head: "Fine tuning" },
            { key: "aiChars", type: "pick", name: "How much of a long page it reads", about: "More costs more with a paid service and is slower on this computer.", options: [{ value: 0, name: "Automatic" }, { value: 6000, name: "Beginning, about 2 pages" }, { value: 20000, name: "About 7 pages" }, { value: 60000, name: "About 20 pages" }, { value: 200000, name: "About 65 pages" }] },
            { key: "aiFont", type: "slider", name: "Text size of answers", from: 80, to: 160, step: 5, unit: " %" },
            { key: "aiEnter", name: "Enter sends the question", about: "When off, Ctrl+Enter sends it and Enter starts a new line." },
            { key: "aiIgpu", name: "Ollama: use the graphics chip in the processor", about: "Faster on newer laptops. Ollama leaves it off because some chips are unstable. Applies when the browser starts Ollama itself." }
        ] },
        { id: "sites", name: "Websites", glyph: "world", rows: [
            { key: "zoom", type: "slider", name: "Zoom", words: "page size", from: 50, to: 200, step: 5, unit: " %" },
            { key: "language", type: "text", name: "Languages for sites", words: "translate interface", about: "In order of preference. Empty means the language of the system. The browser itself is only in English for now.", hint: "cs-CZ,cs,en", restart: true },
            { key: "autoplay", name: "Videos may start with sound before you click", words: "autoplay play by themselves", restart: true },
            { key: "popups", name: "Pop-up windows" },
            { key: "protectedVideo", name: "Protected video", words: "drm widevine netflix spotify disney hbo max", about: "For Netflix, Spotify and other paid services. This downloads Widevine (22 MB), a closed program by Google, and keeps it up to date. It plays after a restart. Some services still refuse browsers they don't know.", when: () => Store.videoPossible() && !Cfg.priv },
            { key: "pdf", name: "Open PDF files in the browser", about: "When off, they are downloaded." },
            { type: "more" },
            { key: "smoothScroll", name: "Smooth scrolling", words: "touchpad glide momentum inertia kinetic wheel" },
            { key: "swipe", type: "pick", name: "Swipe sideways with two fingers", words: "touchpad gesture history", options: [{ value: "on", name: "Back and forward" }, { value: "flipped", name: "The other way round" }, { value: "off", name: "Off" }], when: () => Cfg.first.touchpad || Cfg.v.touchpad },
            { key: "plainRed", name: "Red address on unencrypted pages" },
            { key: "images", name: "Load images" },
            { key: "javascript", name: "JavaScript", warn: "Most sites don't work without it." }
        ] },
        { id: "extend", name: "Extensions and agents", glyph: "puzzle", rows: [
            { head: "AI agents", about: "Claude Code and others can work in this browser through browser-mcp, signed in where you are. Each job has its own tabs in the background. An agent sees one of yours only when you give it, with a right click on the tab. Never in private windows." },
            { key: "agent", name: "Let an agent use this browser", words: "mcp browser-mcp claude automation control connect" },
            { type: "note", when: () => Cfg.v.agent, text: () => Cfg.priv ? "Not in this private window." : set.win.agent?.explained ?? "" },
            { key: "agentAsk", type: "pick", name: "An agent asks me", words: "permission allow confirm autonomous", options: Cfg.agentAsks, when: () => Cfg.v.agent, warn: "With Never it also orders, sends and deletes on its own, and a dishonest page could talk it into that.",
              about: "Risky steps are paying, sending, publishing, deleting, signing in, giving access, handing over a file and running code." },
            { key: "agentModel", type: "pick", name: "Model for jobs given here", words: "sonnet opus haiku claude", about: "Jobs from the Agents panel are done by the Claude Code on this computer, with your account there. It gets this browser and nothing else: no files and no commands.", options: Cfg.agentModels, when: () => Cfg.v.agent },
            { key: "agentEffort", type: "pick", name: "How hard it thinks", words: "effort", options: [{ value: "low", name: "Little, quickest" }, { value: "medium", name: "Normal" }, { value: "high", name: "A lot, slower" }], when: () => Cfg.v.agent },
            { key: "agentBlocked", type: "text", name: "Sites an agent must never see", words: "blocked mcp", about: "They are left out of its lists too, with everything under them. The blocked sites from browser-mcp's own list always count.", hint: "bank.com mail.example.com", wide: true, when: () => Cfg.v.agent },
            { key: "agentEval", name: "Let an agent run its own code on pages", words: "eval javascript mcp", about: "Handy for developers. Code can read everything on a page, also a password that is filled in.", when: () => Cfg.v.agent },
            { head: "Chrome extensions", about: "Extensions you add load by themselves at every start. The engine supports only a part of what they can do, so many won't work." },
            { type: "extensions", name: "Unpacked extensions", warn: "Only add ones you trust: they can read the pages you visit." },
            { head: "Your own scripts and styles", about: "Put a .js or .css file in the folder and it runs on pages. Lines such as // @match https://example.com/* say on which ones, as in Tampermonkey." },
            { key: "scripts", name: "Run my scripts and styles" },
            { type: "scripts", name: "Scripts folder" }
        ] },
        { id: "keys", name: "Shortcuts", glyph: "keyboard", gap: true, rows: [
            { type: "note", text: () => "Click a shortcut, then press the new keys. Ctrl+1 to Ctrl+8 open that tab, Ctrl+9 the last one." },
            ...win.actions.map(a => ({ type: "shortcut", name: a.name, action: a.id }))
        ] },
        { id: "advanced", name: "Advanced", glyph: "adjustments", rows: [
            { head: "Engine" },
            { key: "shareProcesses", name: "Tabs of one site share a process", about: "Uses less memory. If one crashes, the others of that site go too.", restart: true },
            { key: "pace", type: "pick", name: "Pictures a second", words: "fps hz refresh rate smooth fast 144 240 battery power", about: "Fewer keep the computer cooler while things move. Automatic draws as many as the screen shows while you scroll, point or type, and 60 when you only watch.", options: [{ value: "auto", name: "Automatic" }, { value: "screen", name: "As many as the screen shows" }, { value: "120", name: "120" }, { value: "60", name: "60" }] },
            { key: "batteryPace", type: "pick", name: "On battery", words: "fps hz power laptop energy pictures a second", options: [{ value: "screen", name: "No change" }, { value: "120", name: "At most 120" }, { value: "60", name: "At most 60" }] },
            { key: "gpu", name: "Use the graphics card", about: "Turn it off if pages flicker or stay blank.", restart: true },
            { key: "cacheMb", type: "slider", name: "Size of the cache", words: "saved parts of sites disk space", from: 50, to: 1000, step: 50, unit: " MB", restart: true },
            { head: "For developers" },
            { key: "devtools", type: "pick", name: "Developer tools open", options: [{ value: "right", name: "At the right" }, { value: "bottom", name: "At the bottom" }] },
            { type: "folderlink", name: "Settings file", about: "All settings are in one readable file, so you can copy or back it up." },
            { key: "userAgent", type: "text", name: "User agent", about: "How the browser introduces itself. Empty means the normal one.", hint: () => set.win.plainAgent, wide: true },
            { key: "flags", type: "text", name: "Chromium flags", warn: "A wrong one can stop the browser from starting.", hint: "--force-webrtc-ip-handling-policy=…", wide: true, restart: true }
        ] },
        { id: "about", name: "Help and about", glyph: "info-circle", rows: [
            { type: "about", name: "Version" },
            { head: "Page looks broken?" },
            { type: "note", text: () => "Click the shield in the toolbar and turn blocking off for that site." },
            { head: "A video doesn't play?" },
            { type: "note", text: () => "Netflix, Spotify and similar services need Protected video, in Websites." },
            { type: "credits", name: "Made with" }
        ] }
    ]
    // the best known services and the ones in use come first; decided once, or the list would jump
    readonly property var services: Cfg.presets.map(p => ({ type: "service", name: p.name, about: p.about, service: p.id,
        near: ["ollama", "claude-code", "anthropic", "openai", "gemini"].includes(p.id) || !!Cfg.first.services[p.id]?.on }))
    property bool more: false
    readonly property int end: { const i = filter || more ? -1 : shown.findIndex(r => r.type === "more"); return i < 0 ? 9999 : i }   // the last row on show
    readonly property var shown: {
        // must not depend on the settings themselves: every change would build the list again
        if (!filter) return pages.find(p => p.id === page).rows
        const words = filter.split(/\s+/), out = []
        for (const p of pages) {
            const hits = p.rows.filter(r => r.name && words.every(w => (r.name + " " + (r.words ?? "") + " " + (r.about ?? "") + " " + p.name + " " + (r.options ?? []).map(o => o.name).join(" ")).toLowerCase().includes(w)))
            if (hits.length) out.push({ head: p.name }, ...hits)
        }
        return out
    }
    function reset() {
        const next = Object.assign({}, Cfg.v)
        // connected AI services stay: they are disconnected one by one
        for (const r of pages.find(p => p.id === page).rows) if (r.key) next[r.key] = Cfg.defaults[r.key]
        if (page === "keys") next.keys = {}
        win.resetTo(next)
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        ColumnLayout {
            Layout.fillWidth: false
            Layout.preferredWidth: set.width > 720 ? 230 : set.named ? 180 : 44
            Layout.fillHeight: true
            Layout.margins: 14
            spacing: 2
            Field { id: search; visible: set.named; Layout.fillWidth: true; Layout.bottomMargin: 10; placeholderText: "Search settings"; onTextChanged: { set.filter = text.toLowerCase().trim(); list.positionViewAtBeginning() } Component.onCompleted: forceActiveFocus() }
            Repeater {
                model: set.pages.map(p => ({ id: p.id, name: p.name, glyph: p.glyph, gap: !!p.gap }))
                AbstractButton {
                    id: nav
                    required property var modelData
                    readonly property bool on: set.page === modelData.id && !set.filter
                    Layout.fillWidth: true
                    Layout.topMargin: modelData.gap ? 16 : 0
                    implicitHeight: Cfg.rowHeight + 2
                    Accessible.name: modelData.name
                    Accessible.role: Accessible.PageTab
                    onClicked: { search.clear(); set.page = modelData.id }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    Tip { visible: nav.hovered && !set.named; text: nav.modelData.name }
                    background: Rectangle { radius: Cfg.radius; color: nav.on ? Cfg.accentSoft : nav.hovered ? Cfg.surface2 : "transparent"; border.width: nav.visualFocus ? 2 : 0; border.color: Cfg.text }
                    leftPadding: 10
                    contentItem: RowLayout {
                        spacing: 11
                        Icon { name: nav.modelData.glyph; color: nav.on ? Cfg.accent : Cfg.text2 }
                        Txt { visible: set.named; text: nav.modelData.name; color: nav.on ? Cfg.accent : Cfg.text; font.weight: 500; Layout.fillWidth: true }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
        Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Cfg.lineSoft }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 20
                Layout.bottomMargin: 6
                Txt { text: set.filter ? "Results" : set.pages.find(p => p.id === set.page).name; size: 24; font.weight: 700; Layout.fillWidth: true }
                Btn { visible: !set.filter && set.shown.some(r => r.key || r.action); quiet: true; glyph: "arrow-back-up"; text: "Reset"; hint: "Put the settings on this page back to normal"; onClicked: set.reset() }
                Btn { quiet: true; glyph: "x"; hint: "Close settings (Esc)"; onClicked: set.win.place = "" }
            }
            Txt { visible: Cfg.priv; Layout.fillWidth: true; Layout.leftMargin: 20; Layout.bottomMargin: 6; color: Cfg.text2; text: "This is a private window: what you change here lasts until you close it." }
            Rectangle {
                visible: Cfg.needsRestart
                Layout.fillWidth: true
                Layout.leftMargin: 20; Layout.rightMargin: 20
                Layout.preferredHeight: Cfg.rowHeight + 16
                radius: Cfg.radius
                color: Cfg.accentSoft
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                    Txt { text: "One of the changes needs a restart. Your tabs " + (Cfg.v.remember ? "come back." : "won't come back."); Layout.fillWidth: true }
                    Btn { main: true; text: "Restart now"; onClicked: set.win.restart() }
                }
            }
            Txt { visible: set.filter && !set.shown.length; text: `No setting matches “${set.filter}”.`; color: Cfg.text2; Layout.margins: 20 }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 20
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 3000
                model: set.shown
                ScrollBar.vertical: Bar {}
                footer: Item { height: 40 }
                delegate: SettingRow { width: Math.min(list.width - 20, 760); win: set.win; page: set }
            }
        }
    }
}
