import QtQuick
import Mosaic.Controls

// "Autenticação necessária": an app asked for admin rights (polkit). Docked
// at the top like a phone message box; the password goes to polkit's helper.
Item {
    id: dlg

    property var agent        // PolkitAgent
    property string cookie
    property string message
    property string user
    readonly property bool open: cookie.length > 0

    visible: open
    function close() { cookie = ""; pass.text = ""; error.text = ""; Qt.inputMethod.hide() }
    function cancel() { if (agent && cookie) agent.cancel(cookie); close() }

    Connections {
        target: dlg.agent
        function onAsk(cookie, message, user) {
            dlg.cookie = cookie; dlg.message = message; dlg.user = user
            error.text = ""; pass.text = ""
            pass.forceActiveFocus()
        }
        function onCancelled(cookie) { if (cookie === dlg.cookie) dlg.close() }
        function onDone(cookie) { if (cookie === dlg.cookie) dlg.close() }
        function onRejected(cookie) {
            if (cookie !== dlg.cookie) return
            error.text = "Senha incorreta. Tente novamente."
            pass.text = ""
            pass.forceActiveFocus()
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#99000000"
        MouseArea { anchors.fill: parent }
    }

    Rectangle {
        width: parent.width
        height: col.height + Theme.pageMargin * 2
        color: Theme.chrome
        MouseArea { anchors.fill: parent }

        Column {
            id: col
            x: Theme.pageMargin
            y: Theme.pageMargin + 20
            width: parent.width - Theme.pageMargin * 2
            spacing: Theme.margin * 1.4

            Label { width: parent.width; text: "Autenticação necessária"; textStyle: "large" }
            Label { width: parent.width; text: dlg.message; visible: text.length > 0 }
            Label { width: parent.width; text: "Usuário: " + dlg.user; textStyle: "subtle" }
            TextBox {
                id: pass
                width: parent.width
                header: "Senha"
                echoMode: TextInput.Password
                onAccepted: if (pass.text && !dlg.agent.checking) dlg.agent.answer(dlg.cookie, pass.text)
            }
            Label { id: error; width: parent.width; color: Theme.error; textStyle: "subtle"; visible: text.length > 0 }
            ProgressBar { width: parent.width; indeterminate: true; visible: dlg.agent && dlg.agent.checking }
            Row {
                width: parent.width
                spacing: Theme.margin
                Button {
                    width: (parent.width - Theme.margin) / 2
                    text: "ok"
                    enabled: pass.text.length > 0 && !(dlg.agent && dlg.agent.checking)
                    onClicked: dlg.agent.answer(dlg.cookie, pass.text)
                }
                Button {
                    width: (parent.width - Theme.margin) / 2
                    text: "cancelar"
                    onClicked: dlg.cancel()
                }
            }
        }
    }

    Keys.onBackPressed: cancel()
    Keys.onEscapePressed: cancel()
}
