import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Shapes
import browser

// Picks the accent. Around the wheel the colour changes, towards the middle it fades to grey, the slider makes it lighter.
// The whole browser wears the colour while it is being dragged; it is saved when the mouse lets go.
GridLayout {
    id: pick
    required property var win
    columns: width > 480 ? 2 : 1
    columnSpacing: 28
    rowSpacing: 16

    property real hue: 0
    property real strength: 0
    property real lightness: 0.6
    readonly property color now: Cfg.accentCode || Cfg.themeAccent
    onNowChanged: read()
    Component.onCompleted: read()
    Component.onDestruction: Cfg.trying = ""
    function read() {
        if (Cfg.trying) return
        if (now.hslHue >= 0) hue = now.hslHue   // grey has none
        strength = now.hslSaturation
        lightness = now.hslLightness
    }
    function show(h, s, l) {
        hue = (h % 1 + 1) % 1
        strength = Math.max(0, Math.min(1, s))
        lightness = l
        Cfg.trying = Qt.hsla(hue, strength, lightness, 1).toString()
    }
    function keep() {
        if (!Cfg.trying) return
        Cfg.set("accent", Cfg.trying)
        Cfg.trying = ""
    }

    Item {
        id: wheel
        readonly property real r: width / 2
        implicitWidth: 184
        implicitHeight: 184
        Layout.margins: 4
        activeFocusOnTab: true
        Accessible.role: Accessible.ColorChooser
        Accessible.name: "Colour wheel. Left and right change the colour, up and down its strength."
        Keys.onPressed: event => {
            const turn = { [Qt.Key_Left]: 1, [Qt.Key_Right]: -1 }[event.key] ?? 0, more = { [Qt.Key_Up]: 1, [Qt.Key_Down]: -1 }[event.key] ?? 0
            if (!turn && !more) return
            event.accepted = true
            pick.show(pick.hue + turn / 72, pick.strength + more / 20, pick.lightness)
            pick.keep()
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillGradient: ConicalGradient {
                    centerX: wheel.r; centerY: wheel.r
                    GradientStop { position: 0; color: Qt.hsla(0, 1, pick.lightness, 1) }
                    GradientStop { position: 1 / 6; color: Qt.hsla(1 / 6, 1, pick.lightness, 1) }
                    GradientStop { position: 2 / 6; color: Qt.hsla(2 / 6, 1, pick.lightness, 1) }
                    GradientStop { position: 3 / 6; color: Qt.hsla(3 / 6, 1, pick.lightness, 1) }
                    GradientStop { position: 4 / 6; color: Qt.hsla(4 / 6, 1, pick.lightness, 1) }
                    GradientStop { position: 5 / 6; color: Qt.hsla(5 / 6, 1, pick.lightness, 1) }
                    GradientStop { position: 1; color: Qt.hsla(0, 1, pick.lightness, 1) }
                }
                PathAngleArc { centerX: wheel.r; centerY: wheel.r; radiusX: wheel.r; radiusY: wheel.r; sweepAngle: 360 }
            }
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: wheel.r; centerY: wheel.r; centerRadius: wheel.r; focalX: centerX; focalY: centerY
                    GradientStop { position: 0; color: Qt.hsla(0, 0, pick.lightness, 1) }
                    GradientStop { position: 1; color: Qt.hsla(0, 0, pick.lightness, 0) }
                }
                PathAngleArc { centerX: wheel.r; centerY: wheel.r; radiusX: wheel.r; radiusY: wheel.r; sweepAngle: 360 }
            }
        }
        Rectangle { anchors { fill: parent; margins: -4 } radius: width / 2; color: "transparent"; border.width: 2; border.color: wheel.activeFocus ? Cfg.text : "transparent" }
        Rectangle {
            width: 24; height: 24; radius: 12
            x: wheel.r + pick.strength * wheel.r * Math.cos(2 * Math.PI * pick.hue) - 12
            y: wheel.r - pick.strength * wheel.r * Math.sin(2 * Math.PI * pick.hue) - 12
            color: pick.now
            border { width: 3; color: "#ffffff" }
            Rectangle { anchors { fill: parent; margins: -1 } radius: 13; color: "transparent"; border.color: "#000000" }
        }
        MouseArea {
            anchors.fill: parent
            preventStealing: true   // the page must not scroll instead
            cursorShape: Qt.CrossCursor
            function at(mouse) {
                const x = mouse.x - wheel.r, y = wheel.r - mouse.y
                pick.show(Math.atan2(y, x) / (2 * Math.PI), Math.hypot(x, y) / wheel.r, pick.lightness)
            }
            onPressed: mouse => { wheel.forceActiveFocus(); at(mouse) }
            onPositionChanged: mouse => at(mouse)
            onReleased: pick.keep()
            onCanceled: Cfg.trying = ""
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 18
        Slider {
            id: light
            Layout.fillWidth: true
            Layout.maximumWidth: 330
            from: 0.25; to: 0.9; stepSize: 0.01
            value: pick.lightness
            Accessible.name: "Lightness of the colour"
            onMoved: { pick.show(pick.hue, pick.strength, value); if (!pressed) pick.keep() }
            onPressedChanged: if (!pressed) pick.keep()
            background: Rectangle {
                x: light.leftPadding; y: (light.height - height) / 2; width: light.availableWidth; height: 14; radius: 7
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.hsla(pick.hue, pick.strength, 0.25, 1) }
                    GradientStop { position: 0.385; color: Qt.hsla(pick.hue, pick.strength, 0.5, 1) }
                    GradientStop { position: 1; color: Qt.hsla(pick.hue, pick.strength, 0.9, 1) }
                }
            }
            handle: Rectangle {
                x: light.leftPadding + light.visualPosition * (light.availableWidth - width); y: (light.height - height) / 2
                width: 24; height: 24; radius: 12
                color: pick.now
                border { width: 3; color: "#ffffff" }
                Rectangle { anchors { fill: parent; margins: light.visualFocus ? -4 : -1 } radius: width / 2; color: "transparent"; border { width: light.visualFocus ? 2 : 1; color: light.visualFocus ? Cfg.text : "#000000" } }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [["", "Theme colour"], ["#5b9cf6", "Blue"], ["#7fd8ea", "Cyan"], ["#4fd09a", "Green"], ["#a78bfa", "Violet"], ["#e58fb8", "Pink"], ["#e05a5a", "Red"], ["#b8c4c0", "Grey"]]
                AbstractButton {
                    id: dot
                    required property var modelData
                    readonly property bool chosen: Cfg.accentCode === modelData[0]
                    width: 36; height: 36
                    Accessible.name: modelData[1]
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: chosen
                    onClicked: Cfg.set("accent", modelData[0])
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: Rectangle { radius: 18; color: "transparent"; border.width: dot.chosen || dot.visualFocus ? 2 : 0; border.color: Cfg.text }
                    contentItem: Item { Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: dot.modelData[0] || Cfg.themeAccent; Icon { visible: dot.chosen; anchors.centerIn: parent; name: "check"; size: 16; color: Cfg.on(parent.color) } } }
                    Tip { visible: dot.hovered; text: dot.modelData[1] }
                }
            }
        }
        Field {
            implicitWidth: 130
            text: pick.now.toString()
            Accessible.name: "Colour code"
            onEditingFinished: {
                const c = text.trim().toLowerCase()
                if (/^#[0-9a-f]{6}$/.test(c)) { if (c !== pick.now.toString()) Cfg.set("accent", c) }
                else pick.win.say("A colour code looks like #5fe0c0")
                text = Qt.binding(() => pick.now.toString())
            }
        }
    }
}
