import QtQuick
import QtQuick.Layouts
import browser

// The top of the panel at the side: what it shows, and its buttons.
RowLayout {
    id: head
    required property var win
    default property alias buttons: extra.data
    spacing: 4
    Btn { quiet: true; text: "Ask AI"; on: head.win.askPart === "ask"; hint: "Ask about a page"; onClicked: head.win.showAsk("ask") }
    Btn { visible: !!head.win.agent; quiet: true; text: "Agents"; on: head.win.askPart === "agents"; badge: head.win.agent?.asking.length || ""; hint: "Give an agent a job"; onClicked: head.win.showAsk("agents") }
    Item { Layout.fillWidth: true }
    Row { id: extra; spacing: 4 }
    Btn { quiet: true; glyph: "x"; hint: "Close"; onClicked: head.win.hideAsk() }
}
