import QtQuick
import QtMultimedia
import Mosaic.Controls

// Alarm and calendar reminder banner (WP 8.1): an accent panel at the top,
// over everything, lock screen included. Alarms loop their sound until
// "adiar" or "descartar"; a reminder chimes once. Several due at once wait
// in a queue and show one after the other.
Item {
    id: banner

    // Default snooze, from the alarms app's settings.
    property int snoozeMinutes: 10
    readonly property bool shown: current !== null
    property var current: null
    property var queue: []

    signal woke()

    // {kind: "alarm"|"reminder", title, detail, sound}
    function ring(item) {
        if (current) { queue = queue.concat([item]); return }
        current = item
        snoozeChoice.value = snoozeMinutes
        woke()
        player.source = item.sound || defaultSound(item.kind)
        player.loops = item.kind === "alarm" ? MediaPlayer.Infinite : 1
        player.play()
    }
    function defaultSound(kind) {
        const sounds = {
            alarm: "file:///usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
            reminder: "file:///usr/share/sounds/freedesktop/stereo/complete.oga",
        }
        return sounds[kind] || sounds.reminder
    }
    function next() {
        player.stop()
        current = null
        if (queue.length === 0) return
        const [first, ...rest] = queue
        queue = rest
        ring(first)
    }
    function dismiss() { next() }
    function snooze() {
        const item = current
        const later = Qt.createQmlObject("import QtQuick; Timer { repeat: false }", banner)
        later.interval = snoozeChoice.value * 60 * 1000
        later.triggered.connect(() => { banner.ring(item); later.destroy() })
        later.start()
        next()
    }

    MediaPlayer {
        id: player
        audioOutput: AudioOutput { volume: 1.0 }
    }

    anchors.fill: parent
    visible: panel.y > -panel.height

    // The rest of the screen dims; touches stay with the banner.
    Rectangle {
        anchors.fill: parent
        color: "#99000000"
        opacity: banner.shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.durationNormal } }
        MouseArea { anchors.fill: parent }
    }

    Rectangle {
        id: panel
        width: parent.width
        height: content.height + Theme.pageMargin * 2
        // Accent in both themes: everything on it is white.
        color: Theme.accent
        y: banner.shown ? 0 : -height - 4
        Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }

        Column {
            id: content
            x: Theme.pageMargin
            y: Theme.pageMargin + 20
            width: parent.width - Theme.pageMargin * 2
            spacing: Theme.margin

            Row {
                spacing: 10
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: banner.current && banner.current.kind === "reminder" ? "calendar" : "clock_alarm"
                    size: 24
                    color: "#ffffff"
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: banner.current && banner.current.kind === "reminder" ? "Lembrete" : "Alarme"
                    textStyle: "mediumLarge"
                    color: "#ffffff"
                    font.weight: Font.DemiBold
                }
            }
            Label {
                width: parent.width
                text: banner.current ? banner.current.title : ""
                textStyle: "extraLarge"
                color: "#ffffff"
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Label {
                width: parent.width
                visible: text.length > 0
                text: banner.current ? banner.current.detail : ""
                color: "#ffffff"
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            // "adiar por": the snooze length, tap to step through the choices.
            QtObject {
                id: snoozeChoice
                property int value: 10
                readonly property var choices: [5, 10, 15, 20, 30, 60]
                function step() {
                    const i = choices.indexOf(value)
                    value = choices[(i + 1) % choices.length]
                }
            }
            Column {
                width: parent.width
                spacing: 2
                Label { text: "adiar por"; textStyle: "subtle"; color: "#ffffff"; opacity: 0.8 }
                Tilt {
                    width: parent.width
                    height: 44
                    onClicked: snoozeChoice.step()
                    Rectangle {
                        anchors.fill: parent
                        color: "transparent"
                        border.color: "#ffffff"
                        border.width: 2
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 10
                            text: snoozeChoice.value === 60 ? "1 hora" : snoozeChoice.value + " minutos"
                            textStyle: "mediumLarge"
                            color: "#ffffff"
                        }
                    }
                }
            }

            Row {
                width: parent.width
                spacing: Theme.margin
                Button {
                    width: (parent.width - Theme.margin) / 2
                    text: "adiar"
                    foreground: "#ffffff"
                    pressedText: Theme.accent
                    onClicked: banner.snooze()
                }
                Button {
                    width: (parent.width - Theme.margin) / 2
                    text: "descartar"
                    foreground: "#ffffff"
                    pressedText: Theme.accent
                    onClicked: banner.dismiss()
                }
            }
        }
    }

    Keys.onBackPressed: banner.dismiss()
}
