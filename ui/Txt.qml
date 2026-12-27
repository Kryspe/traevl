import QtQuick
import browser

Text {
    property int size: 15
    color: Cfg.text
    font.family: Cfg.font
    font.pixelSize: Cfg.px(size)
    textFormat: Text.PlainText
    elide: wrapMode === Text.NoWrap ? Text.ElideRight : Text.ElideNone
}
