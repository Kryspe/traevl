import QtQuick
import QtQuick.Layouts
import browser

// Stands above the tabs of an agent's job in the sidebar.
Item {
    id: head
    required property string section
    required property var win
    readonly property var job: section && win.agent ? win.agent.find(section) : null
    readonly property bool needs: !!job?.question
    height: job ? Cfg.rowHeight + 10 : 0
    visible: !!job
    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 5 } height: 1; color: Cfg.lineSoft }
    RowLayout {
        anchors { fill: parent; topMargin: 8; leftMargin: 10; rightMargin: 4 }
        spacing: 6
        Icon { name: "robot"; size: 17; color: head.needs || head.job?.acting ? Cfg.accent : Cfg.text3 }
        Txt {
            Layout.fillWidth: true
            size: 13
            text: head.job?.name ?? ""
            font.weight: 600
            color: head.needs ? Cfg.accent : Cfg.text2
            TapHandler { onTapped: head.win.showAsk("agents") }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            Tip { visible: over.hovered; text: head.job ? `${head.job.label}${head.job.doing && head.job.open ? ": " + head.job.doing : ""}` : "" }
        }
        JobButtons { job: head.job; win: head.win; small: true }
    }
}
