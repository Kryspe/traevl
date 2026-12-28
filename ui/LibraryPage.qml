import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtWebEngine
import traevl

// Bookmarks, history and downloads.
Rectangle {
    id: lib
    required property var win
    readonly property string kind: win.place
    property string filter: ""
    color: Cfg.bg
    onKindChanged: { filter = ""; search.clear() }
    Component.onCompleted: search.forceActiveFocus()

    readonly property var words: Lib.plain(filter).split(/\s+/)
    function fits(p) { const all = Lib.plainOf(p); return words.every(w => all.includes(w)) }
    /// With the arrow keys from the search field into the list and on.
    function enter(i) { if (i < 0) search.forceActiveFocus(); else if (i < list.count) { list.positionViewAtIndex(i, ListView.Contain); const row = list.itemAtIndex(i)?.what.item; (row?.activeFocusOnTab ? row : row?.nextItemInFocusChain())?.forceActiveFocus(Qt.TabFocusReason) } }
    readonly property var rows: kind === "bookmarks" ? ["", ...Lib.folders].reduce((all, f) => all.concat(Lib.bookmarks.filter(b => (b.folder ?? "") === f && fits(b))), []) : kind === "history" ? Lib.history.filter(fits) : [...win.downloads, ...Lib.files].filter(d => { const name = Lib.plain(win.fileName(d)); return words.every(w => name.includes(w)) })
    function day(at) {
        const date = new Date(at), days = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(at).setHours(0, 0, 0, 0)) / 86400000)
        return days === 0 ? "Today" : days === 1 ? "Yesterday" : date.toLocaleDateString(Qt.locale(), Locale.LongFormat)
    }
    /// What stands above a row when the row before it has something else.
    function heading(p) { return !p ? "" : kind === "history" || kind === "downloads" && p.at ? day(p.at) : kind === "bookmarks" && Lib.folders.length ? p.folder || "Not in a folder" : "" }

    ColumnLayout {
        anchors { top: parent.top; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; topMargin: 28 }
        width: Math.min(parent.width - 48, 820)
        spacing: 14

        RowLayout {
            spacing: 6
            Repeater {
                model: [{ id: "bookmarks", name: "Bookmarks", glyph: "bookmarks" }, { id: "history", name: "History", glyph: "history" }, { id: "downloads", name: "Downloads", glyph: "download" }]
                Btn { required property var modelData; quiet: true; glyph: modelData.glyph; text: modelData.name; on: lib.kind === modelData.id; onClicked: lib.win.place = modelData.id }
            }
            Item { Layout.fillWidth: true }
            Btn { quiet: true; glyph: "x"; hint: "Close"; onClicked: lib.win.place = "" }
        }
        RowLayout {
            spacing: 8
            Field { id: search; Layout.fillWidth: true; placeholderText: "Search " + lib.kind; onTextEdited: later.restart(); onTextChanged: if (!text) lib.filter = ""
                Timer { id: later; interval: 80; onTriggered: lib.filter = search.text.trim() }
                Keys.onDownPressed: lib.enter(0)
                onAccepted: { lib.filter = text.trim(); if (text && lib.kind !== "downloads" && lib.rows.length) lib.win.go(lib.rows[0].url) } }
            Btn { visible: lib.kind === "history" && Lib.history.length > 0; danger: true; glyph: "trash"; text: "Clear history"
                onClicked: lib.win.clearHistory("History cleared") }
            Btn { visible: lib.kind === "bookmarks" && Lib.bookmarks.length > 1; text: "Sort A to Z"
                onClicked: lib.win.sortMarks() }
            Btn { visible: lib.kind === "bookmarks"; glyph: "file"; text: "Import"; hint: "Bring bookmarks and history from another browser"; onClicked: lib.win.bringMenu(this) }
            Btn { visible: lib.kind === "downloads" && lib.rows.length > 0; glyph: "trash"; text: "Clear list"; hint: "The files stay where they are"; onClicked: lib.win.forgetDownloads() }
            Btn { visible: lib.kind === "downloads"; glyph: "folder"; text: "Open folder"; onClicked: Store.show(lib.win.downloadFolder()) }
        }
        Txt {
            visible: lib.rows.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 20
            wrapMode: Text.Wrap
            color: Cfg.text2
            text: lib.filter ? `Nothing here matches “${lib.filter}”.`
                : lib.kind === "bookmarks" ? "No bookmarks yet. Click the star in the address field to save a page, or import them from another browser."
                : lib.kind === "downloads" ? "Nothing here yet. What you download is listed here."
                : Cfg.priv ? "A private window keeps no history." : Lib.keeps ? "No history yet." : "History is turned off in Settings → Privacy."
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: lib.rows
            ScrollBar.vertical: Bar {}
            delegate: Column {
                id: entry
                required property var modelData
                required property int index
                width: list.width - 10
                Txt {
                    visible: text && (entry.index === 0 || lib.heading(lib.rows[entry.index - 1]) !== text)
                    text: lib.heading(entry.modelData)
                    font.weight: 600; topPadding: entry.index ? 16 : 0; bottomPadding: 6
                }
                property alias what: what
                Keys.onDownPressed: lib.enter(index + 1)
                Keys.onUpPressed: lib.enter(index - 1)
                Loader { id: what; width: parent.width; sourceComponent: entry.modelData.downloadFileName !== undefined ? file : page }
                Component {
                    id: page
                    LinkRow {
                        link: entry.modelData
                        removable: true
                        editable: lib.kind === "bookmarks"
                        onEdited: lib.win.editMark(link)
                        note: entry.modelData.at ? new Date(entry.modelData.at).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : ""
                        onOpened: background => background ? lib.win.open(link.url, true) : lib.win.go(link.url)
                        onRemoved: {
                            if (lib.kind === "history") lib.win.clearHistory("Removed from history", link.url)
                            else lib.win.removeMark(link)
                        }
                    }
                }
                Component {
                    id: file
                    Rectangle {
                        id: box
                        readonly property var d: entry.modelData
                        readonly property bool going: d.state === WebEngineDownloadRequest.DownloadInProgress
                        readonly property bool done: d.state === WebEngineDownloadRequest.DownloadCompleted
                        readonly property var rate: lib.win.rates[d.id]
                        readonly property string path: d.downloadDirectory + "/" + d.downloadFileName
                        height: Cfg.rowHeight + 28
                        radius: Cfg.radius
                        color: "transparent"
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 6 }
                            spacing: 12
                            Icon { name: box.done ? "check" : box.going ? "download" : "alert-triangle"; color: box.done ? Cfg.ok : box.going ? Cfg.accent : Cfg.bad }
                            ColumnLayout {
                                spacing: 3
                                Txt { text: lib.win.fileName(box.d); Layout.fillWidth: true }
                                Rectangle {
                                    visible: box.going && box.d.totalBytes > 0
                                    Layout.fillWidth: true; Layout.preferredHeight: 4; radius: 2; color: Cfg.surface3
                                    Rectangle { height: 4; radius: 2; color: Cfg.accent; width: parent.width * box.d.receivedBytes / Math.max(1, box.d.totalBytes) }
                                }
                                Txt { size: 13; color: Cfg.text3; Layout.fillWidth: true
                                    text: box.going ? `${box.d.isPaused ? "Paused, " : ""}${Lib.size(box.d.receivedBytes)}${box.d.totalBytes > 0 ? " of " + Lib.size(box.d.totalBytes) : ""}${box.rate?.speed ? ", " + Lib.size(box.rate.speed) + "/s" : ""}${box.rate?.left ? ", " + Lib.span(box.rate.left) : ""}` : box.done ? Lib.size(box.d.receivedBytes) : box.d.state === WebEngineDownloadRequest.DownloadCancelled ? "Cancelled" : "Failed: " + (box.d.interruptReasonString || "the browser was closed") }
                            }
                            Btn { visible: box.going; text: box.d.isPaused ? "Resume" : "Pause"; onClicked: box.d.isPaused ? box.d.resume() : box.d.pause() }
                            Btn { visible: box.going; text: "Cancel"; onClicked: box.d.cancel() }
                            Btn { visible: box.done; text: "Open"; onClicked: Store.show(box.path) }
                            Btn { visible: box.done; quiet: true; glyph: "folder"; hint: "Show in folder"; onClicked: Store.show(box.d.downloadDirectory) }
                            Btn { visible: !box.going && !box.done; text: "Try again"; onClicked: /^https?:/.test(box.d.url.toString()) ? lib.win.open(box.d.url.toString(), false, true) : lib.win.say("A page made this file. Make it again there.") }
                        }
                    }
                }
            }
        }
    }
}
