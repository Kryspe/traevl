pragma Singleton
import QtQuick
import traevl

// Every setting, what it is unless the user changes it, and the look that follows from them.
Item {
    id: cfg

    readonly property bool priv: Qt.application.arguments.indexOf("--private") > 0

    readonly property var defaults: ({
        welcomed: false,
        startWith: "tabs", homeUrl: "", search: "duckduckgo", searchUrl: "",
        shortcuts: "yt https://www.youtube.com/results?search_query=%s\ngh https://github.com/search?q=%s\nw https://en.wikipedia.org/w/index.php?search=%s",
        spaces: [],
        confirmClose: false,
        homeSearch: true, homeBookmarks: true, homeRecent: true,

        theme: "dark", accent: "", corners: "soft", density: "normal", font: "Source Sans 3", fontSize: 100, motion: true, titleBar: "auto",

        tabs: "left", sidebar: true, sidebarWidth: 240, toolbarLabels: false, showNav: true, bookmarksBar: false,
        btnHome: true, btnBookmark: true, btnShield: true, btnDownloads: true, btnAi: true, btnZoom: true,
        closeButtons: "all", newTabNext: false,

        zoom: 100, zooms: {}, forceDark: false, images: true, javascript: true, autoplay: false, smoothScroll: true, swipe: "on", touchpad: Store.hasTouchpad(), pdf: true, popups: false, protectedVideo: false, language: "", spell: "auto", awake: "",

        remember: true, history: true, blockAds: true, cookieBars: false, filterLanguages: "", filterUrls: "", filterOwn: "", blockCookies: true, gpc: true, disguise: true, https: false, hideIp: true, canvas: true, dnsPrefetch: false,
        allowed: "", localPages: "", decided: ({}), sidebarTop: false, askNotifications: true, askCamera: true, askLocation: true, askClipboard: true, askScreen: true, plainRed: true,
        savePasswords: true, neverSave: "",

        downloadFolder: "", askWhere: false,

        aiService: "", services: {}, aiPage: true, aiChars: 0, aiExtra: "", aiPrompts: "Summarise this page\nWhat are the key points?\nExplain this simply" + (/^(en|C)/.test(Qt.locale().name) ? "" : `\nTranslate this page (${Qt.locale().nativeLanguageName})`),
        aiIgpu: false, aiEnter: true, aiWidth: 380, aiFont: 100,
        agent: true, agentPaused: false, agentEval: true, agentBlocked: "", agentAsk: "risky", agentModel: "claude-sonnet-5-6", agentEffort: "medium",

        keepTabs: 10, sleep: 120, freeze: true, freezeAfter: 15, isolate: true, shareProcesses: true, gpu: true, pace: "auto", batteryPace: "60", cacheMb: 200, flags: "",
        openAt: "", userAgent: "", devtools: "right", scripts: true, extensions: [], keys: {}
    })
    readonly property var first: load()    // what the browser started with
    property var v: first
    readonly property int pace: Math.min(...[v.pace, onBattery ? v.batteryPace : "screen"].map(p => Number(p) || 1000))    // pictures a second
    readonly property int watched: v.pace === "auto" ? 60 : 1000     // the same while the user does nothing
    property bool onBattery: Store.onBattery()
    onPaceChanged: Store.setPace(pace, watched)
    onWatchedChanged: Store.setPace(pace, watched)
    Component.onCompleted: Store.setPace(pace, watched)
    Timer {
        interval: 10000; repeat: true; triggeredOnStart: true
        running: cfg.v.batteryPace !== "screen" && Qt.application.state === Qt.ApplicationActive
        onTriggered: cfg.onBattery = Store.onBattery()
    }
    property bool needsRestart: false      // something was changed that the engine reads only when it starts

    readonly property var agentAsks: [{ value: "never", name: "Never" }, { value: "risky", name: "Before risky steps" }, { value: "sites", name: "Also on every new site" }]
    readonly property var agentModels: [{ value: "claude-haiku-5-5", name: "Haiku 5.5, quick" }, { value: "claude-sonnet-5-6", name: "Sonnet 5.6" }, { value: "claude-opus-5-6", name: "Opus 5.6, thorough" }]
    readonly property var searches: [
        { value: "duckduckgo", name: "DuckDuckGo", url: "https://duckduckgo.com/?q=%s" },
        { value: "brave", name: "Brave Search", url: "https://search.brave.com/search?q=%s" },
        { value: "startpage", name: "Startpage", url: "https://www.startpage.com/sp/search?query=%s" },
        { value: "ecosia", name: "Ecosia", url: "https://www.ecosia.org/search?q=%s" },
        { value: "google", name: "Google", url: "https://www.google.com/search?q=%s" },
        { value: "bing", name: "Bing", url: "https://www.bing.com/search?q=%s" },
        { value: "seznam", name: "Seznam", url: "https://search.seznam.cz/?q=%s" },
        { value: "wikipedia", name: "Wikipedia", url: "https://en.wikipedia.org/w/index.php?search=%s" },
        { value: "custom", name: "My own…", url: "" }
    ]
    readonly property var searchService: searches.find(s => s.value === v.search) ?? searches[0]
    readonly property string searchUrl: searchService.url || v.searchUrl || searches[0].url
    readonly property string searchName: searchService.url ? searchService.name : "your search service"

    // The AI services people can connect. `kind` is the language they speak, see src/ai.rs.
    readonly property var presets: [
        { id: "ollama", kind: "ollama", name: "Ollama", local: true, url: "http://127.0.0.1:11434", editUrl: true,
          about: "Free. Runs on this computer and starts by itself when you ask something." },
        { id: "lmstudio", kind: "openai", name: "LM Studio", local: true, url: "http://127.0.0.1:1234/v1", editUrl: true,
          about: "Free. Runs on this computer. Start its server in LM Studio first." },
        { id: "claude-code", kind: "claude-code", name: "Claude Code", needs: "claude", model: "claude-sonnet-5-6", effort: true, to: "Anthropic",
          about: "Uses the Claude Code you have installed and signed in to. No key needed." },
        { id: "anthropic", kind: "anthropic", name: "Anthropic API", key: true, effort: true, url: "https://api.anthropic.com", to: "Anthropic",
          model: "claude-sonnet-5-6", keys: "https://platform.claude.com/settings/keys", about: "Claude models, paid by use with your own key." },
        { id: "openai", kind: "openai", name: "OpenAI API", key: true, url: "https://api.openai.com/v1", to: "OpenAI",
          keys: "https://platform.openai.com/api-keys", about: "GPT models, paid by use with your own key." },
        { id: "gemini", kind: "openai", name: "Google Gemini", key: true, url: "https://generativelanguage.googleapis.com/v1beta/openai", to: "Google",
          keys: "https://aistudio.google.com/apikey", about: "Gemini models with your own key." },
        { id: "openrouter", kind: "openai", name: "OpenRouter", key: true, url: "https://openrouter.ai/api/v1", to: "OpenRouter",
          keys: "https://openrouter.ai/settings/keys", about: "One key for models of many companies." },
        { id: "mistral", kind: "openai", name: "Mistral", key: true, url: "https://api.mistral.ai/v1", to: "Mistral",
          keys: "https://console.mistral.ai/api-keys", about: "European models with your own key." },
        { id: "groq", kind: "openai", name: "Groq", key: true, url: "https://api.groq.com/openai/v1", to: "Groq",
          keys: "https://console.groq.com/keys", about: "Open models, answered very fast." },
        { id: "deepseek", kind: "openai", name: "DeepSeek", key: true, url: "https://api.deepseek.com/v1", to: "DeepSeek",
          keys: "https://platform.deepseek.com/api_keys", about: "DeepSeek models with your own key." },
        { id: "xai", kind: "openai", name: "xAI", key: true, url: "https://api.x.ai/v1", to: "xAI",
          keys: "https://console.x.ai", about: "Grok models with your own key." },
        { id: "custom", kind: "openai", name: "Another server", key: true, optionalKey: true, url: "", editUrl: true, to: "that server",
          about: "Anything that speaks the OpenAI format: llama.cpp, vLLM, LiteLLM, a company server…" }
    ]
    /// A preset with what the user chose for it.
    function service(id) {
        const preset = presets.find(p => p.id === id)
        return preset ? Object.assign({}, preset, v.services[id] ?? {}) : null
    }
    readonly property var connected: presets.filter(p => v.services[p.id]?.on).map(p => service(p.id))
    readonly property var ai: v.services[v.aiService]?.on ? service(v.aiService) : (connected[0] ?? null)
    readonly property string spellWith: v.spell === "auto" ? Store.languages() : v.spell
    /// On this computer, and not only by the look of its name: 127.example.com is somewhere else.
    function isLocal(s) { return /^((.*\.)?localhost|127(\.\d{1,3}){3}|\[::1\])$/i.test(s?.url?.match(/^https?:\/\/(?:[^/?#]*@)?(\[[^\]]*\]|[^/:?#]+)/i)?.[1] ?? "") }
    /// What the key of a service is saved under. Where the address can change, a key belongs to one server only.
    function keyOf(s) {
        if (!s.editUrl) return s.id
        const [, kind, host, port] = (s.url ?? "").toLowerCase().match(/^(https?):\/\/(?:[^/?#]*@)?(\[[^\]]*\]|[^/:?#]+)(?::(\d+))?/) ?? ["", "", "", ""]
        return s.id + " " + (host ? kind + "://" + host + (port && port !== (kind === "https" ? "443" : "80") ? ":" + port : "") : "")
    }
    function setService(id, change) {
        const services = Object.assign({}, v.services)
        services[id] = Object.assign({}, services[id] ?? {}, change)
        set("services", services)
    }
    function shortModel(name) { return (name ?? "").split("/").pop().replace(/^claude-(\w+)-(\d+)-(\d+)$/, (_, n, a, b) => n[0].toUpperCase() + n.slice(1) + " " + a + "." + b) }

    function load() {
        let saved = {}
        try { saved = JSON.parse(Store.read("settings.json") || "{}") } catch (e) {}
        for (const key of Object.keys(saved))   // a value of another type would break the interface
            if (!(key in defaults) || saved[key] === null || typeof saved[key] !== typeof defaults[key]) delete saved[key]
        if (priv) delete saved.decided   // a private window asks again
        return Object.assign({}, defaults, saved)
    }
    function set(key, value) {
        if (v[key] === value) return
        v = Object.assign({}, v, { [key]: value })
        save.restart()
    }
    function replace(all) { v = all; save.restart() }
    function flush() {
        save.stop()
        const changed = {}
        for (const key of Object.keys(defaults))
            if (JSON.stringify(v[key]) !== JSON.stringify(defaults[key])) changed[key] = v[key]
        return Store.write("settings.json", JSON.stringify(changed, null, 2))
    }
    Timer { id: save; interval: 400; onTriggered: cfg.flush() }

    // --- the look ---
    readonly property bool light: v.theme === "light" || (v.theme === "system" && Qt.styleHints.colorScheme === Qt.ColorScheme.Light)
    readonly property bool oled: v.theme === "oled"
    // with an accent of their own, people get lines and surfaces of that hue too
    property string trying: ""     // the colour being dragged in the wheel, not saved yet
    readonly property string accentCode: trying || v.accent
    readonly property bool tinted: /^#[0-9a-f]{6}$/i.test(accentCode)
    function tone(code) {
        const c = Qt.color(code), a = Qt.color(accentCode || code)
        return tinted ? Qt.hsla(Math.max(0, a.hslHue), c.hslSaturation * Math.min(1, a.hslSaturation / 0.6), c.hslLightness, 1) : c
    }
    readonly property color bg: light ? "#f4fbf9" : "#000000"
    readonly property color surface: tone(light ? "#e6f4f0" : oled ? "#000000" : "#071614")
    readonly property color surface2: tone(light ? "#d9ece7" : oled ? "#071614" : "#0d2421")
    readonly property color surface3: tone(light ? "#c9e2db" : oled ? "#0d2421" : "#143531")
    readonly property color text: light ? "#06211c" : "#e4fff8"
    readonly property color text2: tone(light ? "#27493f" : "#a9dccf")
    readonly property color text3: tone(light ? "#44665c" : "#74b3a5")
    readonly property color line: tone(light ? "#a5cbc1" : "#146a60")
    readonly property color lineSoft: tone(light ? "#cbe3dc" : "#0c3a36")
    readonly property color themeAccent: light ? "#086354" : "#5fe0c0"
    readonly property color accent: tinted ? readable(accentCode) : themeAccent
    readonly property color accentText: on(accent)
    readonly property color accentSoft: soft(accent)
    function on(c) { return contrast(c, "#00211a") > contrast(c, "#ffffff") ? "#00211a" : "#ffffff" }   // what can be read on it
    function soft(c) { return Qt.tint(bg, Qt.rgba(c.r, c.g, c.b, light ? 0.16 : 0.2)) }
    function contrast(one, other) {   // as WCAG counts it
        const part = x => x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4)
        const bright = code => { const c = Qt.color(code); return 0.2126 * part(c.r) + 0.7152 * part(c.g) + 0.0722 * part(c.b) + 0.05 }
        const a = bright(one), b = bright(other)
        return Math.max(a, b) / Math.min(a, b)
    }
    /// The chosen colour, lighter or darker only as far as words written in it need.
    function readable(code) {
        let c = Qt.color(code)
        const hue = Math.max(0, c.hslHue), strength = c.hslSaturation
        for (let l = c.hslLightness; l >= 0 && l <= 1 && Math.min(contrast(c, soft(c)), contrast(c, surface2)) < 4.5; l += light ? -0.01 : 0.01) c = Qt.hsla(hue, strength, l, 1)
        return c
    }
    readonly property color bad: light ? "#b3261e" : "#f07070"
    readonly property color ok: light ? "#0a6b45" : "#4fd09a"

    readonly property real scale: v.fontSize / 100
    readonly property string font: v.font
    readonly property int radius: v.corners === "square" ? 0 : v.corners === "round" ? 14 : 6
    readonly property int rowHeight: Math.round((v.density === "compact" ? 30 : v.density === "spacious" ? 44 : 36) * Math.max(1, scale))
    readonly property int gap: v.density === "compact" ? 4 : v.density === "spacious" ? 12 : 8
    readonly property int motion: v.motion ? 120 : 0
    function px(size) { return Math.round(size * scale) }

    readonly property var themes: [
        { value: "dark", name: "Dark", bg: "#000000", surface: "#0d2421", text: "#e4fff8" },
        { value: "oled", name: "Black", bg: "#000000", surface: "#000000", text: "#e4fff8" },
        { value: "light", name: "Light", bg: "#f4fbf9", surface: "#d9ece7", text: "#06211c" },
        { value: "system", name: "Same as system", bg: "#000000", surface: "#0d2421", text: "#e4fff8" }
    ]
    Binding {
        target: Qt.styleHints
        property: "colorScheme"   // sites see it too
        value: cfg.v.theme === "system" ? Qt.ColorScheme.Unknown : cfg.v.theme === "light" ? Qt.ColorScheme.Light : Qt.ColorScheme.Dark
    }
    FontLoader { source: "qrc:/qt/qml/traevl/assets/SourceSans3.ttf" }
    FontLoader { source: "qrc:/qt/qml/traevl/assets/icons.ttf" }
}
