import QtQuick
import Mosaic.Controls

// Thin status bar along the top. Signal/battery come from D-Bus later.
Item {
    id: bar
    height: 24

    property date now: new Date()
    Timer { interval: 5000; running: true; repeat: true; onTriggered: bar.now = new Date() }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        // Signal strength bars (placeholder).
        Repeater {
            model: 5
            Rectangle {
                required property int index
                width: 3
                height: 4 + index * 2
                anchors.bottom: parent.bottom
                color: index < 4 ? Theme.foreground : "#66ffffff"
            }
        }
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.formatTime(bar.now, "HH:mm")
        color: Theme.foreground
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSmall
    }
}
