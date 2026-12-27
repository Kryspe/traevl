import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import browser

// The first start: three choices, all of them already have a sensible answer.
Rectangle {
    id: page
    required property var win
    color: Cfg.bg
    readonly property bool ollama: win.ai.installed("ollama")
    readonly property bool claude: win.ai.installed("claude")
    /// `part` of the settings comes next. When it starts again first, see onPlaceChanged, it is remembered.
    function done(part) {
        Cfg.set("welcomed", true)
        if (Cfg.needsRestart && part) Cfg.set("openAt", part)
        win.place = ""
        if (!Cfg.needsRestart) part ? win.settings(part) : win.focusAddress()
    }

    component Choice: AbstractButton {
        id: c
        property string name
        property string about
        property bool chosen: false
        Layout.fillWidth: true
        implicitHeight: words.implicitHeight + 24
        Accessible.name: name
        Accessible.role: Accessible.RadioButton
        Accessible.checked: chosen
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle { radius: Cfg.radius; color: c.chosen ? Cfg.accentSoft : c.hovered ? Cfg.surface2 : Cfg.surface; border.width: c.chosen || c.visualFocus ? 2 : 1; border.color: c.visualFocus ? Cfg.text : c.chosen ? Cfg.accent : Cfg.lineSoft }
        leftPadding: 14; rightPadding: 14; topPadding: 12; bottomPadding: 12
        contentItem: ColumnLayout {
            id: words
            spacing: 2
            Txt { text: c.name; font.weight: 600; Layout.fillWidth: true }
            Txt { text: c.about; size: 14; color: Cfg.text2; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
    }

    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: foot.top }
        contentHeight: column.height + 80
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar {}
        ColumnLayout {
            id: column
            width: Math.min(parent.width - 48, 640)
            x: (flick.width - width) / 2
            y: 40
            spacing: 12

            Txt { text: "Welcome"; size: 30; font.weight: 700 }
            Txt { text: "A few quick choices. You can change all of them later in Settings."; color: Cfg.text2; Layout.fillWidth: true; wrapMode: Text.Wrap }

            Txt { text: "How should it look?"; size: 18; font.weight: 600; Layout.topMargin: 18 }
            ThemeCards { Layout.fillWidth: true }

            Txt { text: "When you close the browser"; size: 18; font.weight: 600; Layout.topMargin: 18 }
            Choice { name: "Stay signed in"; about: "Keeps cookies, history and tabs on this computer, like most browsers."; chosen: Cfg.v.remember; onClicked: page.setRemember(true) }
            Choice { name: "Forget everything"; about: "You sign in again each time. Nothing about the sites you visit stays on the disk."; chosen: !Cfg.v.remember; onClicked: page.setRemember(false) }
            RowLayout {
                Layout.topMargin: 6
                spacing: 14
                ColumnLayout {
                    spacing: 2
                    Txt { text: "Hide cookie questions"; font.weight: 600; Layout.fillWidth: true }
                    Txt { text: "Nothing is agreed to. Now and then a site may not work until you turn this off. Ads and trackers are blocked either way."; size: 14; color: Cfg.text2; Layout.fillWidth: true; wrapMode: Text.Wrap }
                }
                Toggle { checked: Cfg.v.cookieBars; onToggled: Cfg.set("cookieBars", checked); Accessible.name: "Hide cookie questions" }
            }

            Txt { visible: bringing.found.length > 0; text: "Bring bookmarks and history (optional)"; size: 18; font.weight: 600; Layout.topMargin: 18 }
            Bring { id: bringing; visible: found.length > 0; win: page.win; Layout.fillWidth: true }

            Txt { text: "Passwords (optional)"; size: 18; font.weight: 600; Layout.topMargin: 18 }
            Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.text2; text: "New ones are saved in your system keyring. Those from Dashlane or another browser can be here too." }
            Btn { glyph: "key"; text: "Bring my passwords"; onClicked: page.done("passwords") }

            Txt { text: "Ask AI about pages (optional)"; size: 18; font.weight: 600; Layout.topMargin: 18 }
            Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.text2
                text: page.ollama && page.claude ? "Ollama and Claude Code are already on this computer, either of them works right away."
                    : page.ollama ? "Ollama is already on this computer. It is free and nothing you ask leaves the computer."
                    : page.claude ? "Claude Code is already on this computer and works without a key."
                    : "Connect a free model on this computer, or a service such as OpenAI, Anthropic or Google with your own key." }
            Btn { glyph: "sparkles"; text: "Connect an AI"; onClicked: page.done("ai") }
        }
    }
    Rectangle {   // always in sight
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: ends.height + 24
        color: Cfg.surface
        Rectangle { width: parent.width; height: 1; color: Cfg.lineSoft }
        Flow {
            id: ends
            width: column.width
            x: column.x
            y: 12
            spacing: 10
            Btn { main: true; text: "Start browsing"; onClicked: page.done("") }
            Btn { visible: !Store.isDefault(); glyph: "world"; text: "Make it my default browser"; onClicked: page.win.makeDefault() }
            Btn { visible: !bringing.found.length; glyph: "bookmarks"; text: "Bookmarks from a file"; onClicked: page.win.importMarks() }
        }
    }
    function setRemember(on) { if (Cfg.v.remember !== on) { Cfg.set("remember", on); Cfg.needsRestart = !Cfg.needsRestart } }
}
