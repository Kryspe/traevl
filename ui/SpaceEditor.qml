import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import traevl

// The name of a workspace, a new one or one they have.
Popup {
    id: editor
    required property var win
    property var old: null         // {id, name}, or null for a new one
    property var page: null        // the tab that goes into the new one
    function edit(space, tab) { old = space; page = tab ?? null; name.text = space?.name ?? ""; open(); name.forceActiveFocus(); name.selectAll() }
    function save() {
        const word = name.text.trim().slice(0, 40)
        if (!word) return
        close()
        old ? win.renameSpace(old.id, word) : win.addSpace(word, page)
    }
    anchors.centerIn: parent
    width: Math.min(parent.width - 32, 380)
    padding: 20
    modal: true
    focus: true
    background: Rectangle { color: Cfg.surface2; radius: Cfg.radius; border.color: Cfg.line }
    contentItem: ColumnLayout {
        spacing: 12
        Txt { text: editor.old ? "Rename workspace" : "New workspace"; size: 18; font.weight: 600; Layout.fillWidth: true }
        Field { id: name; Layout.fillWidth: true; placeholderText: "School, work, games…"; Accessible.name: "Name"; onAccepted: editor.save() }
        RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            Btn { text: "Cancel"; onClicked: editor.close() }
            Btn { main: true; enabled: name.text.trim() !== ""; text: editor.old ? "Save" : "Create"; onClicked: editor.save() }
        }
    }
}
