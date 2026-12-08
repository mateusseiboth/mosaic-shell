import QtQuick

// Lupa (Configurações > Facilidade de acesso): two fingers tapped twice
// zoom the whole screen 2x around them, the same again zooms back out; two
// fingers dragged move the view. Lies over everything but only watches
// touches (passive grabs), so one finger still reaches the apps. The shell
// applies `factor`, `panX` and `panY` as a transform.
Item {
    id: lens

    property bool on: false
    property real factor: 1
    property real panX: 0
    property real panY: 0
    readonly property bool zoomed: factor > 1
    readonly property real zoomedFactor: 2

    onOnChanged: if (!on) reset()

    function reset() {
        factor = 1
        panX = 0
        panY = 0
    }
    function clamp(v, max) { return Math.max(0, Math.min(max, v)) }
    function clampPan() {
        panX = clamp(panX, width * (factor - 1))
        panY = clamp(panY, height * (factor - 1))
    }
    function toggle(x, y) {
        if (zoomed) { reset(); return }
        factor = zoomedFactor
        panX = x * factor - width / 2
        panY = y * factor - height / 2
        clampPan()
    }
    // The view follows the fingers: dragging right shows what is to the left.
    function panBy(dx, dy) {
        panX -= dx
        panY -= dy
        clampPan()
    }
    // Where a point of the (zoomed) screen is in the unzoomed content.
    function toContent(x, y) {
        return Qt.point((x + panX) / factor, (y + panY) / factor)
    }

    // Two fingers tapped twice: a tap is both fingers down and up again
    // quickly; two taps close together toggle the zoom.
    readonly property int tapMs: 350
    readonly property int doubleTapMs: 500
    property double lastTwoFingerTap: 0
    function twoFingerTap(time, x, y) {
        if (time - lastTwoFingerTap > doubleTapMs) {
            lastTwoFingerTap = time
            return
        }
        lastTwoFingerTap = 0
        const p = zoomed ? Qt.point(x, y) : toContent(x, y)
        toggle(p.x, p.y)
    }

    property double bothDownAt: 0
    property point between
    function track() {
        if (first.active && second.active) {
            bothDownAt = Date.now()
            between = Qt.point((first.point.position.x + second.point.position.x) / 2,
                               (first.point.position.y + second.point.position.y) / 2)
            return
        }
        if (first.active || second.active || bothDownAt === 0) return
        const now = Date.now()
        if (now - bothDownAt < tapMs) twoFingerTap(now, between.x, between.y)
        bothDownAt = 0
    }
    PointHandler { id: first; enabled: lens.on; onActiveChanged: lens.track() }
    PointHandler { id: second; enabled: lens.on; onActiveChanged: lens.track() }

    DragHandler {
        enabled: lens.on && lens.zoomed
        target: null
        minimumPointCount: 2
        maximumPointCount: 2
        property real lastX: 0
        property real lastY: 0
        onActiveChanged: { lastX = 0; lastY = 0 }
        onTranslationChanged: {
            lens.panBy(translation.x - lastX, translation.y - lastY)
            lastX = translation.x
            lastY = translation.y
        }
    }
}
