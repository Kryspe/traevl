import QtQuick
import QtQuick.Layouts
import browser

// What a job wants to know, and the ways to answer.
ColumnLayout {
    id: ask
    property var job
    required property var win
    property bool wide: false
    property double since: 0
    readonly property var question: job?.question ?? null
    readonly property bool allow: question?.kind === "allow"
    spacing: 8
    function answer(text) { if (text.trim()) question.answer(text.trim()) }
    Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; maximumLineCount: 8; text: ask.question?.text ?? ""; font.weight: 600 }
    Txt { visible: ask.wide; Layout.fillWidth: true; size: 13; color: Cfg.text2; text: ask.job?.name ?? "" }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Btn { visible: !!ask.question?.page && ask.question.page !== ask.win.view; glyph: "external-link"; text: "Show me"; onClicked: ask.win.select(ask.question.page.index) }
        Btn { visible: ask.allow; text: "No"; onClicked: ask.question.answer("no") }
        Btn { visible: ask.allow; text: "Yes, for this job"; hint: "It won't ask for this kind of step on this site again until the job ends"; onClicked: if (ask.win.steady(ask)) ask.question.answer("always") }
        Btn { visible: ask.allow; main: true; text: "Yes"; onClicked: if (ask.win.steady(ask)) ask.question.answer("yes") }
        Repeater { model: ask.allow ? [] : ask.question?.options ?? []; Btn { required property string modelData; text: modelData; onClicked: if (ask.win.steady(ask)) ask.answer(modelData) } }
    }
    RowLayout {
        visible: !!ask.question && !ask.allow
        spacing: 6
        Field { id: own; Layout.fillWidth: true; Layout.maximumWidth: 460; placeholderText: ask.question?.options?.length ? "Or write your own answer" : "Your answer"; onAccepted: ask.answer(text) }
        Btn { text: "Answer"; enabled: own.text.trim() !== ""; onClicked: ask.answer(own.text) }
    }
    onQuestionChanged: { since = Date.now(); own.clear() }
}
