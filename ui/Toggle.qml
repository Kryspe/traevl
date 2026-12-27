import QtQuick
import QtQuick.Controls.Basic
import browser

Switch {
    id: s
    padding: 0
    implicitWidth: 44
    implicitHeight: 26
    indicator: Rectangle {
        implicitWidth: 44
        implicitHeight: 26
        radius: 13
        color: s.checked ? Cfg.accent : Cfg.surface3
        border.width: s.visualFocus ? 2 : 1
        border.color: s.visualFocus ? Cfg.text : s.checked ? Cfg.accent : Cfg.line
        Rectangle {
            x: s.checked ? 21 : 3
            y: 3
            width: 20; height: 20; radius: 10
            color: s.checked ? Cfg.accentText : Cfg.text3
            Behavior on x { NumberAnimation { duration: Cfg.motion } }
        }
    }
    contentItem: Item {}
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
