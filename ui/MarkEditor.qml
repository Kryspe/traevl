import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

// Name, address and folder of one bookmark.
Popup {
    id: editor
    property var mark: null
    signal removed(var mark)
    function edit(what) { mark = what; name.text = what.title; address.text = what.url; folder.text = what.folder ?? ""; open(); name.forceActiveFocus(); name.selectAll() }
    function save() {
        const url = address.text.trim()
        if (url) Lib.changeMark(mark.url, { title: name.text.trim() || url, url: /^\w+:/.test(url) ? url : "https://" + url, folder: folder.text.trim() })
        close()
    }
    anchors.centerIn: parent
    width: Math.min(parent.width - 32, 460)
    padding: 20
    modal: true
    focus: true
    background: Rectangle { color: Cfg.surface2; radius: Cfg.radius; border.color: Cfg.line }
    contentItem: ColumnLayout {
        spacing: 8
        Txt { text: "Edit bookmark"; size: 18; font.weight: 600; Layout.fillWidth: true }
        Txt { text: "Name"; size: 14; color: Cfg.text2; Layout.topMargin: 6 }
        Field { id: name; Layout.fillWidth: true; Accessible.name: "Name"; onAccepted: editor.save() }
        Txt { text: "Address"; size: 14; color: Cfg.text2; Layout.topMargin: 6 }
        Field { id: address; Layout.fillWidth: true; Accessible.name: "Address"; onAccepted: editor.save() }
        Txt { text: "Folder"; size: 14; color: Cfg.text2; Layout.topMargin: 6 }
        Field { id: folder; Layout.fillWidth: true; placeholderText: "None. Write a new name to make one."; Accessible.name: "Folder"; onAccepted: editor.save() }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater { model: Lib.folders.slice(0, 12); Btn { required property string modelData; glyph: "folder"; glyphSize: 15; text: modelData; on: folder.text.trim() === modelData; onClicked: folder.text = modelData } }
        }
        RowLayout {
            Layout.topMargin: 12
            spacing: 8
            Btn { danger: true; text: "Remove"; onClicked: { editor.close(); editor.removed(editor.mark) } }
            Item { Layout.fillWidth: true }
            Btn { text: "Cancel"; onClicked: editor.close() }
            Btn { main: true; text: "Save"; onClicked: editor.save() }
        }
    }
}
