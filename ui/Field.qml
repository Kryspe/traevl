import QtQuick
import QtQuick.Controls.Basic
import browser

TextField {
    id: f
    implicitHeight: Cfg.rowHeight
    leftPadding: 12
    rightPadding: 12
    color: Cfg.text
    placeholderTextColor: Cfg.text3
    selectionColor: Cfg.accent
    selectedTextColor: Cfg.accentText
    selectByMouse: true
    font.family: Cfg.font
    font.pixelSize: Cfg.px(15)
    Accessible.name: placeholderText
    background: Rectangle {
        radius: Cfg.radius
        color: Cfg.bg
        border.width: f.activeFocus ? 2 : 1
        border.color: f.activeFocus ? Cfg.accent : Cfg.line
    }
}
