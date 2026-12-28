import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtWebEngine
import traevl

// Signing in: the list of logins under a field, and the bar that asks whether to save a new password.
// src/logins.js watches the page, src/vault.rs has the passwords.
Rectangle {
    id: logins
    required property var win
    required property Item anchor      // where the list opens when it was asked for with a button or keys
    property var questions: []         // {host, user, update, ticket}: passwords that could be saved, one after another
    readonly property var question: questions[0] ?? null
    property var names: ({})           // by ticket: user names that were typed into a question, which another one may cover for a while
    onQuestionChanged: name.text = names[question?.ticket] ?? question?.user ?? ""
    property var asked: null           // the chosen login while its password is on the way
    property var spot: null            // the field on the page, as the page part described it
    property string wanted: ""         // the list ("field" or "keys") that shows if Dashlane finds something
    property bool told: false
    property string near: ""           // the address of a page with a sign-in form: its Dashlane logins are kept ready
    property var later: null           // {login, origin, until}: chosen on a page that asks for the password on the next one
    readonly property string nonce: Vault.nonce() + " "
    readonly property string address: win.view?.address ?? ""
    // empty where logins must not be used: others could read or change the page
    readonly property string host: win.distrusted ? "" : Vault.host(address)
    readonly property var here: { Vault.version; return host ? JSON.parse(Vault.find(address)) : [] }
    readonly property bool listing: menu.opened

    property double filled: 0          // when one click filled in the only login
    Timer { interval: 400; running: !!logins.asked?.login.dashlane; onTriggered: logins.win.say("Asking Dashlane…") }

    onHostChanged: if (host) Vault.load()
    onAddressChanged: { wanted = ""; asked = null; near = ""; menu.close() }
    onHereChanged: { warm(); if (menu.opened && spot?.kind !== "new" || wanted) show(wanted || (menu.focus ? "keys" : "field")) }
    Timer { id: cooling; interval: 600000; onTriggered: Vault.forget() }
    function warm() { if (near && near === address && here.some(l => l.dashlane)) { Vault.prepare(address); if (!cooling.running) cooling.start() } }
    Connections { target: logins.win; function onPlaceChanged() { menu.close() } }

    function mayAsk(name) { return Cfg.v.savePasswords && !Cfg.priv && !!name && !win.risky.includes(name) && !Cfg.v.neverSave.split(/\s+/).includes(name) }
    function script() {
        const script = win.builtIn("logins", Vault.script(!Cfg.priv), WebEngineScript.ApplicationWorld)
        script.runsOnSubFrames = false
        return script
    }

    /// Every console message of a page comes here. Ours start with a word that pages can't know, and must not go anywhere else.
    function hear(page, message) {
        if (!message.startsWith(nonce)) return false
        react(page, JSON.parse(message.slice(nonce.length)))
        return true
    }
    function react(page, news) {
        if (news.what === "zoom") { if (page === win.view) win.zoom(news.by); return }
        if (news.what === "login") { take(page); return }
        if (page !== win.view || !page.visible || !host) return
        if (news.what === "away") { wanted = ""; if (!menu.focus) menu.close(); return }
        if (menu.opened && !menu.focus) switch (news.what) {   // the page keeps the keyboard while the list is under a field
            case "ArrowDown": menu.contentItem.move(1); return
            case "ArrowUp": menu.contentItem.move(-1); return
            case "Enter": menu.contentItem.currentItem?.run(); return
            case "Escape": menu.close(); return
        }
        if (news.kind === "login" || news.kind === "code") { near = address; warm() }    // before the names are asked for again, which takes longer
        if (news.kind !== "new") Vault.askDashlane(false)
        if (news.asks && news.kind === "login" && later?.origin === Vault.origin(address) && Date.now() < later.until) { choose(later.login, false); return }
        if (news.what === "open" && Date.now() - filled > 600) { spot = news; show("field") }
    }
    function take(page) {
        const address = page.url.toString(), may = mayAsk(Vault.host(address))
        page.mainFrame.runJavaScript("globalThis.logins?.take()", WebEngineScript.ApplicationWorld, typed => {
            if (!typed || !may) return
            if (Vault.keyring !== "missing") offers = [...offers, Vault.offer(address, typed.user, typed.password, false)]
            else if (!told) { told = true; win.news("Passwords can't be saved, because no system keyring is running", "Why", () => win.settings("passwords")) }
        })
    }

    /// The only login there is, unless it was made for another part of the site: those can belong to somebody else.
    function only(field) {
        const l = here[0], whole = name => bare(name).split(".").length === 2     // two of them only meet here when a company has both
        const bare = name => name.replace(/^(www|accounts?|login|signin|auth|sso|id)\./, "")
        return field?.kind === "login" && field.empty && here.length === 1 && Vault.dashlane !== "asking" && (l.host === host || bare(host) === bare(l.host) || host.endsWith("." + bare(l.host)) || whole(host) && whole(l.host)) ? l : null
    }
    function show(how) {
        const field = how === "field" ? spot : null, code = field?.kind === "code", rows = [], sure = only(field)
        if (!host) { win.say("Logins are only filled in on encrypted pages"); return }
        if (sure) { wanted = ""; menu.close(); if (asked?.login.id !== sure.id) choose(sure, false, true); return }
        if (!field) Vault.askDashlane(false)
        // whoever clicks twice shouldn't hit what has just appeared under the mouse
        const careful = run => () => Date.now() - menu.since < 350 ? menu.open() : run()
        if (field?.kind === "new") {
            const text = Vault.strong(field.longest > 0 ? field.longest : 20)
            if (mayAsk(host) && Vault.keyring === "ready") rows.push({ name: "Use a strong password", glyph: "key", keys: text, run: careful(() => useStrong(text)) })
        } else for (const l of here) if (!code || l.code)
            rows.push({ name: l.user || l.title || "No user name", glyph: code ? "clock" : "key", keys: [l.host !== host ? l.host : "", l.dashlane ? "Dashlane" : ""].filter(Boolean).join(" · "), run: careful(() => choose(l, code)) })
        const waits = !rows.length && !!field && field.kind !== "new", state = Vault.dashlane
        if (waits && state === "asking") rows.push({ name: "Asking Dashlane…", glyph: "clock", off: true })
        else if (waits && /^(locked|failed)$/.test(state))
            rows.push({ name: state === "failed" ? "Dashlane didn't answer" : "Dashlane is locked", glyph: "lock", keys: "What to do", run: careful(() => win.settings("passwords")) })
        wanted = rows.length && !(waits && state === "asking") ? "" : how
        if (!rows.length) {
            menu.close()
            if (field) return
            if (Vault.dashlane === "asking") { win.say("Asking Dashlane…"); return }
            wanted = ""
            win.say("There is no login for " + host, "Passwords", () => win.settings("passwords"))
            return
        }
        if (!field) rows.push(null, { name: "Manage passwords", glyph: "settings", run: () => win.settings("passwords") })
        menu.rows = rows
        menu.focus = !field     // under a field people go on typing on the page
        menu.since = Date.now()
        const zoom = win.view.zoomFactor, tall = rows.length * Cfg.rowHeight + 12
        const at = field ? win.view.mapToItem(null, field.x * zoom, (field.y + field.height) * zoom + 4) : anchor.mapToItem(null, anchor.width - menu.width, anchor.height + 4)
        menu.x = at.x
        menu.y = field && at.y + Math.min(tall, menu.tallest) > win.height ? at.y - field.height * zoom - 8 - Math.min(tall, menu.tallest) : at.y
        menu.open()
        if (field) menu.contentItem.currentIndex = -1   // new rows would choose the first
        menu.page = field ? win.view : null
        menu.tell(true)
    }
    function choose(login, code, unasked) { later = null; asked = { ticket: Vault.secret(login.id, code), login, code, unasked: !!unasked, origin: Vault.origin(address) } }
    property var making: []            // {host, ticket}: passwords that were just made, until the keyring has answered. The page has to fill them in for a ticket
    Timer { interval: 100000; running: logins.making.some(m => !m.ticket); onTriggered: logins.making = logins.making.filter(m => m.ticket) }     // it went away in the middle
    function useStrong(text) {
        const page = address, host = Vault.host(page), n = Math.random()
        making = [...making, { host, n, ticket: 0 }]
        fill({ origin: Vault.origin(page), fresh: text }, done => {   // saved at once, so it can't get lost
            const ticket = done ? Vault.offer(page, done.user, text, true) : 0
            making = [...making.filter(m => m.n !== n), ...(ticket ? [{ host, n, ticket }] : [])]
            offers = [...offers, ticket]
        })
    }
    function fill(given, then) {
        const view = win.view
        view.forceActiveFocus()
        view.mainFrame.runJavaScript(`globalThis.logins?.fill(${JSON.stringify(given)})`, WebEngineScript.ApplicationWorld, done => { then?.(done); if (!done) win.say("There is no sign-in form to fill in") })
    }
    // Vault answers all windows, so each remembers the numbers of what it asked for
    property var offers: []            // passwords that a page of this window has given
    property var importing: []         // files, one after another
    function bring(path) { if (!Cfg.priv) importing = [...importing, Vault.importFile(path)] }
    property var saving: []            // the keyring hasn't answered yet, perhaps it waits to be unlocked
    function answer(save) {
        if (save) saving = [...saving, Vault.keep(question.ticket, question.update ? question.user : name.text)].filter(Boolean)
        else Vault.discard(question.ticket)
        questions = questions.filter(q => Vault.waits(q.ticket))
    }

    Connections {
        target: Vault
        function onGiven(ticket, secret) {
            const a = logins.asked
            if (ticket !== a?.ticket) return
            logins.asked = null
            if (a.unasked) logins.filled = Date.now()
            if (!secret) logins.win.say(a.login.dashlane ? "Dashlane didn't give it. Is it unlocked?" : "The keyring didn't give the password")
            else logins.fill(a.code ? { origin: a.origin, code: secret } : { origin: a.origin, unasked: a.unasked, user: a.login.user.replace(/ \(not saved yet \d+\)$/, ""), password: secret },
                done => { if (done?.half) logins.later = { login: a.login, origin: a.origin, until: Date.now() + 120000 } })
        }
        function onOffered(host, user, update, ticket, made) {   // perhaps there is nothing to save, or something waits no more
            logins.making = logins.making.filter(m => m.ticket !== ticket)
            const others = logins.questions.filter(q => Vault.waits(q.ticket) && q.ticket !== ticket)
            const fresh = logins.offers.includes(ticket) && Vault.waits(ticket) ? [{ host, user, update, ticket, made }] : [], typing = name.activeFocus && others[0] === logins.question ? 1 : 0
            logins.questions = [...others.slice(0, typing), ...fresh, ...others.slice(typing)]     // what they have just done comes first, but not under their hands
        }
        function onImported(ticket, added, had, failed) {
            if (!logins.importing.includes(ticket)) return
            logins.importing = logins.importing.filter(t => t !== ticket)
            logins.win.news(added < 0 ? "There are no passwords in that file. Export them as CSV." : failed ? `${added} added, ${failed} couldn't be saved in the keyring`
                : `${added} added` + (had ? `, ${had} were already here` : "") + ". Delete the file now, anyone can read it.")
        }
        function onKept(ticket, ok) { logins.questions = logins.questions.filter(q => Vault.waits(q.ticket)); if (!logins.saving.includes(ticket)) return; logins.saving = logins.saving.filter(t => t !== ticket); logins.win.news(ok ? "Password saved" : "The keyring refused, so the password isn't saved") }
    }

    Pop {
        id: menu
        property double since: 0
        property WebTab page: null     // the one that sends us keys
        // without a callback Qt takes the world for one, and runs it in the page's own
        function tell(on) { page?.mainFrame.runJavaScript(`globalThis.logins?.list(${on})`, WebEngineScript.ApplicationWorld, () => {}) }
        readonly property int tallest: 8 * Cfg.rowHeight + 12
        parent: Overlay.overlay
        width: 360
        height: Math.min(implicitHeight, tallest)
        onOpened: if (focus) Qt.callLater(() => contentItem.currentIndex = 0)
        onClosed: { tell(false); if (focus && !logins.win.place) logins.win.view.forceActiveFocus() }
    }

    visible: !!question
    implicitHeight: bar.implicitHeight + 16
    color: Cfg.accentSoft
    GridLayout {
        id: bar
        readonly property bool slim: logins.width < 760   // the buttons get a line of their own
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
        columns: slim ? 1 : 2
        columnSpacing: 10
        RowLayout {
            spacing: 10
            Icon { name: "key"; color: Cfg.accent }
            Txt { text: !logins.question ? "" : logins.question.made ? `Keep the password made for ${logins.question.host}?` : `${logins.question.update ? "Update" : "Save"} the password for ${logins.question.host}?`; Layout.fillWidth: true; elide: Text.ElideMiddle }
        }
        RowLayout {
            spacing: bar.slim ? 6 : 10
            Layout.fillWidth: bar.slim
            Field { id: name; visible: !(logins.question?.update ?? true); placeholderText: "User name"; Layout.fillWidth: bar.slim; Layout.minimumWidth: 80; Layout.preferredWidth: 210; onTextEdited: logins.names[logins.question.ticket] = text; onAccepted: logins.answer(true) }
            Txt { visible: !name.visible; text: logins.question?.user ?? ""; color: Cfg.text2; Layout.fillWidth: bar.slim; Layout.maximumWidth: 210 }
            Btn { visible: !(logins.question?.made ?? false); text: "Never here"; onClicked: { Cfg.set("neverSave", (Cfg.v.neverSave + " " + logins.question.host).trim()); logins.answer(false) } }
            Btn { text: logins.question?.made ? "Throw it away" : "Not now"; onClicked: logins.answer(false) }
            Btn { main: true; text: logins.question?.update ? "Update" : "Save"; onClicked: logins.answer(true) }
        }
    }
}
