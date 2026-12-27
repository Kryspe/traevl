import QtQuick
import browser

// One icon from assets/icons.ttf, a small cut of Tabler Icons (MIT).
Text {
    property string name
    property int size: 18
    readonly property var codes: ({
        "arrow-left": 0xea19, "arrow-right": 0xea1f, "refresh": 0xeb13, "x": 0xeb55, "home": 0xeac1, "search": 0xeb1c,
        "lock": 0xeae2, "lock-open": 0xeae1, "world": 0xeb54, "star": 0xeb2e, "star-filled": 0xf6a6, "download": 0xea96,
        "shield": 0xeb24, "shield-off": 0xecf8, "sparkles": 0xf6d7, "settings": 0xeb20, "dots-vertical": 0xea94, "plus":
        0xeb0b, "layout-sidebar": 0xeada, "history": 0xebea, "bookmarks": 0xed08, "trash": 0xeb41, "copy": 0xea7a,
        "external-link": 0xea99, "folder": 0xeaad, "check": 0xea5e, "chevron-right": 0xea61, "chevron-down": 0xea5f,
        "palette": 0xeb01, "adjustments": 0xea03, "eye-off": 0xecf0, "code": 0xea77, "keyboard": 0xebd6, "info-circle":
        0xeac5, "cpu": 0xef8e, "key": 0xeac7, "player-stop": 0xed4a, "send": 0xeb1e, "zoom-in": 0xeb56, "zoom-out":
        0xeb57, "printer": 0xeb0e, "volume": 0xeb51, "volume-off": 0xf1c3, "pencil": 0xeb04, "moon": 0xeaf8, "sun":
        0xeb30, "bell": 0xea35, "camera": 0xea54, "puzzle": 0xeb10, "alert-triangle": 0xea06, "file": 0xeaa4, "clock":
        0xea70, "arrow-back-up": 0xeb77, "microphone": 0xeaf0, "map-pin": 0xeae8, "device-desktop": 0xea89, "help":
        0xeabf, "minus": 0xeaf2, "maximize": 0xeaea, "clipboard": 0xea6f, "pin": 0xec9c, "file-search": 0xed5d, "moon-
        stars": 0xece7, "circle-half-2": 0xeff3, "arrow-up": 0xea25, "player-play": 0xed46, "user": 0xeb4d, "player-pause": 0xed45,
        "robot": 0xf00b, "book": 0xefc5, "layout-columns": 0xead4, "bolt": 0xea38
    })
    text: codes[name] ? String.fromCodePoint(codes[name]) : ""
    font.family: "tabler-icons"
    font.pixelSize: Math.round(size * Cfg.scale)
    color: Cfg.text2
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    Accessible.ignored: true
}
