import QtQuick
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import "wordflow.js" as WordFlow

// A letter key that also starts Word Flow: tapped it types its letter and
// held it offers its accents, as any key; dragged across other letters it
// traces a word (WordFlowState).
//
// Like the space bar it registers as a flick key, so the keyboard keeps it
// pressed while the finger moves and hands it press(x, y) / update(x, y), in
// the keyboard area's coordinates; it never changes its key.
Key {
    id: letter

    keyType: QtVirtualKeyboard.KeyType.FlickKey
    showPreview: !tracing

    // Marks the keys Word Flow traces over (letters only).
    readonly property bool flowLetter: true
    property var trail: []
    property bool tracing: false

    Component.onCompleted: {
        WordFlowState.prepare(InputContext.locale)
        WordFlowState.attach(keyboard, keyboardInputArea)
    }

    function press(x, y) {
        trail = [{ x: x, y: y }]
        tracing = false
        // Flick keys get no press-and-hold from the keyboard: start it here
        // so a held vowel still opens its accents.
        if (alternativeKeys.length > 0) pressAndHoldTimer.restart()
    }

    function update(x, y) {
        trail.push({ x: x, y: y })
        if (tracing) {
            WordFlowState.drawTrail(trail)
            return
        }
        if (!WordFlowState.available || !WordFlow.isSwipe(trail, width)) return
        tracing = true
        pressAndHoldTimer.stop()
        // The letter it started on is part of the word, not typed by itself.
        noKeyEvent = true
        InputContext.inputEngine.virtualKeyCancel()
        WordFlowState.drawTrail(trail)
    }

    onClicked: {
        if (tracing) WordFlowState.finish(trail, keyCentres(), width)
        WordFlowState.endTrail()
        tracing = false
        noKeyEvent = false
    }

    // Letter -> key centre, in the keyboard area's coordinates.
    function keyCentres() {
        let root = letter
        while (root.parent && root.inputMode === undefined) root = root.parent
        const out = {}
        const visit = item => {
            if (item.flowLetter) {
                const c = item.mapToItem(keyboardInputArea, item.width / 2, item.height / 2)
                out[WordFlow.fold(item.text)] = { x: c.x, y: c.y }
            }
            for (const child of item.children) visit(child)
        }
        visit(root)
        return out
    }
}
