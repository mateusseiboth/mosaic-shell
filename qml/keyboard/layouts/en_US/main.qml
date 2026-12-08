// Windows Phone style layout for Mosaic (see qml/keyboard/README.md).
// Geometry from the Windows Phone 8 keyboard: ten keys a row, shift and
// backspace one and a half, then "&123 , 🙂 space . enter" on the bottom row.
import QtQuick
import QtQuick.Layouts
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import Mosaic.Keyboard
import QtQuick.VirtualKeyboard.Settings

KeyboardLayout {
    inputMode: InputEngine.InputMode.Latin
    keyWeight: 100

    KeyboardRow {
        FlowKey {
            key: Qt.Key_Q
            text: "q"
        }
        FlowKey {
            key: Qt.Key_W
            text: "w"
        }
        FlowKey {
            key: Qt.Key_E
            text: "e"
            alternativeKeys: "eèéêë"
        }
        FlowKey {
            key: Qt.Key_R
            text: "r"
        }
        FlowKey {
            key: Qt.Key_T
            text: "t"
        }
        FlowKey {
            key: Qt.Key_Y
            text: "y"
            alternativeKeys: "yý"
        }
        FlowKey {
            key: Qt.Key_U
            text: "u"
            alternativeKeys: "uùúûü"
        }
        FlowKey {
            key: Qt.Key_I
            text: "i"
            alternativeKeys: "iìíîï"
        }
        FlowKey {
            key: Qt.Key_O
            text: "o"
            alternativeKeys: "oòóôöõ"
        }
        FlowKey {
            key: Qt.Key_P
            text: "p"
        }
    }
    KeyboardRow {
        FillerKey { weight: 50 }
        FlowKey {
            key: Qt.Key_A
            text: "a"
            alternativeKeys: "aàáâäãå"
        }
        FlowKey {
            key: Qt.Key_S
            text: "s"
            alternativeKeys: "sß"
        }
        FlowKey {
            key: Qt.Key_D
            text: "d"
        }
        FlowKey {
            key: Qt.Key_F
            text: "f"
        }
        FlowKey {
            key: Qt.Key_G
            text: "g"
        }
        FlowKey {
            key: Qt.Key_H
            text: "h"
        }
        FlowKey {
            key: Qt.Key_J
            text: "j"
        }
        FlowKey {
            key: Qt.Key_K
            text: "k"
        }
        FlowKey {
            key: Qt.Key_L
            text: "l"
        }
        FillerKey { weight: 50 }
    }
    KeyboardRow {
        ShiftKey { weight: 150 }
        FlowKey {
            key: Qt.Key_Z
            text: "z"
        }
        FlowKey {
            key: Qt.Key_X
            text: "x"
        }
        FlowKey {
            key: Qt.Key_C
            text: "c"
            alternativeKeys: "cç"
        }
        FlowKey {
            key: Qt.Key_V
            text: "v"
        }
        FlowKey {
            key: Qt.Key_B
            text: "b"
        }
        FlowKey {
            key: Qt.Key_N
            text: "n"
            alternativeKeys: "nñ"
        }
        FlowKey {
            key: Qt.Key_M
            text: "m"
        }
        BackspaceKey { weight: 150 }
    }
    KeyboardRow {
        SymbolModeKey { weight: 200 }
        // Only with more than one language turned on (Configurações > Teclado).
        ChangeLanguageKey {
            visible: VirtualKeyboardSettings.activeLocales.length > 1
        }
        Key {
            key: Qt.Key_Comma
            text: ","
            alternativeKeys: ",;:"
        }
        // Emoji key, as on the phone: tap for 🙂, hold for the others.
        Key {
            text: "🙂"
            alternativeKeys: ["🙂", "😂", "😍", "😘", "😉", "😢", "👍", "🙏", "❤️"]
        }
        SpaceBar { weight: 300 }
        Key {
            key: Qt.Key_Period
            text: "."
            alternativeKeys: ".!?"
        }
        EnterKey { weight: 200 }
    }
}
