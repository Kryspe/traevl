import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import traevl

// A tab in the list at the side or at the top.
AbstractButton {
    id: tab
    required property int index
    required property string title
    required property string favicon
    required property bool pinned
    required property bool audible
    required property bool muted
    required property string job
    required property string space
    required property bool asleep
    required property bool paused
    required property var win
    property bool flat: false      // lies in the strip at the top
    // half a × at the end of the strip looks like an arrow
    readonly property bool whole: !flat || (x > ListView.view.contentX - 2 && x + width < ListView.view.contentX + ListView.view.width + 2)
    readonly property bool active: index === win.current && !win.place
    readonly property bool beside: win.split && win.inPair(win.pageAt(index))
    signal menu()

    // pinned ones and those of agents are in every workspace
    readonly property bool here: pinned ? flat : !!job || space === win.space
    property int wide: 0           // in the strip
    // the gap belongs to the tab, so that hidden ones leave none
    visible: here
    width: flat ? here ? wide + 4 : 0 : ListView.view.width
    height: flat ? Cfg.rowHeight : here ? Cfg.rowHeight + 2 : 0
    rightInset: flat ? 4 : 0
    bottomInset: flat ? 0 : 2
    bottomPadding: bottomInset
    Accessible.name: title
    Accessible.role: Accessible.PageTab
    onClicked: win.select(index)
    HoverHandler { id: over }
    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: tab.win.askClose(tab.index) }
    TapHandler { acceptedButtons: Qt.RightButton; onTapped: tab.menu() }
    DragHandler {
        target: null
        dragThreshold: 12
        onCentroidChanged: if (active) {
            const at = tab.mapToItem(tab.ListView.view.contentItem, centroid.position.x, centroid.position.y)
            const to = tab.ListView.view.indexAt(tab.flat ? at.x : 5, tab.flat ? 5 : at.y)
            if (to >= 0 && to !== tab.index) tab.win.moveTab(tab.index, to)
        }
    }
    Tip { visible: over.hovered && (label.truncated || !label.visible || tab.asleep || tab.paused); text: tab.title + (tab.asleep ? "\nNot loaded, to save memory" : tab.paused ? "\nPaused, to save power. Right click to keep this site awake." : "") }
    background: Rectangle {
        radius: Cfg.radius
        color: tab.active || tab.beside ? Cfg.accentSoft : over.hovered ? Cfg.surface2 : "transparent"
        border.width: tab.visualFocus ? 2 : 0
        border.color: Cfg.text
    }
    leftPadding: 10
    rightPadding: 4 + rightInset
    contentItem: RowLayout {
        spacing: 9
        Item {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            opacity: tab.asleep ? 0.45 : tab.paused ? 0.7 : 1
            Image { id: pic; anchors.fill: parent; source: tab.favicon; sourceSize { width: 32; height: 32 } }
            Icon { anchors.centerIn: parent; visible: pic.status !== Image.Ready; name: "world"; size: 17; color: tab.active ? Cfg.accent : Cfg.text3 }
        }
        Txt {
            id: label
            visible: !(tab.flat && tab.pinned)
            text: tab.title
            color: tab.active ? Cfg.accent : tab.asleep ? Cfg.text3 : Cfg.text2
            font.weight: tab.active ? 600 : 400
            Layout.fillWidth: true
        }
        Btn {
            visible: tab.audible || (tab.muted && !tab.job)   // an agent's tabs are always silent
            quiet: true; glyph: tab.muted ? "volume-off" : "volume"; glyphSize: 15
            hint: tab.muted ? "Turn sound on" : "Mute this tab"
            Layout.preferredWidth: 26; Layout.preferredHeight: 26
            onClicked: { const p = tab.win.pageAt(tab.index); p.audioMuted = !p.audioMuted }
        }
        Btn {
            visible: !tab.pinned && tab.whole && (over.hovered || Cfg.v.closeButtons === "all" || (Cfg.v.closeButtons === "active" && tab.active))
            quiet: true; glyph: "x"; glyphSize: 15; hint: "Close tab"
            Layout.preferredWidth: 26; Layout.preferredHeight: 26
            onClicked: tab.win.askClose(tab.index)
        }
    }
}
