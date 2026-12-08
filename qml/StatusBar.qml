import QtQuick
import Mosaic.Controls

// Status bar along the top, 10 Mobile layout: signal bars, network type
// and Wi-Fi on the left; battery and clock on the right.
// Pull down from it to open the Action Center (handled in Main.qml).
Item {
    id: bar
    height: 26

    property var status        // SystemStatus
    // Opaque, so Start's tiles never scroll under the icons; Main.qml blends
    // it into the Action Center's grey while that is pulled down.
    property color background: Theme.background
    property bool clock24h: true
    // Empty signal bars and Wi-Fi arcs: the foreground, faded.
    readonly property color dim: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.35)
    property date now: new Date()
    // Ticks on the minute, so the clock never lags behind.
    Timer {
        running: true
        repeat: true
        interval: 1000 * (60 - new Date().getSeconds())
        onTriggered: { bar.now = new Date(); interval = 1000 * (60 - bar.now.getSeconds()) }
    }

    Rectangle { anchors.fill: parent; color: bar.background }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: Theme.margin
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        // Cellular: five rising bars, the empty ones dim.
        Row {
            visible: bar.status && bar.status.cellStrength >= 0 && !bar.status.noSim
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1.5
            readonly property int level: bar.status ? Math.ceil(bar.status.cellStrength / 20) : 0
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    width: 3
                    height: 3 + index * 2
                    anchors.bottom: parent.bottom
                    color: index < parent.level ? Theme.foreground : bar.dim
                }
            }
        }
        Text {
            visible: bar.status && bar.status.noSim
            anchors.verticalCenter: parent.verticalCenter
            text: "sem SIM"
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
        Text {
            visible: bar.status && bar.status.cellTech.length > 0 && !bar.status.noSim
            anchors.verticalCenter: parent.verticalCenter
            text: bar.status ? bar.status.cellTech : ""
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
        }

        // Wi-Fi: four arcs, filled up to the signal level.
        Canvas {
            id: wifi
            visible: bar.status && bar.status.wifiEnabled && bar.status.wifiStrength >= 0
            width: 16
            height: 12
            anchors.verticalCenter: parent.verticalCenter
            readonly property int level: bar.status ? Math.max(1, Math.ceil(bar.status.wifiStrength / 25)) : 0
            readonly property color lit: Theme.foreground
            onLevelChanged: requestPaint()
            onLitChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2, cy = height
                // Dot, then three arcs.
                for (let i = 0; i < 4; i++) {
                    ctx.strokeStyle = ctx.fillStyle = i < level ? lit : bar.dim
                    if (i === 0) {
                        ctx.beginPath(); ctx.arc(cx, cy - 1.5, 1.6, 0, Math.PI * 2); ctx.fill()
                    } else {
                        ctx.lineWidth = 1.6
                        ctx.beginPath()
                        ctx.arc(cx, cy, 1.5 + i * 3.4, Math.PI * 1.25, Math.PI * 1.75)
                        ctx.stroke()
                    }
                }
            }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: Theme.margin
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // Battery: outline, fill by charge, bolt while charging.
        Item {
            visible: bar.status && bar.status.battery >= 0
            width: 25
            height: 12
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                id: shell
                width: 22; height: 12
                color: "transparent"
                border.color: Theme.foreground
                border.width: 1.3
                Rectangle {
                    x: 2.5; y: 2.5
                    height: parent.height - 5
                    width: Math.max(1, (parent.width - 5) * (bar.status ? bar.status.battery : 0) / 100)
                    color: bar.status && bar.status.battery <= 15 && !bar.status.charging ? Theme.error : Theme.foreground
                }
            }
            Rectangle {
                anchors.left: shell.right
                anchors.verticalCenter: shell.verticalCenter
                width: 2; height: 5
                color: Theme.foreground
            }
            // Charging bolt, drawn so it stays monochrome.
            Canvas {
                anchors.centerIn: shell
                width: 8; height: 12
                visible: bar.status && bar.status.charging
                // The bolt in the foreground, outlined in the background.
                readonly property bool light: Theme.light
                onLightChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    c.fillStyle = light ? "#000000" : "#ffffff"
                    c.strokeStyle = light ? "#ffffff" : "#000000"
                    c.lineWidth = 1.2
                    c.beginPath()
                    c.moveTo(5.5, 0); c.lineTo(0.5, 7); c.lineTo(3.8, 7)
                    c.lineTo(2.5, 12); c.lineTo(7.5, 5); c.lineTo(4.2, 5); c.closePath()
                    c.stroke(); c.fill()
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatTime(bar.now, bar.clock24h ? "HH:mm" : "h:mm")
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
    }
}
