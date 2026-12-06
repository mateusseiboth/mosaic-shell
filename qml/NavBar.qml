import QtQuick
import Mosaic.Controls

// On-screen navigation bar: back, start, search (WP 10 Mobile style).
Rectangle {
    id: bar
    color: "#000000"
    height: 48

    signal back()
    signal backHeld()
    signal home()
    signal search()

    component NavButton: Item {
        id: b
        signal tapped()
        signal held()
        default property alias content: holder.data
        width: bar.width / 3
        height: bar.height
        Rectangle {
            anchors.centerIn: parent
            width: 64; height: 40; radius: 20
            color: "#33ffffff"
            opacity: ma.pressed ? 1 : 0
        }
        Item { id: holder; anchors.centerIn: parent; width: 22; height: 22 }
        MouseArea {
            id: ma
            anchors.fill: parent
            onClicked: b.tapped()
            onPressAndHold: b.held()
        }
    }

    Row {
        anchors.fill: parent

        NavButton {
            onTapped: bar.back()
            onHeld: bar.backHeld()
            Text {
                anchors.centerIn: parent
                text: "←"
                color: Theme.foreground
                font.pixelSize: 24
            }
        }

        // Start: our own mark (one wide and two small tiles), not a Microsoft logo.
        NavButton {
            onTapped: bar.home()
            Item {
                anchors.fill: parent
                Rectangle { x: 0; y: 0; width: 22; height: 10; color: Theme.foreground }
                Rectangle { x: 0; y: 12; width: 10; height: 10; color: Theme.foreground }
                Rectangle { x: 12; y: 12; width: 10; height: 10; color: Theme.foreground }
            }
        }

        NavButton {
            onTapped: bar.search()
            Item {
                anchors.fill: parent
                Rectangle {
                    width: 15; height: 15; radius: 7.5
                    color: "transparent"
                    border.color: Theme.foreground
                    border.width: 2
                }
                Rectangle {
                    x: 13; y: 15; width: 9; height: 2.5
                    color: Theme.foreground
                    rotation: 45
                    transformOrigin: Item.Left
                }
            }
        }
    }
}
