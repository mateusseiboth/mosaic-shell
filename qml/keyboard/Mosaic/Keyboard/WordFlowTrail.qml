import QtQuick

// The finger's trail while tracing a word, in the accent colour; it fades
// once the finger lifts.
Canvas {
    id: trail

    property var points: []
    property color color: "#0050ef"

    enabled: false
    z: 10

    function show(next) {
        fade.stop()
        opacity = 1
        points = next
        requestPaint()
    }
    function hide() { fade.restart() }

    NumberAnimation on opacity { id: fade; running: false; to: 0; duration: 250 }

    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        if (points.length < 2) return
        ctx.strokeStyle = color
        ctx.lineWidth = 6
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        ctx.beginPath()
        ctx.moveTo(points[0].x, points[0].y)
        for (let i = 1; i < points.length; i++) ctx.lineTo(points[i].x, points[i].y)
        ctx.stroke()
    }
}
