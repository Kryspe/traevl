import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import QtWebEngine
import traevl

// One row of the settings, drawn by its type. Without a type it is a switch.
Item {
    id: row
    required property var modelData
    required property int index
    required property var win
    required property var page
    property bool told: !!page.filter   // the explanation is on the page, not behind the i
    readonly property var r: modelData
    readonly property string type: r.head ? "head" : r.type ?? "toggle"
    readonly property var value: Cfg.v[r.key]
    readonly property bool under: stacked || width < 520 && type !== "toggle"   // in a narrow window
    readonly property bool stacked: r.wide || ["themes", "accent", "lines", "service", "note", "clear", "permissions", "extensions", "credits", "about", "import", "passwords", "dashlane", "spell"].includes(type)
    visible: index <= page.end && (!r.when || r.when())
    implicitHeight: visible ? body.height + (type === "service" ? 8 : ["head", "more"].includes(type) ? 0 : 1) : 0

    component Named: RowLayout {
        property alias text: words.text
        property alias size: words.size
        property int weight: 500
        spacing: 2
        Txt { id: words; font.weight: parent.weight; Layout.maximumWidth: row.width - 40; wrapMode: Text.Wrap }
        Btn {
            visible: !!row.r.about && !row.page.filter
            quiet: true; glyph: "info-circle"; glyphSize: 16; on: row.told
            implicitWidth: 28; implicitHeight: 24
            hint: row.told ? "Hide the explanation" : row.r.about ?? ""
            onClicked: row.told = !row.told
        }
        Item { Layout.fillWidth: true }
    }
    component Told: Txt {
        visible: text
        text: [row.told ? row.r.about : "", row.r.warn].filter(Boolean).join(" ")
        size: 14; color: Cfg.text2; wrapMode: Text.Wrap; Layout.fillWidth: true
    }
    function change(v) { Cfg.set(r.key, v); if ((r.restart === true || r.restart?.(v)) && !Cfg.priv) Cfg.needsRestart = true }

    ColumnLayout {
        id: body
        width: parent.width
        spacing: 0

        ColumnLayout {
            visible: row.type === "head"
            Layout.topMargin: 24
            Layout.bottomMargin: 6
            spacing: 4
            Named { text: row.r.head ?? ""; size: 18; weight: 600 }
            Told { Layout.bottomMargin: 6 }
        }
        GridLayout {
            visible: row.type !== "head"
            columns: row.under ? 1 : 2
            rowSpacing: 8
            columnSpacing: 20
            Layout.fillWidth: true
            Layout.topMargin: row.type === "service" ? 0 : 6 + Cfg.gap / 2
            Layout.bottomMargin: row.type === "service" ? 0 : 6 + Cfg.gap / 2
            ColumnLayout {
                visible: !["service", "note", "more"].includes(row.type)
                spacing: 2
                Named { text: row.r.name ?? "" }
                Told {}
            }
            Loader {
                Layout.fillWidth: row.under
                Layout.maximumWidth: row.under ? Number.POSITIVE_INFINITY : 340
                Layout.alignment: row.under ? Qt.AlignLeft : Qt.AlignRight | Qt.AlignVCenter
                sourceComponent: ({ toggle, pick, text: line, lines, slider, folder, themes, accent, service, note, clear, permissions, memory, shortcut, scripts, extensions,
                                    folderlink, about, credits, passwords, dashlane, spell, more, "import": bring, "default": standard })[row.type] ?? null
            }
        }
        Rectangle { visible: !["head", "service", "more"].includes(row.type); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Cfg.lineSoft }
    }

    Component { id: toggle; Toggle { checked: !!row.value; onToggled: row.change(checked); Accessible.name: row.r.name } }
    Component { id: pick; Pick { model: row.r.options; value: row.value; onChosen: v => row.change(v); Accessible.name: row.r.name; implicitWidth: 260 } }
    Component {
        id: line
        Field {
            implicitWidth: 320
            text: row.value
            placeholderText: typeof row.r.hint === "function" ? row.r.hint() : row.r.hint ?? ""
            Accessible.name: row.r.name
            onEditingFinished: if (text !== row.value) row.change(text.trim())
        }
    }
    Component {
        id: lines
        TextArea {
            id: area
            text: row.value
            Accessible.name: row.r.name
            color: Cfg.text
            font.family: Cfg.font
            font.pixelSize: Cfg.px(15)
            wrapMode: TextEdit.Wrap
            selectionColor: Cfg.accent
            selectedTextColor: Cfg.accentText
            onEditingFinished: row.change(text)
            KeyNavigation.priority: KeyNavigation.BeforeItem
            background: Rectangle { radius: Cfg.radius; color: Cfg.bg; border.width: area.activeFocus ? 2 : 1; border.color: area.activeFocus ? Cfg.accent : Cfg.line }
        }
    }
    Component {
        id: slider
        RowLayout {
            spacing: 12
            Slider {
                id: s
                implicitWidth: 220
                from: row.r.from; to: row.r.to; stepSize: row.r.step; value: row.value
                snapMode: Slider.SnapAlways
                Accessible.name: row.r.name
                onPressedChanged: if (!pressed) row.change(Math.round(value))
                onMoved: if (!pressed) row.change(Math.round(value))
                background: Rectangle {
                    x: s.leftPadding; y: (s.height - height) / 2; width: s.availableWidth; height: 4; radius: 2; color: Cfg.surface3
                    Rectangle { width: s.visualPosition * parent.width; height: 4; radius: 2; color: Cfg.accent }
                }
                handle: Rectangle { x: s.leftPadding + s.visualPosition * (s.availableWidth - width); y: (s.height - height) / 2; width: 20; height: 20; radius: 10; color: Cfg.accent; border.width: s.visualFocus ? 3 : 0; border.color: Cfg.text }
            }
            Txt { text: Math.round(s.value) + row.r.unit; Layout.preferredWidth: 68; horizontalAlignment: Text.AlignRight; color: Cfg.text2 }
        }
    }
    Component {
        id: folder
        RowLayout {
            Txt { text: row.value || row.win.webProfile.downloadPath; color: Cfg.text2; Layout.maximumWidth: 230; elide: Text.ElideLeft }
            Btn { glyph: "folder"; text: "Change"; onClicked: dialog.open() }
            FolderDialog { id: dialog; onAccepted: row.change(decodeURIComponent(selectedFolder.toString().replace("file://", ""))) }
        }
    }
    Component { id: themes; ThemeCards { width: row.width } }
    Component {
        id: spell
        Flow {
            width: row.width
            spacing: 8
            readonly property var chosen: Cfg.spellWith.split(" ")
            readonly property var names: ({ "en": "English (US)", "en-GB": "English (UK)", "es": "Español" })
            Repeater {
                model: Store.dictionaries().split(" ")
                Btn {
                    required property string modelData
                    on: parent.chosen.includes(modelData)
                    glyph: on ? "check" : ""
                    text: { const own = parent.names[modelData] ?? Qt.locale(modelData).nativeLanguageName; return own[0].toUpperCase() + own.slice(1) }
                    onClicked: Cfg.set("spell", on ? parent.chosen.filter(c => c !== modelData).join(" ") : [...parent.chosen, modelData].join(" ").trim())
                }
            }
        }
    }
    Component { id: accent; ColorWheel { width: row.width; win: row.win } }
    Component { id: service; ServiceCard { width: row.width; service: row.r.service; win: row.win; open: false } }
    Component { id: more; Btn { visible: !row.page.more; glyph: "chevron-down"; text: "More settings"; onClicked: row.page.more = true } }
    Component { id: note; Txt { width: row.width; text: row.r.text(); color: Cfg.text2; wrapMode: Text.Wrap; lineHeight: 1.15 } }
    Component { id: standard; Loader { sourceComponent: Store.isDefault() ? yes : no
        Component { id: yes; Txt { text: "This is your default browser"; color: Cfg.ok } }
        Component { id: no; Btn { text: "Make it my default"; onClicked: { row.win.makeDefault() } } } } }
    Component {
        id: clear
        Flow {
            width: row.width
            spacing: 8
            Btn { glyph: "history"; text: "History"; onClicked: row.win.clearHistory("History deleted") }
            Btn { glyph: "user"; text: "Cookies and sign-ins"; onClicked: row.win.askSignOut() }
            Btn { glyph: "file"; text: "Cache"; hint: "Saved parts of sites, so that they open faster"; onClicked: { row.win.webProfile.clearHttpCache(); row.win.say("Cache deleted") } }
            Btn { danger: true; glyph: "trash"; text: "Everything"; onClicked: row.win.askForgetAll() }
        }
    }
    Component {
        id: permissions
        Column {
            id: decided
            width: row.width
            spacing: 4
            property var list: row.win.webProfile.listAllPermissions().filter(p => row.win.wants[p.permissionType]).concat(row.win.decisions())
            Txt { visible: !decided.list.length; text: "None yet."; color: Cfg.text3 }
            Repeater {
                model: decided.list
                RowLayout {
                    id: one
                    required property var modelData
                    width: decided.width
                    Txt { text: `${Store.honest(one.modelData.origin.toString()).replace(/^\w+:\/\/|\/$/g, "")} ${one.modelData.state === WebEnginePermission.State.Granted ? "may" : "may not"} ${row.win.wants[one.modelData.permissionType][1]}`; Layout.fillWidth: true }
                    Btn { text: "Forget"; onClicked: { one.modelData.reset(); decided.list = decided.list.filter(p => p !== one.modelData) } }
                }
            }
        }
    }
    Component { id: memory; ColumnLayout { id: now; spacing: 6
        function look() { used.text = Store.memory() + " MB"; states.text = row.win.tabStates() }
        Component.onCompleted: look()
        RowLayout { spacing: 12
            Txt { id: used; size: 20; font.weight: 600; color: Cfg.accent }
            Btn { glyph: "refresh"; hint: "Look again"; onClicked: now.look() }
            Btn { text: "Unload hidden tabs"; enabled: Cfg.v.freeze && row.win.tabs.count > 1; onClicked: { row.win.freeTabs(); settle.start() } }
            Timer { id: settle; interval: 2500; onTriggered: now.look() } }
        Txt { id: states; Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.text2; size: 13 } } }
    Component {
        id: shortcut
        RowLayout {
            Btn { visible: Cfg.v.keys[row.r.action] !== undefined; quiet: true; glyph: "arrow-back-up"; hint: "Back to the original"; onClicked: { const k = Object.assign({}, Cfg.v.keys); delete k[row.r.action]; Cfg.set("keys", k) } }
            Btn {
                id: capture
                property bool waiting: false
                on: waiting
                text: waiting ? "Press the keys…" : row.win.keysOf(row.r.action) || "None"
                hint: "Change the shortcut for " + row.r.name
                onClicked: { waiting = true; row.win.capturing = true; forceActiveFocus() }
                onActiveFocusChanged: if (!activeFocus && waiting) stop()
                Component.onDestruction: if (waiting) row.win.capturing = false
                function stop() { waiting = false; row.win.capturing = false }
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => {
                    if (!waiting) return
                    event.accepted = true
                    if ([Qt.Key_Control, Qt.Key_Shift, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_AltGr].includes(event.key)) return
                    if (event.key === Qt.Key_Escape) { stop(); return }
                    const f = event.key >= Qt.Key_F1 && event.key <= Qt.Key_F35
                    if (!f && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) { row.win.say("Add Ctrl or Alt, otherwise you couldn't type that letter"); return }
                    const keys = Store.keys(event.key, event.modifiers)
                    const other = row.win.actions.find(a => a.id !== row.r.action && row.win.keysOf(a.id) === keys)
                    stop()
                    if (other) row.win.say(`${keys} already does “${other.name}”`)
                    else Cfg.set("keys", Object.assign({}, Cfg.v.keys, { [row.r.action]: keys }))
                }
            }
        }
    }
    Component { id: scripts; RowLayout { spacing: 8
        Btn { glyph: "folder"; text: "Open folder"; onClicked: Store.show(Store.folder("scripts")) }
        Btn { glyph: "refresh"; text: "Load again"; onClicked: { const n = row.win.loadScripts(); row.win.say(n === 1 ? "1 script loaded. Reload pages to see it." : n + " scripts loaded. Reload pages to see them.") } } } }
    Component {
        id: extensions
        Column {
            id: ext
            width: row.width
            spacing: 6
            readonly property var manager: row.win.webProfile.extensionManager
            property var list: []
            function refresh() { list = manager.extensions }
            Component.onCompleted: refresh()
            Connections { target: ext.manager; function onLoadFinished() { ext.refresh() } function onUnloadFinished() { ext.refresh() } }
            Repeater {
                model: ext.list.filter(e => Cfg.v.extensions.includes(e.path))
                RowLayout {
                    id: one
                    required property var modelData
                    width: ext.width
                    Icon { name: "puzzle"; color: Cfg.accent }
                    ColumnLayout { spacing: 0; Txt { text: one.modelData.name; Layout.fillWidth: true } Txt { text: one.modelData.description; size: 13; color: Cfg.text3; Layout.fillWidth: true } }
                    Btn { visible: one.modelData.actionPopupUrl.toString() !== ""; text: "Open"; onClicked: row.win.open(one.modelData.actionPopupUrl.toString()) }
                    Btn { text: "Remove"; danger: true; onClicked: { const path = one.modelData.path; ext.manager.unloadExtension(one.modelData); Cfg.set("extensions", Cfg.v.extensions.filter(p => p !== path)) } }
                }
            }
            Btn { glyph: "plus"; text: "Add an extension folder"; onClicked: pickExtension.open() }
            FolderDialog { id: pickExtension; onAccepted: row.win.addExtension(decodeURIComponent(selectedFolder.toString().replace("file://", ""))) }
        }
    }
    Component { id: bring; Bring { width: row.width; win: row.win } }
    Component { id: passwords; Passwords { width: row.width; win: row.win } }
    Component {
        id: dashlane
        Column {
            width: row.width
            spacing: 8
            Component.onCompleted: Vault.askDashlane(false)
            Txt {
                width: parent.width
                wrapMode: Text.Wrap
                lineHeight: 1.15
                color: Vault.dashlane === "ready" ? Cfg.ok : Cfg.text2
                text: ({
                    ready: "Connected.",
                    asking: "Asking Dashlane…",
                    missing: "Not connected. It works through dcli, a program made by Dashlane:\n1. Download dcli-linux-x64 from the page below.\n2. In a terminal run: install -Dm755 ~/Downloads/dcli-linux-x64 ~/.local/bin/dcli\n3. Then run: ~/.local/bin/dcli sync\nIt asks for your master password there. This browser never does.",
                    "signed out": "dcli is installed, but not signed in. Run in a terminal: dcli sync",
                    locked: "Dashlane is locked. Run in a terminal: dcli sync\nIf it stays locked, dcli doesn't keep your master password. Allow it with: dcli configure save-master-password true",
                    failed: "dcli didn't answer. Try it in a terminal: dcli status"
                })[Vault.dashlane] ?? ""
            }
            Row {
                spacing: 8
                Btn { visible: Vault.dashlane === "missing"; glyph: "external-link"; text: "Open the download page"; onClicked: row.win.open("https://github.com/Dashlane/dashlane-cli/releases/latest") }
                Btn { glyph: "refresh"; text: "Check again"; enabled: Vault.dashlane !== "asking"; onClicked: Vault.askDashlane(true) }
            }
        }
    }
    Component { id: folderlink; Btn { glyph: "folder"; text: "Open folder"; onClicked: { Cfg.flush(); Store.show(Store.folder("config")) } } }
    Component {
        id: about
        Column {
            id: ab
            readonly property var info: JSON.parse(Store.about())
            spacing: 8
            Txt { text: `${ab.info.name} ${ab.info.version}`; size: 18; font.weight: 600 }
            Txt { text: ab.info.engine; color: Cfg.text2; width: row.width; wrapMode: Text.Wrap }
            Btn { glyph: "copy"; text: "Copy details for a bug report"; onClicked: {
                row.win.copy(`${ab.info.name} ${ab.info.version}\n${ab.info.engine}\nMemory: ${Store.memory()} MB\nTabs: ${row.win.tabs.count}\nBlock list: ${row.win.blocker.listed}\nAI: ${Cfg.ai?.name ?? "none"}`)
                row.win.say("Copied. It holds no addresses, keys or names.") } }
        }
    }
    Component { id: credits; Txt { width: row.width; wrapMode: Text.Wrap; color: Cfg.text2; text: "Qt WebEngine and Chromium (LGPL and BSD), CXX-Qt (MIT or Apache), uBlock Origin and its filters (GPL), EasyList (GPL or CC BY-SA), adblock-rust by Brave (MPL), Public Suffix List (MPL), Mozilla's Readability (Apache), Tabler Icons (MIT), Source Sans 3 (SIL Open Font License)." } }
}
