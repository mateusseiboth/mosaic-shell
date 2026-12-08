import QtQuick
import Mosaic.Controls

// Lock screen inside the session: clock and date, a row of app icons with
// notification counts, drag up for the PIN pad. Covers everything,
// navigation bar included, like on the phone.
Item {
    id: lock

    property var session          // Session
    property var notifications    // Notifications
    property var iconFor: (id) => ""
    property bool locked: false
    property int battery: -1
    property bool charging: false
    // Picture chosen in Configurações > Tela de bloqueio ("" = accent gradient).
    property string background: ""
    property bool showNotifications: true
    property var media    // Media: music controls under the clock while something plays

    function showPin() { cover.slideTo(-height) }
    // For screenshots: the wrong-PIN state without asking PAM.
    function showRejected() { message.text = "PIN incorreto. Tente novamente."; shake.restart() }

    function lockNow() {
        callOverride = false
        cover.y = 0
        pin.text = ""
        message.text = ""
        locked = true
    }

    // A ringing call shows Telefone above the lock screen for a while.
    property bool callOverride: false
    // The lock screen just went away (Start's tiles come in, as on WP 8.1).
    signal unlockedNow()
    visible: locked && !callOverride
    focus: locked

    // Swallow every touch while locked.
    MouseArea { anchors.fill: parent; enabled: lock.visible }

    // ---- PIN page, revealed as the cover slides up.
    Rectangle {
        anchors.fill: parent
        color: Theme.background
        opacity: Math.min(1, -cover.y / (lock.height * 0.6))

        Column {
            id: form
            x: Theme.pageMargin
            width: parent.width - Theme.pageMargin * 2
            y: parent.height * 0.14
            spacing: Theme.margin * 1.5

            transform: Translate { id: shakeX }
            SequentialAnimation {
                id: shake
                loops: 2
                NumberAnimation { target: shakeX; property: "x"; to: 14; duration: 50 }
                NumberAnimation { target: shakeX; property: "x"; to: -14; duration: 80 }
                NumberAnimation { target: shakeX; property: "x"; to: 0; duration: 50 }
            }

            Label { text: lock.session ? lock.session.displayName : ""; textStyle: "large" }
            Label { text: "PIN"; textStyle: "subtle" }
            Rectangle {
                width: parent.width
                height: 48
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                TextInput {
                    id: pin
                    anchors.fill: parent
                    anchors.margins: 10
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "●"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontMedium
                    font.letterSpacing: 6
                    focus: lock.locked && cover.y < 0
                    onAccepted: lock.submit()
                }
            }
            Label {
                id: message
                width: parent.width
                color: Theme.error
                textStyle: "subtle"
                visible: text.length > 0
            }
        }

        ProgressBar {
            anchors.top: parent.top
            anchors.topMargin: 8
            width: parent.width
            indeterminate: true
            visible: lock.session && lock.session.checking
        }

        PinPad {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.pageMargin }
            onDigit: (d) => { pin.text += d; message.text = "" }
            onBackspace: pin.text = pin.text.slice(0, -1)
            onSubmit: lock.submit()
        }
    }

    function submit() {
        if (pin.text.length === 0 || !session || session.checking) return
        session.unlock(pin.text)
    }

    Connections {
        target: lock.session
        function onUnlocked() { leave.restart() }
        function onRejected() {
            message.text = "PIN incorreto. Tente novamente."
            pin.text = ""
            shake.restart()
        }
    }

    // Unlock: the whole thing fades and lifts away.
    SequentialAnimation {
        id: leave
        NumberAnimation { target: lock; property: "opacity"; to: 0; duration: Theme.durationNormal }
        ScriptAction { script: { lock.locked = false; lock.opacity = 1; pin.text = ""; lock.unlockedNow() } }
    }

    // ---- Cover: clock, date and notification icons over the accent.
    Rectangle {
        id: cover
        width: lock.width
        height: lock.height
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.darker(Theme.accent, 1.6) }
            GradientStop { position: 1.0; color: Qt.darker(Theme.accent, 3.5) }
        }
        Image {
            anchors.fill: parent
            visible: lock.background.length > 0
            source: visible ? "file://" + lock.background : ""
            sourceSize: Qt.size(lock.width * 2, lock.height * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        Column {
            anchors { left: parent.left; bottom: parent.bottom; leftMargin: Theme.pageMargin; bottomMargin: lock.height * 0.12 }
            spacing: 14

            LockClock {}

            // Charging state, and the level when it's getting low.
            Text {
                visible: lock.battery >= 0 && (lock.charging || lock.battery <= 20)
                leftPadding: 4
                text: (lock.charging ? "Carregando · " : "Bateria fraca · ") + lock.battery + "%"
                color: "#ffffff"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontNormal
            }

            MediaControls {
                width: lock.width - Theme.pageMargin * 2
                height: implicitHeight
                media: lock.media
                foreground: "#ffffff"
                subtle: "#ccffffff"
                pressedGlyph: "#000000"
            }

            // One icon per app with notifications, and how many.
            Row {
                visible: lock.showNotifications
                spacing: 18
                Repeater {
                    model: {
                        const list = lock.notifications ? JSON.parse(lock.notifications.json) : []
                        const groups = {}
                        for (const n of list) {
                            const k = n.desktop_entry || n.app
                            groups[k] = groups[k] || { key: k, icon: lock.iconFor(n.desktop_entry) || n.icon, count: 0 }
                            groups[k].count++
                        }
                        return Object.values(groups).slice(0, 5)
                    }
                    delegate: Row {
                        required property var modelData
                        spacing: 4
                        Image {
                            width: 24; height: 24
                            source: modelData.icon
                            sourceSize: Qt.size(48, 48)
                            fillMode: Image.PreserveAspectFit
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.count
                            color: "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontNormal
                        }
                    }
                }
            }
        }

        NumberAnimation on y { id: settle; running: false; duration: 250; easing.type: Easing.OutCubic }
        function slideTo(v) { settle.to = v; settle.restart() }

        MouseArea {
            anchors.fill: parent
            drag.target: cover
            drag.axis: Drag.YAxis
            drag.minimumY: -lock.height
            drag.maximumY: 0
            onPressed: settle.stop()
            onReleased: cover.slideTo(cover.y < -lock.height * 0.2 ? -lock.height : 0)
            onClicked: if (Math.abs(cover.y) < 2) hop.restart()
        }
        SequentialAnimation {
            id: hop
            NumberAnimation { target: cover; property: "y"; to: -lock.height * 0.08; duration: 150; easing.type: Easing.OutQuad }
            NumberAnimation { target: cover; property: "y"; to: 0; duration: 350; easing.type: Easing.OutBounce }
        }
    }

    // Idle on the PIN page: drop the cover back down.
    Timer {
        interval: 30000
        running: lock.locked && cover.y < 0 && !(lock.session && lock.session.checking)
        onTriggered: { pin.text = ""; message.text = ""; cover.slideTo(0) }
    }

    // Back on the PIN page returns to the cover.
    Keys.onBackPressed: cover.slideTo(0)
    Keys.onEscapePressed: cover.slideTo(0)
    // Typing on a keyboard goes straight to the PIN page.
    Keys.onPressed: (e) => { if (cover.y === 0 && e.text.length > 0) cover.slideTo(-lock.height) }
}
