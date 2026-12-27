import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

// Give agents a job, see what they do and read what came of it.
Rectangle {
    id: panel
    required property var win
    readonly property var agents: win.agent
    readonly property bool installed: win.ai.installed("claude")
    readonly property bool ready: installed && !!agents?.server()
    readonly property bool canGive: !(win.view?.home ?? true) && !win.view.job && /^https?:/.test(win.view.address)
    color: Cfg.surface
    function focusQuestion() { if (ready) wish.forceActiveFocus() }
    function start() {
        if (!wish.text.trim()) return
        agents.start(wish.text, canGive && give.checked ? win.view : null)
        give.checked = false
        wish.clear()
        list.positionViewAtBeginning()
    }

    Rectangle { width: 1; height: parent.height; color: Cfg.lineSoft }
    MouseArea {   // drag the edge
        width: 5; height: parent.height
        cursorShape: Qt.SplitHCursor
        onPositionChanged: mouse => Cfg.set("aiWidth", Math.max(280, Math.min(700, Math.round(panel.width - mouse.x))))
    }

    ColumnLayout {
        anchors { fill: parent; margins: 14 }
        spacing: 10
        PanelHead {
            win: panel.win
            Btn { visible: (panel.agents?.jobs ?? []).some(j => j.open) || Cfg.v.agentPaused; quiet: true; glyph: Cfg.v.agentPaused ? "player-play" : "player-pause"; on: Cfg.v.agentPaused; hint: Cfg.v.agentPaused ? "Let all agents go on" : "Pause all agents"; onClicked: Cfg.set("agentPaused", !Cfg.v.agentPaused) }
            Btn { quiet: true; glyph: "settings"; hint: "Agent settings"; onClicked: panel.win.settings("extend") }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 10
            boundsBehavior: Flickable.StopAtBounds
            model: panel.agents?.jobs ?? []
            ScrollBar.vertical: Bar {}
            readonly property int needy: (panel.agents?.jobs ?? []).findIndex(j => j.question)
            onNeedyChanged: if (needy >= 0) Qt.callLater(() => positionViewAtIndex(needy, ListView.Contain))
            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property var job: modelData
                property bool told: false      // its steps are shown
                required property int index
                readonly property bool wide: told || index === 0 || !!job?.open      // older ones show only how they ended
                width: list.width - 8
                height: inside.height + 24
                radius: Cfg.radius
                color: Cfg.surface2
                border.width: job?.question ? 1 : 0
                border.color: Cfg.accent
                Column {
                    id: inside
                    x: 12; y: 12
                    width: parent.width - 24
                    spacing: 8
                    RowLayout {
                        width: parent.width
                        spacing: 6
                        Txt { Layout.fillWidth: true; text: card.job?.name ?? ""; font.weight: 600; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                        JobButtons { job: card.job; win: panel.win; small: true; Layout.alignment: Qt.AlignTop }
                    }
                    Txt {
                        width: parent.width
                        size: 13
                        color: card.job?.phase === "failed" ? Cfg.bad : card.job?.question || card.job?.phase === "working" ? Cfg.accent : Cfg.text3
                        text: card.job ? card.job.label + (card.job.doing && card.job.open && !card.job.question ? " · " + card.job.doing : "") : ""
                    }
                    JobQuestion { visible: !!card.job?.question; width: parent.width; job: card.job; win: panel.win }
                    TextEdit {
                        id: words
                        visible: text !== ""
                        width: parent.width
                        height: card.wide ? implicitHeight : Math.min(implicitHeight, Cfg.px(48))
                        clip: true
                        text: card.job?.answer ? Lib.pretty(card.job.answer, true) : ""
                        textFormat: TextEdit.RichText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        color: Cfg.text
                        selectionColor: Cfg.accent
                        selectedTextColor: Cfg.accentText
                        font.family: Cfg.font
                        font.pixelSize: Cfg.px(15 * Cfg.v.aiFont / 100)
                        Accessible.role: Accessible.StaticText
                        Accessible.name: getText(0, length)
                        onLinkActivated: link => { if (/^https?:/.test(link)) panel.win.open(link) }
                        HoverHandler { cursorShape: words.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                    }
                    Btn {
                        visible: (card.job?.steps.count ?? 0) > 0
                        quiet: true
                        leftPadding: 0
                        glyph: card.told ? "chevron-down" : "chevron-right"; glyphSize: 15
                        text: { const n = card.job?.steps.count ?? 0; return n === 1 ? "1 step" : n + " steps" }
                        hint: "What it did"
                        onClicked: card.told = !card.told
                    }
                    Repeater {
                        model: card.told ? card.job?.steps ?? null : null
                        RowLayout {
                            id: step
                            required property real at
                            required property string text
                            required property string site
                            required property bool bad
                            width: inside.width
                            spacing: 8
                            Txt { text: new Date(step.at).toLocaleTimeString(Qt.locale(), "HH:mm"); size: 12; color: Cfg.text3; Layout.alignment: Qt.AlignTop }
                            Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; size: 13; color: step.bad ? Cfg.bad : Cfg.text2; text: step.text + (step.site ? " · " + step.site : "") }
                        }
                    }
                    RowLayout {
                        visible: card.wide && !!card.job?.here && !card.job.question && panel.ready
                        width: parent.width
                        spacing: 6
                        Field { id: more; Layout.fillWidth: true; placeholderText: card.job?.phase === "working" ? "Tell it something" : "What next?"; onAccepted: send()
                            function send() { if (text.trim()) { card.job.tell(text.trim()); clear() } } }
                        Btn { glyph: "send"; hint: "Send"; enabled: more.text.trim() !== ""; onClicked: more.send() }
                    }
                }
            }
            Column {   // nothing yet
                visible: list.count === 0
                width: parent.width
                spacing: 10
                topPadding: 10
                Txt { width: parent.width; wrapMode: Text.Wrap; size: 17; font.weight: 600; text: "Let an agent do it" }
                Txt { width: parent.width; wrapMode: Text.Wrap; color: Cfg.text2; lineHeight: 1.25; text: "It works in its own tabs behind yours, signed in where you are. You go on browsing." }
                Repeater {
                    model: panel.ready ? ["Find three laptops under 20 000 Kč with 32 GB of memory and compare them", "What changed in the last release of Firefox?", "Find a train from Prague to Brno tomorrow morning"] : []
                    Btn { required property string modelData; width: parent.width; hint: modelData; implicitHeight: idea.implicitHeight + 16; contentItem: Txt { id: idea; text: parent.modelData; wrapMode: Text.Wrap; color: Cfg.text2; leftPadding: 6; rightPadding: 6; verticalAlignment: Text.AlignVCenter } onClicked: { wish.text = modelData; wish.forceActiveFocus() } }
                }
                Txt { width: parent.width; wrapMode: Text.Wrap; size: 13; color: Cfg.text3; text: panel.agents?.connected ? "The agent in your terminal is connected. Its jobs appear here too." : "Claude Code in a terminal can use this browser as well. Its jobs appear here too." }
            }
        }

        Txt {   // what is missing
            visible: !panel.ready
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Cfg.text2
            text: !panel.installed ? "To give jobs from here, install Claude Code and sign in to it in a terminal." : "To give jobs from here, install browser-mcp and start Claude Code with it once."
        }
        RowLayout {
            visible: panel.ready && panel.canGive
            Txt { text: "Give it this tab"; Layout.fillWidth: true }
            Toggle { id: give; Accessible.name: "Give it this tab" }
        }
        RowLayout {
            visible: panel.ready
            spacing: 6
            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(160, Math.max(Cfg.rowHeight * 2, wish.implicitHeight))
                TextArea {
                    id: wish
                    Component.onCompleted: { text = panel.win.drafts.job ?? ""; cursorPosition = length }
                    onTextChanged: panel.win.drafts.job = text
                    placeholderText: "What should it do?"
                    Accessible.name: placeholderText
                    wrapMode: TextEdit.Wrap
                    color: Cfg.text
                    placeholderTextColor: Cfg.text3
                    selectionColor: Cfg.accent
                    selectedTextColor: Cfg.accentText
                    font.family: Cfg.font
                    font.pixelSize: Cfg.px(15)
                    background: Rectangle { radius: Cfg.radius; color: Cfg.bg; border.width: wish.activeFocus ? 2 : 1; border.color: wish.activeFocus ? Cfg.accent : Cfg.line }
                    Keys.onPressed: event => {
                        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
                        const plain = !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))
                        if (Cfg.v.aiEnter ? plain : event.modifiers & Qt.ControlModifier) { event.accepted = true; panel.start() }
                    }
                    Keys.onEscapePressed: panel.win.hideAsk()
                }
            }
            Btn { Layout.alignment: Qt.AlignBottom; main: true; glyph: "send"; hint: "Start"; enabled: wish.text.trim() !== ""; onClicked: panel.start() }
        }
        Txt {
            visible: panel.ready
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            size: 13
            color: Cfg.text3
            text: ({ never: "It never asks, also not before it orders, sends or deletes.", risky: "It asks before it pays, sends, deletes or signs in.", sites: "It asks on every new site and before risky steps." })[Cfg.v.agentAsk] ?? ""
        }
    }
}
