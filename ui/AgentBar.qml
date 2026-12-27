import QtQuick
import QtQuick.Layouts
import browser

// Above the page: a question of an agent, or a word that the tab in front of the user is an agent's.
// It belongs to the browser, so no page can draw it, cover it or press its buttons.
Rectangle {
    id: bar
    required property var win
    // the panel shows the same question on the job's card
    readonly property var asking: win.asking && win.askPart === "agents" ? null : win.agent?.asking[0] ?? null
    readonly property var watched: !win.place && win.view?.job ? win.agent?.find(win.view.job) ?? null : null
    readonly property var job: asking ?? (watched?.open ? watched : null)
    readonly property var question: asking?.question ?? null
    visible: !!job && !win.bare
    implicitHeight: visible ? row.implicitHeight + 16 : 0
    color: question ? Cfg.accentSoft : Cfg.surface2
    RowLayout {
        id: row
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
        spacing: 10
        Icon { name: "robot"; color: Cfg.accent; Layout.alignment: Qt.AlignTop; Layout.topMargin: 8 }
        JobQuestion { visible: !!bar.question; job: bar.asking; win: bar.win; Layout.fillWidth: true; wide: true }
        Txt { visible: !bar.question; Layout.fillWidth: true
            text: bar.watched ? `${bar.watched.paused ? "It's yours. The agent waits" : bar.watched.who + " works in this tab"}${bar.watched.doing && !bar.watched.paused ? " · " + bar.watched.doing : ""}` : "" }
        Btn { visible: !bar.question; main: bar.watched?.paused ?? false; text: bar.watched?.paused ? "Give it back" : "Take over"; hint: bar.watched?.paused ? "Let the agent go on from here" : "The agent waits while you do something here"; onClicked: { bar.watched.paused = !bar.watched.paused; if (bar.watched.paused) bar.win.view.forceActiveFocus() } }
        Btn { visible: !bar.question; danger: true; glyph: "player-stop"; text: "Stop"; onClicked: bar.watched.stop() }
    }
}
