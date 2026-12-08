import QtQuick
import QtTest
import QtQuick.VirtualKeyboard
import Mosaic.Keyboard

// A click for every key the keyboard sends, only while the option is on.
TestCase {
    name: "KeyClick"
    when: windowShown

    TextInput { id: field; width: 200; height: 40; focus: true }
    InputPanel { id: panel; width: 432; y: 300 }
    KeyClick { id: sound }

    function init() {
        field.forceActiveFocus()
        Qt.inputMethod.show()
        tryVerify(() => InputContext.priv.focus, 3000)
        sound.played = 0
    }

    function test_clicks_on_each_key() {
        KeyboardPrefs.sound = true
        InputContext.inputEngine.virtualKeyClick(Qt.Key_A, "a", 0)
        InputContext.inputEngine.virtualKeyClick(Qt.Key_Space, " ", 0)
        compare(sound.played, 2)
    }

    function test_silent_when_turned_off() {
        KeyboardPrefs.sound = false
        InputContext.inputEngine.virtualKeyClick(Qt.Key_A, "a", 0)
        compare(sound.played, 0)
        KeyboardPrefs.sound = true
    }
}
