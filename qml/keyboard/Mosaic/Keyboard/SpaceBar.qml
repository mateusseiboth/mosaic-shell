import QtQuick
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import "gestures.js" as Gestures

// The space bar with the phone's two tricks: a quick second space after a
// word types ". " instead, and sliding along the bar moves the cursor.
//
// It registers as a flick key so the keyboard keeps it pressed while the
// finger moves and hands it press(x, y) / update(x, y); it never changes its
// key, so it still types a plain space when tapped.
Key {
    id: bar

    keyType: QtVirtualKeyboard.KeyType.FlickKey
    key: Qt.Key_Space
    text: " "
    displayText: ""
    showPreview: false
    highlighted: true
    keyPanelDelegate: keyboard.style ? keyboard.style.spaceKeyPanel : undefined

    property real startX: 0
    property int movedSteps: 0
    property bool dragging: false
    property bool periodPending: false
    property double lastSpaceAt: 0

    // One cursor step per this many pixels of finger travel.
    readonly property real step: width / 12

    function textBeforeCursor() {
        return InputContext.surroundingText.slice(0, InputContext.cursorPosition)
    }
    function click(qtKey, text) {
        InputContext.inputEngine.virtualKeyClick(qtKey, text, 0)
    }

    function press(x, y) {
        startX = x
        movedSteps = 0
        dragging = false
        const elapsed = lastSpaceAt > 0 ? Date.now() - lastSpaceAt : -1
        periodPending = KeyboardPrefs.doubleSpacePeriod
            && Gestures.isDoubleSpacePeriod(textBeforeCursor(), elapsed)
        // Neither the period nor a drag types the space itself.
        noKeyEvent = periodPending
    }

    function update(x, y) {
        const dx = x - startX
        if (!dragging && !Gestures.isCursorDrag(dx)) return
        if (!dragging) {
            dragging = true
            periodPending = false
            noKeyEvent = true
            InputContext.inputEngine.virtualKeyCancel()
            // A word still being composed is kept as typed.
            InputContext.commit()
        }
        const steps = Gestures.cursorSteps(dx, step)
        const qtKey = steps > movedSteps ? Qt.Key_Right : Qt.Key_Left
        for (let i = Math.abs(steps - movedSteps); i > 0; i--) click(qtKey, "")
        movedSteps = steps
    }

    onClicked: {
        const typedSpace = !dragging && !periodPending
        if (periodPending) {
            click(Qt.Key_Backspace, "")
            click(Qt.Key_Period, ".")
            click(Qt.Key_Space, " ")
        }
        lastSpaceAt = typedSpace ? Date.now() : 0
        dragging = false
        periodPending = false
        noKeyEvent = false
    }
}
