import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

// One AI service in the settings: connect it, choose its model, use it.
Rectangle {
    id: card
    required property string service      // its id
    required property var win
    property bool open: false
    readonly property var s: Cfg.service(service)
    readonly property string keyId: Cfg.keyOf(s)
    readonly property bool on: !!s.on
    readonly property bool active: Cfg.ai?.id === service
    readonly property bool missing: !!s.needs && !win.ai.installed(s.needs)
    property string keyPlace: ""
    property bool changing: false        // the old key stays until there is a new one
    property var names: []
    property string problem: ""
    property bool busy: false
    property string trying: ""           // which question for the models is the last one, answers to others don't count
    property int tries: 0
    readonly property bool refused: /didn't accept the key/.test(problem)
    property string filter: ""

    implicitHeight: column.height + 24
    radius: Cfg.radius
    color: open ? Cfg.surface2 : Cfg.surface
    border.width: 1
    border.color: active ? Cfg.accent : Cfg.lineSoft

    function connect() {
        problem = ""
        const typed = key.text.trim()   // an empty one would delete the one that is saved
        if (s.key && !s.optionalKey && !keyPlace && !typed) { problem = "Paste your key first."; return }
        if (!s.url && s.kind !== "claude-code") { problem = "Type the address of the server first."; return }
        busy = true
        if (typed) win.ai.saveKey(keyId, typed)
        key.clear()
        changing = false
        trying = service + ++tries
        win.ai.listModels(JSON.stringify({ id: trying, key: keyId, kind: s.kind, name: s.name, url: s.url ?? "", igpu: Cfg.v.aiIgpu }))
    }
    function use(model) {
        Cfg.setService(service, { model, on: true })
        if (!Cfg.v.aiService || !Cfg.v.services[Cfg.v.aiService]?.on) Cfg.set("aiService", service)
    }
    function disconnect() {
        win.ai.saveKey(keyId, "")
        Cfg.setService(service, { on: false })
        names = []
        open = false
        win.say(s.name + " disconnected" + (keyPlace ? ", its key was deleted" : ""))
    }
    onOpenChanged: if (open) { if (s.key) win.ai.findKey(keyId); if (on || (!s.key && !missing)) connect() } else { busy = changing = false; trying = ""; key.clear() }

    Connections {
        target: card.open ? card.win.ai : null
        function onKey(id, place) { if (id === card.keyId) card.keyPlace = place }
        function onModels(id, list, error) {
            if (id !== card.trying) return
            card.busy = false
            card.problem = error.replace(/ (Check|Choose) .*Settings → Ask AI\./, "")
            if (error) return
            // these make pictures, sound or numbers, not answers
            card.names = JSON.parse(list).filter(m => !/embed|tts|whisper|dall-e|image|moderation|realtime|transcribe|sora|veo|imagen|guard/i.test(m.name))
            const known = n => card.names.some(m => m.name === n)
            if (card.s.model && known(card.s.model)) card.use(card.s.model)
            else if (card.names.length === 1 || (card.s.kind === "ollama" && card.names.length)) card.use(card.names[0].name)
        }
    }

    ColumnLayout {
        id: column
        x: 14; y: 12
        width: parent.width - 28
        spacing: 12

        AbstractButton {
            id: head
            Layout.fillWidth: true
            implicitHeight: Math.max(44, headRow.implicitHeight)
            Accessible.name: card.s.name + (card.on ? ", connected" : "")
            onClicked: card.open = !card.open
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            background: Rectangle { color: "transparent"; radius: Cfg.radius; border.width: head.visualFocus ? 2 : 0; border.color: Cfg.text }
            contentItem: RowLayout {
                id: headRow
                spacing: 12
                Icon { name: card.s.local ? "cpu" : card.s.key ? "key" : "sparkles"; color: card.on ? Cfg.accent : Cfg.text3; size: 20 }
                ColumnLayout {
                    spacing: 1
                    Txt { text: card.s.name; font.weight: 600; Layout.fillWidth: true }
                    Txt { text: card.on ? Cfg.shortModel(card.s.model) : card.s.about; size: 13; color: Cfg.text3; Layout.fillWidth: true; wrapMode: Text.Wrap }
                }
                Txt { text: card.active ? "In use" : card.on ? "Connected" : card.missing ? "Not installed" : ""; size: 13; color: card.on ? Cfg.accent : Cfg.text3; font.weight: 600 }
                Icon { name: card.open ? "chevron-down" : "chevron-right"; size: 18 }
            }
        }

        ColumnLayout {
            visible: card.open
            spacing: 12
            Layout.fillWidth: true

            Txt { visible: card.missing; Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.text2; text: "Claude Code isn't installed on this computer. Install it, sign in once in a terminal, then come back here." }
            ColumnLayout {
                visible: !!card.s.editUrl
                spacing: 4
                Txt { text: "Address"; size: 13; color: Cfg.text2 }
                Field {
                    id: url
                    Layout.fillWidth: true
                    text: card.s.url ?? ""
                    placeholderText: "https://my-server.example/v1"
                    onEditingFinished: if (text.trim() !== card.s.url) {
                        const before = card.keyId
                        Cfg.setService(card.service, { url: text.trim() })
                        card.names = []
                        card.trying = card.problem = ""
                        card.busy = false
                        if (card.keyId !== before) {   // a key is for one server: neither a saved one nor what is typed goes to another
                            key.clear()
                            card.keyPlace = ""
                            Cfg.setService(card.service, { on: false })
                            card.win.ai.findKey(card.keyId)
                        }
                    }
                }
                Txt { visible: /^http:/.test(url.text) && !Cfg.isLocal({ url: url.text }); Layout.fillWidth: true; wrapMode: Text.Wrap; size: 13; color: Cfg.bad; text: "This address starts with http://, so others on the network could read what you send." }
            }
            ColumnLayout {
                visible: !!card.s.key
                spacing: 4
                Txt { text: card.s.optionalKey ? "Key, if the server wants one" : "Your key"; size: 13; color: Cfg.text2 }
                RowLayout {
                    visible: card.keyPlace === "" || card.refused || card.changing
                    Field { id: key; Layout.fillWidth: true; echoMode: TextInput.Password; placeholderText: "Paste it here"; onAccepted: card.connect(); Accessible.name: "Key for " + card.s.name }
                    Btn { visible: !!card.s.keys; glyph: "external-link"; text: "Get a key"; onClicked: card.win.open(card.s.keys) }
                }
                RowLayout {
                    visible: card.keyPlace !== "" && !card.refused && !card.changing
                    Icon { name: "lock"; color: Cfg.ok }
                    Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; text: card.keyPlace === "keyring" ? "Saved in your system keyring." : Cfg.priv ? "Kept only until you close this private window." : "Kept only until you close the browser, because no system keyring is running." }
                    Btn { text: "Change key"; onClicked: { card.changing = true; card.names = []; key.forceActiveFocus() } }
                }
            }
            RowLayout {
                visible: card.names.length === 0 && !card.missing
                Btn { main: true; text: card.busy ? "Connecting…" : "Connect"; enabled: !card.busy; onClicked: card.connect() }
            }
            Txt { visible: card.problem; text: card.problem; color: Cfg.bad; wrapMode: Text.Wrap; Layout.fillWidth: true; Accessible.role: Accessible.AlertMessage; Accessible.name: text }

            ColumnLayout {
                visible: card.names.length > 0
                spacing: 6
                Txt { text: card.s.on ? "Model" : "Choose a model to finish"; size: 13; color: card.s.on ? Cfg.text2 : Cfg.accent }
                Field { visible: card.names.length > 8; Layout.fillWidth: true; placeholderText: `Search ${card.names.length} models`; onTextChanged: card.filter = text.toLowerCase() }
                ListView {
                    id: models
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight, 240)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: card.names.filter(m => m.name.toLowerCase().includes(card.filter))
                    ScrollBar.vertical: Bar {}
                    delegate: AbstractButton {
                        id: row
                        required property var modelData
                        readonly property bool chosen: card.on && card.s.model === modelData.name
                        width: models.width - 10
                        height: Cfg.rowHeight
                        Accessible.name: modelData.name
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: chosen
                        onClicked: card.use(modelData.name)
                        background: Rectangle { radius: Cfg.radius; color: row.chosen ? Cfg.accentSoft : row.hovered ? Cfg.surface3 : "transparent"; border.width: row.visualFocus ? 2 : 0; border.color: Cfg.text }
                        leftPadding: 10
                        rightPadding: 10
                        contentItem: RowLayout {
                            Txt { text: row.modelData.name; Layout.fillWidth: true; color: row.chosen ? Cfg.accent : Cfg.text }
                            Txt { visible: !!row.modelData.size; text: row.modelData.size ? (row.modelData.size / 1e9).toFixed(1) + " GB" : ""; size: 13; color: Cfg.text3 }
                            Icon { visible: row.chosen; name: "check"; color: Cfg.accent }
                        }
                    }
                }
            }
            RowLayout {
                visible: card.on && !!Cfg.presets.find(p => p.id === card.service).effort
                Txt { text: "How hard it thinks"; Layout.fillWidth: true }
                Pick {
                    model: [{ value: "low", name: "Quick" }, { value: "medium", name: "Balanced" }, { value: "high", name: "Thorough, slower" }]
                    value: card.s.effortLevel || "low"
                    onChosen: level => Cfg.setService(card.service, { effortLevel: level })
                    Accessible.name: "How hard it thinks"
                }
            }
            RowLayout {
                visible: card.on
                spacing: 8
                Btn { main: true; visible: !card.active; text: "Use this one"; onClicked: Cfg.set("aiService", card.service) }
                Btn { visible: card.active; glyph: "sparkles"; text: "Try it"; onClicked: { card.win.place = ""; card.win.showAsk() } }
                Btn { text: "Disconnect"; danger: true; onClicked: card.disconnect() }
            }
        }
    }
}
