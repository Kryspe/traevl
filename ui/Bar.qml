import QtQuick
import QtQuick.Controls.Basic
import browser

ScrollBar {
    id: s
    contentItem: Rectangle { implicitWidth: 6; implicitHeight: 6; radius: 3; color: s.pressed ? Cfg.accent : Cfg.line; opacity: s.size < 1 ? 1 : 0 }
}
