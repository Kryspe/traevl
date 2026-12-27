import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

Rectangle {
    id: panel
    required property var win
    readonly property var service: Cfg.ai
    readonly property bool local: Cfg.isLocal(service)
    readonly property bool canRead: !(win.view?.home ?? true)
    color: Cfg.surface
    function focusQuestion() { if (service) question.forceActiveFocus() }
    function about(text) { question.text = "Explain this: “" + text.slice(0, 2000) + "”"; question.cursorPosition = question.length; focusQuestion() }
    function send(text) { if (text.trim() && !win.thinking) { win.ask(text); question.clear() } }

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
            Btn { quiet: true; glyph: "plus"; hint: "New conversation, forgets this one"; enabled: panel.win.chat.count > 0; onClicked: panel.win.forgetChat() }
            Btn { quiet: true; glyph: "settings"; hint: "AI settings"; onClicked: panel.win.settings("ai") }
        }

        ColumnLayout {   // nothing connected yet
            visible: !panel.service
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            spacing: 12
            Txt { Layout.topMargin: 16; Layout.fillWidth: true; wrapMode: Text.Wrap; size: 17; font.weight: 600; text: "Connect the AI you like" }
            Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.text2; lineHeight: 1.25
                text: "Ask about the page you are reading. Nothing is sent anywhere until you do." }
            Btn { main: true; text: "Choose an AI"; Layout.fillWidth: true; onClicked: panel.win.settings("ai") }
            Item { Layout.fillHeight: true }
        }

        Pick {
            visible: !!panel.service
            Layout.fillWidth: true
            model: Cfg.connected.map(s => ({ value: s.id, name: `${Cfg.shortModel(s.model)} · ${s.name}` }))
            value: panel.service?.id
            enabled: !panel.win.thinking
            Accessible.name: "Which AI answers"
            onChosen: id => Cfg.set("aiService", id)
        }

        ListView {
            id: log
            visible: !!panel.service
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 16
            boundsBehavior: Flickable.StopAtBounds
            model: panel.win.chat
            property bool follow: true
            onMovementEnded: follow = atYEnd
            onContentHeightChanged: if (follow) positionViewAtEnd()
            onCountChanged: { follow = true; positionViewAtEnd() }
            ScrollBar.vertical: Bar {}
            delegate: Column {
                id: turn
                required property int index
                required property bool mine
                required property string body
                required property string error
                readonly property bool waiting: !mine && body === "" && error === "" && panel.win.thinking && index === log.count - 1
                width: log.width - 8
                spacing: 6
                Rectangle {
                    visible: turn.mine || turn.body || turn.waiting
                    width: parent.width
                    height: words.height + (turn.mine ? 20 : 0)
                    radius: Cfg.radius
                    color: turn.mine ? Cfg.surface3 : "transparent"
                    TextEdit {
                        id: words
                        x: turn.mine ? 12 : 0
                        y: turn.mine ? 10 : 0
                        width: parent.width - 2 * x
                        readonly property string plain: turn.waiting ? (panel.local ? "Reading on this computer. The first words can take a minute…" : "Reading…") : turn.body
                        text: turn.mine ? plain : Lib.pretty(plain)
                        textFormat: turn.mine ? TextEdit.PlainText : TextEdit.RichText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        color: turn.waiting ? Cfg.text3 : Cfg.text
                        selectionColor: Cfg.accent
                        selectedTextColor: Cfg.accentText
                        font.family: Cfg.font
                        font.pixelSize: Cfg.px(15.5 * Cfg.v.aiFont / 100)
                        Accessible.role: Accessible.StaticText
                        Accessible.name: getText(0, length)
                    }
                }
                Txt { visible: turn.error; text: turn.error; color: Cfg.bad; width: parent.width; wrapMode: Text.Wrap }
                Btn { visible: turn.error; text: "Open AI settings"; glyph: "settings"; onClicked: panel.win.settings("ai") }
                Txt { visible: !turn.mine && !turn.body && !turn.error && !turn.waiting; text: "Stopped before an answer came."; color: Cfg.text3 }
                Btn { visible: !turn.mine && turn.body && !(panel.win.thinking && turn.index === log.count - 1); quiet: true; glyph: "copy"; glyphSize: 16; text: "Copy"; onClicked: { panel.win.copy(words.getText(0, words.length)); panel.win.say("Answer copied") } }
            }

            Column {   // what to ask first
                visible: log.count === 0
                width: parent.width
                spacing: 8
                topPadding: 6
                Repeater {
                    model: panel.canRead && Cfg.v.aiPage ? Cfg.v.aiPrompts.split("\n").filter(p => p.trim()) : []
                    Btn { required property string modelData; text: modelData; onClicked: panel.send(modelData) }
                }
                Txt { visible: !panel.canRead || !Cfg.v.aiPage; width: parent.width; wrapMode: Text.Wrap; color: Cfg.text3
                    text: panel.canRead ? "Ask anything. The AI doesn't see the page you are on." : "Ask anything. Open a page first to ask about it." }
            }
        }

        RowLayout {
            visible: !!panel.service && panel.canRead
            spacing: 10
            Txt { text: "Let it read this page"; Layout.fillWidth: true }
            Toggle { checked: Cfg.v.aiPage; onToggled: Cfg.set("aiPage", checked); Accessible.name: "Let it read this page" }
        }
        Txt {
            visible: !!panel.service
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            size: 13
            color: Cfg.text3
            text: panel.local ? "Everything stays on this computer."
                : `Your question${Cfg.v.aiPage && panel.canRead ? " and the text of this page go" : " goes"} to ${panel.service?.to ?? panel.service?.url ?? ""}${/^http:/.test(panel.service?.url ?? "") ? ", unencrypted" : ""}.`
        }
        RowLayout {
            visible: !!panel.service
            spacing: 6
            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(140, Math.max(Cfg.rowHeight + 6, question.implicitHeight))
                TextArea {
                    id: question
                    Component.onCompleted: { text = panel.win.drafts.ask ?? ""; cursorPosition = length }
                    onTextChanged: panel.win.drafts.ask = text
                    placeholderText: panel.canRead && Cfg.v.aiPage ? "Ask about this page" : "Ask anything"
                    Accessible.name: placeholderText
                    wrapMode: TextEdit.Wrap
                    color: Cfg.text
                    placeholderTextColor: Cfg.text3
                    selectionColor: Cfg.accent
                    selectedTextColor: Cfg.accentText
                    font.family: Cfg.font
                    font.pixelSize: Cfg.px(15)
                    background: Rectangle { radius: Cfg.radius; color: Cfg.bg; border.width: question.activeFocus ? 2 : 1; border.color: question.activeFocus ? Cfg.accent : Cfg.line }
                    Keys.onPressed: event => {
                        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
                        const plain = !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))
                        if (Cfg.v.aiEnter ? plain : event.modifiers & Qt.ControlModifier) { event.accepted = true; panel.send(text) }
                    }
                    Keys.onEscapePressed: panel.win.hideAsk()
                }
            }
            Btn {
                Layout.alignment: Qt.AlignBottom
                main: true
                glyph: panel.win.thinking ? "player-stop" : "send"
                hint: panel.win.thinking ? "Stop" : "Send"
                enabled: panel.win.thinking || question.text.trim() !== ""
                onClicked: panel.win.thinking ? panel.win.stopAnswer() : panel.send(question.text)
            }
        }
    }
}
