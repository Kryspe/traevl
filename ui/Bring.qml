import QtQuick
import browser

// A button for each other browser on this computer, and one for a file with bookmarks.
Flow {
    id: bring
    required property var win
    readonly property var found: JSON.parse(Store.browsers())
    spacing: 8
    Repeater {
        model: bring.found
        Btn { required property var modelData; glyph: "download"; text: "From " + modelData.name; onClicked: bring.win.bringFrom(modelData) }
    }
    Btn { glyph: "file"; text: "A bookmarks file"; onClicked: bring.win.importMarks() }
}
