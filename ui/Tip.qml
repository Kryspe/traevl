import QtQuick
import QtQuick.Controls.Basic
import browser

ToolTip {
    id: tip
    delay: 900
    timeout: 6000
    padding: 8
    contentWidth: Math.min(contentItem.implicitWidth, 340)
    contentItem: Txt { text: tip.text; size: 14; wrapMode: Text.Wrap }
    background: Rectangle { color: Cfg.surface3; radius: Cfg.radius; border.color: Cfg.line }
}
