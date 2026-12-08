import QtQuick
import Mosaic.Controls

// Volume banner at the top, shown by the volume keys: level, slider and a
// mute button. Hides itself a few seconds after the last change.
Item {
    id: panel

    property var status    // SystemStatus
    property var media     // Media: what is playing, under the slider
    property bool shown: false

    function step(delta) {
        if (status) status.volumeStep(delta)
        poke()
    }
    function poke() { shown = true; hide.restart() }

    height: banner.height
    visible: banner.y > -banner.height

    Timer { id: hide; interval: 3000; onTriggered: panel.shown = false }

    Rectangle {
        id: banner
        width: parent.width
        // Not mediaRow.visible: that follows this panel's own visibility (a binding loop).
        height: 96 + (panel.media && panel.media.available ? mediaRow.height + 10 : 0)
        color: Theme.chrome
        y: panel.shown ? 0 : -height - 4
        Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }

        // Keep it open while it's being touched.
        HoverHandler { onHoveredChanged: if (hovered) hide.restart() }

        Text {
            x: Theme.pageMargin
            y: 12
            text: "mídia"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontNormal
        }
        Text {
            anchors.right: mute.left
            anchors.rightMargin: 14
            y: 12
            text: panel.status && panel.status.volume >= 0 ? (panel.status.muted ? "mudo" : panel.status.volume) : "—"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontNormal
            font.weight: Font.DemiBold
        }
        Tilt {
            id: mute
            anchors.right: parent.right
            anchors.rightMargin: Theme.pageMargin
            y: 6
            width: 36; height: 36
            onClicked: { if (panel.status) panel.status.setMute(!panel.status.muted); panel.poke() }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: panel.status && panel.status.muted ? Theme.accent : "transparent"
                border.color: Theme.foreground
                border.width: 1.5
            }
            Icon {
                anchors.centerIn: parent
                name: panel.status && panel.status.muted ? "speaker_mute" : "speaker_2"
                size: 18
                color: panel.status && panel.status.muted ? "#ffffff" : Theme.foreground
            }
        }
        MediaControls {
            id: mediaRow
            x: Theme.pageMargin
            y: 92
            width: parent.width - Theme.pageMargin * 2
            height: implicitHeight
            media: panel.media
        }
        Slider {
            x: Theme.pageMargin
            y: 46
            width: parent.width - Theme.pageMargin * 2
            from: 0; to: 100
            value: panel.status ? Math.max(0, panel.status.volume) : 0
            onMoved: { panel.status.setVolumeLevel(value / 100); panel.poke() }
        }
    }
}
