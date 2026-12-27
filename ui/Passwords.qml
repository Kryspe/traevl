import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import browser

// The passwords in the system keyring, as part of the settings.
Column {
    id: part
    required property var win
    readonly property var all: { Vault.version; return JSON.parse(Vault.saved()) }
    property var asked: null       // {ticket, id, copy}
    property string shownId        // the one login whose password is on the screen
    property string shownText
    spacing: 8
    Component.onCompleted: Vault.refresh()

    function ask(login, copy) { asked = { ticket: Vault.secret(login.id, false), id: login.id, copy } }
    Connections {
        target: Vault
        function onGiven(ticket, secret) {
            const a = part.asked
            if (ticket !== a?.ticket) return
            part.asked = null
            if (!secret) part.win.say("The keyring didn't give the password")
            else if (a.copy) { part.win.copy(secret); part.win.say("Password copied") }
            else { part.shownId = a.id; part.shownText = secret }
        }
    }
    FileDialog {
        id: pick
        title: "Passwords exported from Chrome, Firefox or Dashlane"
        nameFilters: ["Passwords (*.csv)", "All files (*)"]
        onAccepted: part.win.logins.bring(decodeURIComponent(selectedFile.toString().replace("file://", "")))
    }

    Txt {
        visible: Vault.keyring === "missing"
        width: part.width
        wrapMode: Text.Wrap
        color: Cfg.bad
        text: "No system keyring is running, so passwords can't be saved. Install libsecret and GNOME Keyring, KWallet or KeePassXC. They are never written to an ordinary file."
    }
    RowLayout {
        width: part.width
        spacing: 8
        Field { id: search; placeholderText: `Search ${part.all.length} saved ${part.all.length === 1 ? "password" : "passwords"}`; Layout.fillWidth: true }
        Btn { glyph: "file"; text: "Import"; hint: "Import a CSV file from Chrome, Firefox or Dashlane"; enabled: Vault.keyring === "ready" && !Cfg.priv; onClicked: pick.open() }
    }
    ListView {
        id: list
        width: part.width
        height: Math.min(contentHeight, 9 * (Cfg.rowHeight + 12))
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar {}
        model: part.all.filter(l => (l.host + " " + l.user).toLowerCase().includes(search.text.toLowerCase().trim()))
        delegate: RowLayout {
            id: one
            required property var modelData
            readonly property bool open: part.shownId === modelData.id
            width: list.width - 12
            height: Cfg.rowHeight + 12
            spacing: 8
            Icon { name: "key"; color: Cfg.accent }
            ColumnLayout {
                spacing: 0
                Txt { text: one.modelData.host; Layout.fillWidth: true }
                Txt { text: one.open ? part.shownText : one.modelData.user || "No user name"; size: 13; color: one.open ? Cfg.accent : Cfg.text3; Layout.fillWidth: true }
            }
            Btn { text: one.open ? "Hide" : "Show"; hint: (one.open ? "Hide" : "Show") + " the password for " + one.modelData.host; onClicked: { const had = one.open; part.shownId = part.shownText = ""; if (!had) part.ask(one.modelData, false) } }
            Btn { glyph: "copy"; hint: "Copy the password"; onClicked: part.ask(one.modelData, true) }
            Btn { visible: !Cfg.priv; glyph: "trash"; danger: true; hint: "Remove"; onClicked: part.win.askRemove(one.modelData.id, one.modelData.host) }
        }
    }
}
