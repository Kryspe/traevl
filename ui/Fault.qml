import QtQuick
import QtQuick.Layouts
import traevl

// Lies over the engine's white page when a page couldn't be loaded, and says what went wrong.
Rectangle {
    id: fault
    required property var win
    readonly property var fail: win.view?.fail ?? null     // {code, name, url}
    readonly property var place: /^https?:\/\/(?:[^\/@]*@)?(\[[^\]]+\]|[^\/:?#]+)(?::(\d+))?/.exec(fail?.url ?? "")
    readonly property string host: place?.[1] ?? ""
    readonly property var says: explain(fail?.code ?? 0, host || "This page", fail?.name ?? "")
    property string found          // what the check of the connection says
    property bool checking: false
    onFailChanged: { found = ""; checking = false }
    color: Cfg.bg

    function explain(code, host, name) {
        switch (code) {
        case -106: return ["You are offline", "This computer isn't connected to any network."]
        case -21: return ["The network has changed", "That happens when you join another Wi-Fi or turn a VPN on. Trying again is usually enough."]
        case -105: case -137: return [`${host} can't be found`, "No site has that name, or your network can't look it up right now."]
        case -102: return [`${host} refused the connection`, "The computer is there, but nothing answers at this address. The site may be down."]
        case -7: case -118: return [`${host} didn't answer in time`, "The site may be down or overloaded, or something on the way holds it back."]
        case -100: case -101: case -324: return [`${host} hung up`, "The connection ended before the page came."]
        case -109: return [`${host} can't be reached`, "There is no way to it from this network. Perhaps it needs a VPN, or your network at home."]
        case -111: case -115: case -120: case -130: case -336: return ["The proxy doesn't answer", "Your system sends everything through a proxy, and that one can't be reached."]
        case -138: return ["The browser isn't let out", "A firewall or your system blocks this connection."]
        case -310: return ["This page goes round in circles", "It keeps sending the browser on. Deleting the cookies of this site often helps."]
        case -337: case -354: case -356: case -361: case -363: return [`${host} broke off in the middle`, "Its answer made no sense to the browser. Some sites do that to browsers they don't know."]
        case -379: return [`${host} has a problem`, "It answered with an error and nothing else. That can only be repaired there."]
        case -400: return ["This form would be sent again", "The page was the answer to something you sent. Loading it again sends that once more, so careful with orders and payments."]
        case -6: return ["There is no such file", "It was moved, renamed or deleted."]
        case -10: return ["This can't be opened", "You aren't allowed to read this file or this address."]
        }
        if (/_SSL_|_CERT_/.test(name)) return [`No safe connection to ${host}`, "The site and the browser couldn't agree on how to encrypt it. Its owner has to repair that."]
        return ["This page couldn't be loaded", ""]
    }
    Connections {
        target: Store
        enabled: fault.checking
        function onProbed(host, what) {
            if (host !== fault.host.replace(/[\[\]]/g, "")) return
            fault.checking = false
            fault.found = ({
                offline: "Your computer has no way to the internet. Look at the Wi-Fi, the cable or the VPN.",
                names: "You are connected, but the network can't look up any names. Restart the router, or the VPN if you use one.",
                unknown: `Your connection is fine. There is no site called ${host}.`,
                refused: `Your connection is fine. ${host} is there and refuses.`,
                silent: `Your connection is fine. ${host} doesn't answer.`,
                there: `${host} answers now. Try again.`
            })[what]
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 560)
        spacing: 12
        Icon { name: "world"; size: 36; color: Cfg.text3 }
        Txt { text: fault.says[0]; size: 24; font.weight: 600; Layout.fillWidth: true; wrapMode: Text.Wrap }
        Txt { visible: text !== ""; text: fault.says[1]; Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.2; color: Cfg.text2 }
        Txt { visible: text !== ""; text: fault.checking ? "Checking…" : fault.found; Layout.fillWidth: true; wrapMode: Text.Wrap; color: Cfg.accent; Accessible.role: Accessible.AlertMessage; Accessible.name: text }
        Flow {
            Layout.fillWidth: true; Layout.topMargin: 8; spacing: 10
            Btn { main: true; glyph: "refresh"; enabled: !(fault.win.view?.loading ?? false); text: !enabled ? "Trying…" : fault.fail?.code === -400 ? "Send it again" : "Try again"; onClicked: fault.win.reload() }
            Btn {
                visible: fault.host !== "" && fault.fail?.code !== -400
                enabled: !fault.checking
                text: "Check the connection"
                onClicked: { fault.found = ""; fault.checking = true; Store.probe(fault.host.replace(/[\[\]]/g, ""), Number(fault.place[2]) || (/^https/.test(fault.fail.url) ? 443 : 80)) }
            }
            Btn { visible: fault.win.view?.canBack ?? false; text: "Go back"; onClicked: fault.win.view.step(-1) }
        }
        Txt { text: fault.fail?.name ?? ""; size: 13; color: Cfg.text3; Layout.topMargin: 4 }
    }
}
