import QtQuick
import QtQuick.Layouts
import QtWebEngine
import browser

// Signing in with a security key: plug it in, touch it, type its PIN or choose the account.
Rectangle {
    id: bar
    required property var win
    readonly property var request: win.view?.keyRequest ?? null
    readonly property int step: request?.state ?? -1
    readonly property bool pin: step === WebEngineWebAuthUxRequest.WebAuthUxState.CollectPin
    readonly property bool failed: step === WebEngineWebAuthUxRequest.WebAuthUxState.RequestFailed
    readonly property bool choose: step === WebEngineWebAuthUxRequest.WebAuthUxState.SelectAccount
    readonly property string site: request?.relyingPartyId ?? ""
    readonly property string words: {
        const S = WebEngineWebAuthUxRequest.WebAuthUxState, R = WebEngineWebAuthUxRequest.RequestFailureReason, E = WebEngineWebAuthUxRequest.PinEntryError
        if (pin) {
            const p = request.pinRequest, fresh = p.reason !== WebEngineWebAuthUxRequest.PinEntryReason.Challenge
            const wrong = ({ [E.WrongPin]: "That PIN is wrong.", [E.TooShort]: "That PIN is too short.", [E.InvalidCharacters]: "That PIN has characters the key can't take.", [E.SameAsCurrentPin]: "That is the PIN it has now.", [E.InternalUvLocked]: "The fingerprint reader is locked." })[p.error] ?? ""
            return [wrong, fresh ? `Choose a PIN for your security key, at least ${p.minPinLength} characters.` : "Type the PIN of your security key.", !fresh && p.remainingAttempts > 0 && p.remainingAttempts < 8 ? `${p.remainingAttempts} tries left.` : ""].filter(Boolean).join(" ")
        }
        if (choose) return `Which account for ${site}?`
        if (failed) return ({ [R.Timeout]: "That took too long.", [R.KeyNotRegistered]: `This key isn't registered at ${site}.`, [R.KeyAlreadyRegistered]: `This key is already registered at ${site}.`, [R.SoftPinBlock]: "Too many wrong PINs. Unplug the key, plug it in and try again.",
            [R.HardPinBlock]: "Too many wrong PINs. The key is locked and has to be reset.", [R.AuthenticatorRemovedDuringPinEntry]: "The key was unplugged.", [R.StorageFull]: "The key is full." })[request.requestFailureReason] ?? "This key can't do what the site asks for."
        return step === S.Discovery ? `${site} asks for your security key. Plug it in.` : `Touch your security key to go on at ${site}.`
    }
    visible: !!request && !win.place && step !== WebEngineWebAuthUxRequest.WebAuthUxState.NotStarted
    implicitHeight: row.implicitHeight + 16
    color: Cfg.accentSoft
    onPinChanged: { code.clear(); if (pin) code.forceActiveFocus() }
    function sendPin() { if (code.text) { request.setPin(code.text); code.clear() } }
    Connections {
        target: bar.request
        function onStateChanged(now) { if (now === WebEngineWebAuthUxRequest.WebAuthUxState.Completed || now === WebEngineWebAuthUxRequest.WebAuthUxState.Cancelled) bar.win.keyDone(bar.request) }
    }
    RowLayout {
        id: row
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
        spacing: 10
        Icon { name: bar.failed ? "alert-triangle" : "key"; color: Cfg.accent }
        Txt { text: bar.words; Layout.fillWidth: true; wrapMode: Text.Wrap }
        Flow {
            visible: bar.choose
            Layout.fillWidth: true
            spacing: 6
            Repeater { model: bar.choose ? bar.request.userNames : []; Btn { required property string modelData; text: modelData; onClicked: bar.request.setSelectedAccount(modelData) } }
        }
        Field { id: code; visible: bar.pin; Layout.preferredWidth: 170; echoMode: TextInput.Password; placeholderText: "PIN"; onAccepted: bar.sendPin() }
        Btn { visible: bar.pin; main: true; text: "Go on"; enabled: code.text !== ""; onClicked: bar.sendPin() }
        Btn { visible: bar.failed; text: "Try again"; onClicked: bar.request.retry() }
        Btn { text: bar.failed ? "Close" : "Cancel"; onClicked: { const r = bar.request; r.cancel(); bar.win.keyDone(r) } }
    }
}
