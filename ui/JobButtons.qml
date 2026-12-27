import QtQuick
import browser

// Pause, stop and tidy up a job.
Row {
    id: buttons
    property var job
    required property var win
    property bool small: false
    readonly property int side: small ? 26 : Cfg.rowHeight
    readonly property int tabs: { let n = 0; for (let i = 0; i < win.tabs.count; i++) if (win.tabs.get(i).job === job?.key) n++; return n }
    component One: Btn { quiet: true; glyphSize: buttons.small ? 15 : 17; width: buttons.side; height: buttons.side }
    One { visible: buttons.job?.open ?? false; glyph: buttons.job?.paused ? "player-play" : "player-pause"; hint: buttons.job?.paused ? "Let it go on" : "Pause it"; onClicked: buttons.job.paused = !buttons.job.paused }
    One { visible: buttons.job?.open ?? false; glyph: "player-stop"; danger: true; hint: "Stop it"; onClicked: buttons.job.stop() }
    One { visible: buttons.job?.phase === "stopped" && !buttons.job.here && (buttons.win.agent?.present ?? []).includes(buttons.job.key); glyph: "player-play"; hint: "Let it use the browser again"; onClicked: buttons.job.resume() }
    One { visible: !!buttons.job && !buttons.job.open; glyph: "x"; hint: buttons.tabs ? "Close its tabs" : "Remove from the list"; onClicked: buttons.tabs ? buttons.win.closeTabs(buttons.job.key) : buttons.win.agent.remove(buttons.job) }
}
