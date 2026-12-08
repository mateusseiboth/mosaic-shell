import QtQuick
import Mosaic.Controls

// On-screen navigation bar: back, start, search (WP 10 Mobile style).
// Black with white glyphs in both themes, as on the phone.
Rectangle {
    id: bar
    color: "#000000"
    height: 48

    // Sideways apps: the icons turn with them (the bar stays on its edge).
    property real iconRotation: 0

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
            Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
        }
        Item {
            id: holder
            anchors.centerIn: parent
            width: 22; height: 22
            rotation: bar.iconRotation
            Behavior on rotation { RotationAnimation { duration: Theme.durationTurnstile; direction: RotationAnimation.Shortest } }
        }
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
            Icon { anchors.centerIn: parent; name: "arrow_left"; size: 22; color: "#ffffff" }
        }

        // Start: our own mark (one wide and two small tiles), not a Microsoft logo.
        NavButton {
            onTapped: bar.home()
            Item {
                anchors.fill: parent
                Rectangle { x: 0; y: 0; width: 22; height: 10; color: "#ffffff" }
                Rectangle { x: 0; y: 12; width: 10; height: 10; color: "#ffffff" }
                Rectangle { x: 12; y: 12; width: 10; height: 10; color: "#ffffff" }
            }
        }

        NavButton {
            onTapped: bar.search()
            Icon { anchors.centerIn: parent; name: "search"; size: 22; color: "#ffffff" }
        }
    }
}
