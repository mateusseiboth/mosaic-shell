import QtQuick
import QtTest
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Settings
import Mosaic.Keyboard

// The space bar on the real keyboard and input engine (tests/run-qml.sh
// sets up the virtual keyboard under Xvfb). The finger is played the way
// Qt's Keyboard.qml drives a flick key: press(x, y) on the key, then a key
// press unless noKeyEvent, update(x, y) while moving, and on release the key
// release unless noKeyEvent, then clicked().
TestCase {
    id: test
    name: "SpaceBar"
    width: 432; height: 700
    visible: true
    when: windowShown

    TextInput { id: field; width: 400; height: 40 }
    Item { id: elsewhere; y: 50; width: 10; height: 10 }
    InputPanel { id: panel; width: test.width; y: test.height - height }

    property var space: null

    function findSpace(item) {
        if (item.keyType === QtVirtualKeyboard.KeyType.FlickKey && item.key === Qt.Key_Space) return item
        for (const child of item.children) {
            const hit = findSpace(child)
            if (hit) return hit
        }
        return null
    }

    function init() {
        VirtualKeyboardSettings.defaultInputMethodDisabled = true
        KeyboardPrefs.doubleSpacePeriod = true
        field.text = ""
        elsewhere.forceActiveFocus()
        field.forceActiveFocus()
        Qt.inputMethod.show()
        tryVerify(() => InputContext.priv.focus, 3000)
        tryVerify(() => (test.space = findSpace(panel)) !== null, 3000)
        space.lastSpaceAt = 0
    }

    function finger(path) {
        const engine = InputContext.inputEngine
        const send = action => { if (!space.noKeyEvent) action(space.key, space.text, 0) }
        space.press(path[0], 0)
        send((k, t, m) => engine.virtualKeyPress(k, t, m, false))
        for (const x of path.slice(1)) space.update(x, 0)
        send((k, t, m) => engine.virtualKeyRelease(k, t, m))
        space.clicked()
    }

    function tapSpace() { finger([200]) }

    function type(text) { field.insert(field.cursorPosition, text) }

    function test_tap_types_a_space() {
        type("oi")
        tapSpace()
        compare(field.text, "oi ")
    }

    function test_two_quick_spaces_make_a_period() {
        type("oi")
        tapSpace()
        tapSpace()
        compare(field.text, "oi. ")
    }

    function test_slow_second_space_stays_a_space() {
        type("oi")
        tapSpace()
        space.lastSpaceAt = Date.now() - 5000
        tapSpace()
        compare(field.text, "oi  ")
    }

    function test_period_can_be_turned_off() {
        KeyboardPrefs.doubleSpacePeriod = false
        type("oi")
        tapSpace()
        tapSpace()
        compare(field.text, "oi  ")
    }

    function test_slide_left_moves_the_cursor_without_typing() {
        type("abcdef")
        const path = []
        for (let x = 300; x >= 300 - space.step * 3 - 30; x -= 5) path.push(x)
        finger(path)
        compare(field.text, "abcdef")
        verify(field.cursorPosition < 6)
        verify(field.cursorPosition >= 1)
    }

    function test_slide_back_and_forth_ends_where_the_finger_is() {
        type("abcdefghij")
        field.cursorPosition = 0
        // Out past +5 steps, then back: the cursor ends where the finger stops.
        finger([200, 230, 200 + space.step * 5.5, 230])
        compare(field.text, "abcdefghij")
        compare(field.cursorPosition, Math.trunc(30 / space.step))
    }

    function test_a_slide_does_not_count_as_a_first_space() {
        type("oi")
        finger([200, 260])
        tapSpace()
        compare(field.text, "oi ")
    }

    // With word suggestions on, the word is still being composed when the
    // first space comes; it is committed with that space.
    function test_period_with_suggestions_on() {
        VirtualKeyboardSettings.defaultInputMethodDisabled = false
        for (const c of "casa") InputContext.inputEngine.virtualKeyClick(Qt.Key_A, c, 0)
        tapSpace()
        tapSpace()
        compare(field.text.trim(), "casa.")
        compare(field.text, "casa. ")
    }

    // A real finger: press, slide, lift, through the keyboard's touch area.
    function test_real_tap_and_slide() {
        type("abcdef")
        const p = space.mapToItem(test, space.width / 2, space.height / 2)
        mousePress(test, p.x, p.y)
        mouseRelease(test, p.x, p.y)
        compare(field.text, "abcdef ")
        mousePress(test, p.x, p.y)
        for (let dx = 0; dx >= -space.step * 3 - 30; dx -= 6) mouseMove(test, p.x + dx, p.y)
        mouseRelease(test, p.x - space.step * 3 - 30, p.y)
        compare(field.text, "abcdef ")
        verify(field.cursorPosition < 7)
    }
}
