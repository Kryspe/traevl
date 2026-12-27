import QtQuick
import QtQuick.Controls.Basic
import browser

// A choice from a list of {value, name}.
ComboBox {
    id: c
    property var value
    signal chosen(var value)
    implicitHeight: Cfg.rowHeight
    implicitWidth: 220
    textRole: "name"
    valueRole: "value"
    currentIndex: (model ?? []).findIndex(o => o.value === value)
    onActivated: index => chosen(model[index].value)
    leftPadding: 12
    contentItem: Txt { text: c.displayText || "Choose…"; verticalAlignment: Text.AlignVCenter; rightPadding: 28 }
    indicator: Icon { name: "chevron-down"; size: 16; x: c.width - width - 10; y: (c.height - height) / 2 }
    background: Rectangle {
        radius: Cfg.radius
        color: c.hovered ? Cfg.surface2 : Cfg.surface
        border.width: c.visualFocus ? 2 : 1
        border.color: c.visualFocus ? Cfg.text : Cfg.line
    }
    delegate: ItemDelegate {
        id: d
        required property var modelData
        required property int index
        width: ListView.view?.width ?? 0
        height: Cfg.rowHeight
        highlighted: c.highlightedIndex === index
        contentItem: Txt { text: d.modelData.name; color: d.modelData.value === c.value ? Cfg.accent : Cfg.text; verticalAlignment: Text.AlignVCenter }
        background: Rectangle { color: d.highlighted ? Cfg.surface3 : "transparent"; radius: Cfg.radius }
    }
    popup: Popup {
        y: c.height + 4
        width: Math.max(c.width, 200)
        height: Math.min(contentItem.implicitHeight + 8, 360)
        padding: 4
        contentItem: ListView { clip: true; implicitHeight: contentHeight; model: c.delegateModel; currentIndex: c.highlightedIndex; ScrollBar.vertical: Bar {} }
        background: Rectangle { color: Cfg.surface2; radius: Cfg.radius; border.color: Cfg.line }
    }
}
