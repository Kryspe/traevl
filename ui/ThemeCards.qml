import QtQuick
import QtQuick.Controls.Basic
import browser

// The looks to choose from, each drawn small.
Flow {
    id: flow
    spacing: 12
    Repeater {
        model: Cfg.themes
        AbstractButton {
            id: card
            required property var modelData
            readonly property bool chosen: Cfg.v.theme === modelData.value
            width: 142
            height: 124
            Accessible.name: modelData.name
            Accessible.role: Accessible.RadioButton
            Accessible.checked: chosen
            onClicked: Cfg.set("theme", modelData.value)
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            contentItem: Column {
                spacing: 8
                Rectangle {
                    width: parent.width
                    height: 84
                    radius: Cfg.radius
                    color: card.modelData.bg
                    border.width: card.chosen || card.visualFocus ? 2 : 1
                    border.color: card.visualFocus ? Cfg.text : card.chosen ? Cfg.accent : Cfg.line
                    clip: true
                    Rectangle { x: 8; y: 8; width: 34; height: 68; radius: Cfg.radius / 2; color: card.modelData.surface; border.width: card.modelData.value === "oled" ? 1 : 0; border.color: "#0c3a36"
                        Rectangle { x: 5; y: 8; width: 24; height: 6; radius: 2; color: card.modelData.value === "light" ? "#086354" : "#5fe0c0" }
                        Rectangle { x: 5; y: 20; width: 24; height: 4; radius: 2; color: card.modelData.text; opacity: 0.4 }
                        Rectangle { x: 5; y: 30; width: 18; height: 4; radius: 2; color: card.modelData.text; opacity: 0.4 }
                    }
                    Rectangle { x: 52; y: 14; width: 60; height: 6; radius: 2; color: card.modelData.text }
                    Rectangle { x: 52; y: 28; width: 74; height: 4; radius: 2; color: card.modelData.text; opacity: 0.4 }
                    Rectangle { x: 52; y: 38; width: 66; height: 4; radius: 2; color: card.modelData.text; opacity: 0.4 }
                    Icon { visible: card.modelData.value === "system"; name: "circle-half-2"; color: "#5fe0c0"; size: 24; anchors { right: parent.right; bottom: parent.bottom; margins: 8 } }
                }
                Txt { text: card.modelData.name; color: card.chosen ? Cfg.accent : Cfg.text; font.weight: card.chosen ? 600 : 400; width: parent.width; horizontalAlignment: Text.AlignHCenter }
            }
        }
    }
}
