import QtQuick
import QtQuick.Controls.Basic
import browser

// A menu. Each entry of `rows` is {name, glyph, pic, keys, run, aside, off, danger}, or null for a line. `aside` is for the middle button.
Popup {
    id: pop
    property var rows: []
    padding: 6
    width: 270
    margins: 8
    focus: true
    background: Rectangle { color: Cfg.surface2; radius: Cfg.radius; border.color: Cfg.line }
    onOpened: list.currentIndex = -1
    contentItem: ListView {
        id: list
        implicitHeight: contentHeight
        clip: true
        interactive: contentHeight > height
        model: pop.rows
        focus: true
        Keys.onUpPressed: move(-1)
        Keys.onDownPressed: move(1)
        Keys.onReturnPressed: currentItem?.run()
        function move(by) {
            for (let i = currentIndex + by; i >= 0 && i < count; i += by)
                if (pop.rows[i] && !pop.rows[i].off) { currentIndex = i; return }
        }
        delegate: AbstractButton {
            id: item
            required property var modelData
            required property int index
            readonly property bool line: !modelData
            function run() { pop.close(); modelData.run() }
            width: ListView.view.width
            height: line ? 9 : Cfg.rowHeight
            enabled: !line && !modelData.off
            opacity: enabled || line ? 1 : 0.4
            onClicked: run()
            TapHandler { enabled: !!item.modelData?.aside; acceptedButtons: Qt.MiddleButton; onTapped: { pop.close(); item.modelData.aside() } }
            TapHandler { enabled: !!item.modelData?.aside; acceptedModifiers: Qt.ControlModifier; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: { pop.close(); item.modelData.aside() } }
            Accessible.name: line ? "" : modelData.name
            Accessible.role: Accessible.MenuItem
            contentItem: Item {
                Rectangle { visible: item.line; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: Cfg.lineSoft }
                Image { id: own; visible: status === Image.Ready; source: item.modelData?.pic ?? ""; width: 18; height: 18; sourceSize { width: 36; height: 36 } anchors.verticalCenter: parent.verticalCenter }
                Icon { id: icon; opacity: own.visible ? 0 : 1; visible: !item.line; name: item.modelData?.glyph ?? ""; width: 20; anchors.verticalCenter: parent.verticalCenter; color: item.modelData?.danger ? Cfg.bad : Cfg.text2 }
                Txt {
                    visible: !item.line
                    text: item.modelData?.name ?? ""
                    color: item.modelData?.danger ? Cfg.bad : Cfg.text
                    anchors { left: icon.right; leftMargin: 10; right: keys.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                }
                Txt { id: keys; text: item.modelData?.keys ?? ""; size: 13; color: Cfg.text3; anchors { right: parent.right; verticalCenter: parent.verticalCenter } }
            }
            leftPadding: 8
            rightPadding: 8
            background: Rectangle { radius: Cfg.radius; color: item.enabled && (item.hovered || item.ListView.isCurrentItem) ? Cfg.surface3 : "transparent" }
        }
    }
}
