import QtQuick
import QtQuick.Controls.Basic
import browser

// A button with an icon, a text or both. `hint` is its tooltip and what a screen reader says.
AbstractButton {
    id: b
    property string glyph
    property string pic            // a picture instead of the icon, once it is there
    property string hint: text
    property bool main: false      // the one thing to do here
    property bool quiet: false     // no box until the mouse is on it
    property bool on: false
    property bool danger: false
    property int glyphSize: 18
    property string badge
    implicitHeight: Cfg.rowHeight
    implicitWidth: Math.max(implicitHeight, row.implicitWidth + (text ? 24 : 12))
    opacity: enabled ? 1 : 0.4
    focusPolicy: Qt.StrongFocus
    Accessible.name: hint
    Accessible.role: Accessible.Button
    HoverHandler { cursorShape: b.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()

    readonly property color ink: main ? Cfg.accentText : danger ? Cfg.bad : on ? Cfg.accent : Cfg.text2

    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Image { id: own; visible: status === Image.Ready; source: b.pic; width: b.glyphSize; height: width; sourceSize { width: 36; height: 36 } anchors.verticalCenter: parent.verticalCenter }
            Icon { visible: b.glyph && !own.visible; name: b.glyph; size: b.glyphSize; color: b.ink; anchors.verticalCenter: parent.verticalCenter }
            Txt { visible: b.text; text: b.text; color: b.ink; font.weight: b.main ? 600 : 500; anchors.verticalCenter: parent.verticalCenter }
            Txt { visible: b.badge; text: b.badge; size: 13; color: b.ink; font.weight: 600; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    background: Rectangle {
        radius: Cfg.radius
        color: b.main ? (b.down ? Qt.darker(Cfg.accent, 1.2) : b.hovered ? Qt.lighter(Cfg.accent, 1.08) : Cfg.accent)
             : b.down ? Cfg.surface3 : b.on ? Cfg.accentSoft : b.hovered ? Cfg.surface2 : b.quiet ? "transparent" : Cfg.surface
        border.width: b.visualFocus ? 2 : b.main || b.quiet ? 0 : 1
        border.color: b.visualFocus ? Cfg.text : Cfg.lineSoft
    }
    property bool used: false      // clicked, so the tooltip would only be in the way of what opened
    onPressed: used = true
    onHoveredChanged: if (!hovered) used = false
    Tip { visible: b.hovered && !b.used && b.hint && b.hint !== b.text; text: b.hint }
}
