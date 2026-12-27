import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

// A page in a list, with buttons that change and remove it.
AbstractButton {
    id: row
    property var link
    property string note
    property bool removable: false
    property bool editable: false
    signal opened(bool background)
    signal removed()
    signal edited()
    implicitHeight: Cfg.rowHeight + 10
    Accessible.name: link.title
    onClicked: opened(false)
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: row.opened(true) }
    TapHandler { acceptedModifiers: Qt.ControlModifier; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: row.opened(true) }
    Keys.onReturnPressed: event => opened(!!(event.modifiers & Qt.ControlModifier))
    background: Rectangle { radius: Cfg.radius; color: row.hovered ? Cfg.surface2 : "transparent"; border.width: row.visualFocus ? 2 : 0; border.color: Cfg.text }
    leftPadding: 10
    rightPadding: 6
    contentItem: RowLayout {
        spacing: 12
        Item {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            Image { id: pic; anchors.fill: parent; source: row.link.icon ?? ""; sourceSize { width: 32; height: 32 } }
            Icon { anchors.centerIn: parent; visible: pic.status !== Image.Ready; name: "world"; color: Cfg.text3 }
        }
        ColumnLayout {
            spacing: 0
            Txt { text: row.link.title; Layout.fillWidth: true }
            Txt { text: row.link.url; size: 13; color: Cfg.text3; Layout.fillWidth: true }
        }
        Txt { visible: row.note; text: row.note; size: 13; color: Cfg.text3 }
        Btn { visible: row.editable; quiet: true; glyph: "pencil"; hint: "Edit"; onClicked: row.edited() }
        Btn { visible: row.removable; quiet: true; glyph: "trash"; hint: "Remove"; onClicked: row.removed() }
    }
}
