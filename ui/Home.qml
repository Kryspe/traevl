import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

// What an empty tab shows. It is our own interface, so it costs no page process.
Flickable {
    id: home
    required property var win
    contentHeight: column.height + 80
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: Bar {}
    function focusSearch() { box.forceActiveFocus() }

    component Head: Txt { size: 17; font.weight: 600; Layout.topMargin: 18 }
    component Tile: AbstractButton {
        id: tile
        required property var modelData
        width: 116; height: 92
        Accessible.name: modelData.title
        onClicked: home.win.go(modelData.url)
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: home.win.open(tile.modelData.url, true) }
        TapHandler { acceptedModifiers: Qt.ControlModifier; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: home.win.open(tile.modelData.url, true) }
        Keys.onReturnPressed: click()
        background: Rectangle { radius: Cfg.radius; color: tile.hovered ? Cfg.surface2 : Cfg.surface; border.width: tile.visualFocus ? 2 : 1; border.color: tile.visualFocus ? Cfg.text : Cfg.lineSoft }
        contentItem: Column {
            topPadding: 8
            spacing: 8
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 34; height: 34; radius: Cfg.radius
                color: Cfg.accentSoft
                Txt { anchors.centerIn: parent; visible: icon.status !== Image.Ready; text: (tile.modelData.title.trim()[0] ?? "").toUpperCase(); color: Cfg.accent; font.weight: 600; size: 17 }
                Image { id: icon; anchors.centerIn: parent; width: 20; height: 20; sourceSize { width: 40; height: 40 } source: tile.modelData.icon ?? "" }
            }
            Txt { text: tile.modelData.title; size: 13; color: Cfg.text2; width: parent.width; horizontalAlignment: Text.AlignHCenter }
        }
    }

    ColumnLayout {
        id: column
        width: Math.min(home.width - 48, 640)
        x: (home.width - width) / 2
        y: Math.max(32, Math.min(140, home.height * 0.16))
        spacing: 12

        Field {
            id: box
            visible: Cfg.v.homeSearch
            Layout.fillWidth: true
            implicitHeight: Cfg.px(52)
            font.pixelSize: Cfg.px(18)
            leftPadding: 48
            placeholderText: "Search with " + Cfg.searchName + " or type an address"
            onTextEdited: { const typed = text; clear(); home.win.typeAddress(typed) }   // there it is completed
            Icon { name: "search"; size: 20; x: 16; anchors.verticalCenter: parent.verticalCenter; color: Cfg.text3 }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            Btn { visible: !Cfg.v.welcomed; main: true; glyph: "player-play"; text: "Set up the browser"; onClicked: home.win.place = "welcome" }
            Btn { visible: home.win.lastTabs.length > 0; glyph: "arrow-back-up"; text: home.win.lastTabs.length === 1 ? "Open the tab from last time" : `Open ${home.win.lastTabs.length} tabs from last time`; onClicked: home.win.restore() }
            Btn { visible: home.win.lastTabs.length > 0; quiet: true; glyph: "x"; hint: "Forget the tabs from last time"; onClicked: home.win.forgetLast() }
            Btn { glyph: "sparkles"; text: Cfg.ai ? "Ask AI" : "Connect an AI"; onClicked: Cfg.ai ? home.win.showAsk() : home.win.settings("ai") }
        }

        Head { visible: marks.visible; text: "Bookmarks" }
        Flow {
            id: marks
            visible: Cfg.v.homeBookmarks && Lib.bookmarks.length > 0
            Layout.fillWidth: true
            spacing: 10
            Repeater { model: Lib.bookmarks.slice(0, 15); Tile {} }
        }
        Txt {
            visible: Cfg.v.homeBookmarks && !Lib.bookmarks.length
            Layout.topMargin: 18
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Cfg.text3
            text: "Your bookmarks will be here."
        }
        Head { visible: recent.visible; text: "Recently visited" }
        Column {
            id: recent
            visible: Cfg.v.homeRecent && Lib.history.length > 0
            Layout.fillWidth: true
            Repeater {
                model: Lib.history.slice(0, 6)
                LinkRow { required property var modelData; width: recent.width; link: modelData; onOpened: background => background ? home.win.open(link.url, true) : home.win.go(link.url) }
            }
        }
        Txt { visible: Cfg.priv; Layout.topMargin: 18; Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.text2
            text: "Private window: history, cookies and site data are forgotten when you close it. Your school, employer or internet provider can still see which sites you visit." }
    }
}
