import QtQuick
import Mosaic.Controls

// "Deslize para baixo para desligar": holding the power key drops a curtain
// from the top; drag it all the way down to power off. Tap below it, press
// back, or wait, to cancel.
Item {
    id: curtain

    property bool shown: false
    signal powerOff()
    signal restart()
    signal logout()

    function show() {
        sheet.y = -height + peek
        shown = true
        cancel.restart()
    }
    function hide() { shown = false }

    readonly property real peek: height * 0.28
    visible: shown

    Rectangle {
        anchors.fill: parent
        color: Theme.background
        opacity: 0.85
        MouseArea { anchors.fill: parent; onClicked: curtain.hide() }
    }

    Rectangle {
        id: sheet
        width: parent.width
        height: parent.height
        y: -height + curtain.peek
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.darker(Theme.accent, 3.5) }
            GradientStop { position: 1.0; color: Qt.darker(Theme.accent, 1.6) }
        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 30
            spacing: 6
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "deslize para baixo para desligar"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontMediumLarge
                font.weight: Font.Light
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "↓"
                color: Theme.foreground
                font.pixelSize: Theme.fontLarge
                SequentialAnimation on anchors.verticalCenterOffset {
                    running: curtain.shown
                    loops: Animation.Infinite
                    NumberAnimation { from: 0; to: 6; duration: 500; easing.type: Easing.InOutQuad }
                    NumberAnimation { from: 6; to: 0; duration: 500; easing.type: Easing.InOutQuad }
                }
            }
        }

        NumberAnimation on y { id: settle; running: false; duration: 250; easing.type: Easing.OutCubic }

        MouseArea {
            anchors.fill: parent
            drag.target: sheet
            drag.axis: Drag.YAxis
            drag.minimumY: -curtain.height + curtain.peek
            drag.maximumY: 0
            onPressed: { settle.stop(); cancel.stop() }
            onReleased: {
                if (sheet.y > -curtain.height * 0.35) {
                    settle.to = 0
                    settle.restart()
                    curtain.powerOff()
                } else {
                    settle.to = -curtain.height + curtain.peek
                    settle.restart()
                    cancel.restart()
                }
            }
        }
    }

    // Under the curtain: restart, or leave the session (back to the login screen).
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.pageMargin * 2
        spacing: Theme.pageMargin
        visible: sheet.y < -curtain.height * 0.5
        Repeater {
            model: [["reiniciar", "arrow_rotate_clockwise"], ["sair", "arrow_left"]]
            delegate: Tilt {
                id: opt
                required property var modelData
                width: 120; height: 96
                onClicked: { curtain.hide(); if (opt.modelData[0] === "reiniciar") curtain.restart(); else curtain.logout() }
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 52; height: 52; radius: 26
                        color: "transparent"
                        border.color: Theme.foreground
                        border.width: 2
                        Icon { anchors.centerIn: parent; name: opt.modelData[1]; size: 24 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: opt.modelData[0]
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontNormal
                    }
                }
            }
        }
    }

    Timer { id: cancel; interval: 10000; onTriggered: curtain.hide() }

    Keys.onBackPressed: hide()
    Keys.onEscapePressed: hide()
}
