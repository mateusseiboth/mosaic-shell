import QtQuick
import QtTest
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Settings
import Mosaic.Keyboard

// Word Flow on the real keyboard. The finger is played the way Qt's
// Keyboard.qml drives a flick key (see tst_space_bar.qml).
TestCase {
    id: test
    name: "FlowKey"
    width: 432; height: 700
    visible: true
    when: windowShown

    TextInput { id: field; width: 400; height: 40 }
    Item { id: elsewhere; y: 50; width: 10; height: 10 }
    InputPanel { id: panel; width: test.width; y: test.height - height }

    property var letters: ({})
    property Item area: null

    function find(item, test) {
        if (test(item)) return item
        for (const child of item.children) {
            const hit = find(child, test)
            if (hit) return hit
        }
        return null
    }
    function collect(item, out) {
        if (item.flowLetter) out[item.text] = item
        for (const child of item.children) collect(child, out)
        return out
    }

    function init() {
        VirtualKeyboardSettings.defaultInputMethodDisabled = true
        VirtualKeyboardSettings.inputMethodHints = Qt.ImhNoAutoUppercase
        WordFlowState.enabled = true
        field.text = ""
        elsewhere.forceActiveFocus()
        field.forceActiveFocus()
        Qt.inputMethod.show()
        tryVerify(() => InputContext.priv.focus, 3000)
        tryVerify(() => (test.area = find(panel, i => i.objectName === "keyboardInputArea")) !== null, 3000)
        tryVerify(() => Object.keys(test.letters = collect(panel, {})).length === 26, 3000)
        tryVerify(() => WordFlowState.available, 5000)
        WordFlowState.dismiss()
    }

    function centre(letter) {
        const key = letters[letter]
        return key.mapToItem(area, key.width / 2, key.height / 2)
    }

    // Press on the first letter, slide through the others, lift.
    function trace(word) {
        const stops = word.split("").map(centre)
        const key = letters[word[0]]
        const engine = InputContext.inputEngine
        key.press(stops[0].x, stops[0].y)
        if (!key.noKeyEvent) engine.virtualKeyPress(key.key, key.text, 0, false)
        for (let i = 1; i < stops.length; i++) {
            const a = stops[i - 1], b = stops[i]
            for (let t = 0.2; t <= 1.0001; t += 0.2)
                key.update(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
        }
        if (!key.noKeyEvent) engine.virtualKeyRelease(key.key, key.text, 0)
        key.clicked()
    }

    function tap(letter) {
        const key = letters[letter]
        const p = centre(letter)
        key.press(p.x, p.y)
        InputContext.inputEngine.virtualKeyPress(key.key, key.text, 0, false)
        InputContext.inputEngine.virtualKeyRelease(key.key, key.text, 0)
        key.clicked()
    }

    function test_tap_types_the_letter() {
        tap("c")
        tap("a")
        compare(field.text, "ca")
        compare(WordFlowState.alternatives.length, 0)
    }

    function test_trace_types_a_word() {
        trace("casa")
        compare(field.text, "casa")
    }

    function test_trace_offers_alternatives_and_swaps() {
        trace("esta")
        verify(WordFlowState.alternatives.length > 0)
        verify(WordFlowState.bar.shown)
        const other = WordFlowState.alternatives[0]
        WordFlowState.choose(other)
        compare(field.text, other)
        verify(WordFlowState.alternatives.indexOf("esta") >= 0 || field.text === "esta")
    }

    function test_traced_words_get_a_space_between() {
        trace("casa")
        trace("bonita")
        compare(field.text, "casa bonita")
    }

    function test_typing_a_key_drops_the_alternatives() {
        trace("esta")
        tap("s")
        compare(WordFlowState.alternatives.length, 0)
    }

    function test_trace_capitalises_like_the_shift_key() {
        InputContext.priv.shiftHandler.toggleShift()
        verify(InputContext.uppercase)
        trace("casa")
        compare(field.text, "Casa")
    }

    function test_off_means_plain_keys() {
        WordFlowState.enabled = false
        trace("casa")
        compare(field.text, "c")
    }

    // With word suggestions on, the traced word is composed like a typed one
    // and the next trace commits it with a space.
    function test_with_suggestions_on() {
        VirtualKeyboardSettings.defaultInputMethodDisabled = false
        trace("casa")
        trace("bonita")
        InputContext.inputEngine.virtualKeyClick(Qt.Key_Space, " ", 0)
        compare(field.text, "casa bonita ")
    }

    // A real finger across the keys, through the keyboard's touch area.
    function test_real_finger_traces_a_word() {
        const stops = "casa".split("").map(l => letters[l].mapToItem(test, letters[l].width / 2, letters[l].height / 2))
        mousePress(test, stops[0].x, stops[0].y)
        for (let i = 1; i < stops.length; i++)
            for (let t = 0.1; t <= 1.0001; t += 0.1)
                mouseMove(test, stops[i - 1].x + (stops[i].x - stops[i - 1].x) * t, stops[i - 1].y + (stops[i].y - stops[i - 1].y) * t)
        mouseRelease(test, stops[3].x, stops[3].y)
        compare(field.text, "casa")
    }

    function test_real_tap_types_one_letter() {
        const p = letters["q"].mapToItem(test, letters["q"].width / 2, letters["q"].height / 2)
        mouseClick(test, p.x, p.y)
        compare(field.text, "q")
    }
}
