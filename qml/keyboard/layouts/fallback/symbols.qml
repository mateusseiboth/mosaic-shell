// Windows Phone style layout for Mosaic (see qml/keyboard/README.md).
// Geometry from the Windows Phone 8 keyboard: ten keys a row (two pages of symbols), shift and
// backspace one and a half, then "abcd , space . enter" on the bottom row.
import QtQuick
import QtQuick.Layouts
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import Mosaic.Keyboard

KeyboardLayoutLoader {
    property bool secondPage
    onVisibleChanged: if (!visible) secondPage = false
    sourceComponent: secondPage ? page2 : page1
    Component {
        id: page1
        KeyboardLayout {
            keyWeight: 100
            KeyboardRow {
                Key {
                    key: 0x0031
                    text: "1"
                }
                Key {
                    key: 0x0032
                    text: "2"
                }
                Key {
                    key: 0x0033
                    text: "3"
                }
                Key {
                    key: 0x0034
                    text: "4"
                }
                Key {
                    key: 0x0035
                    text: "5"
                }
                Key {
                    key: 0x0036
                    text: "6"
                }
                Key {
                    key: 0x0037
                    text: "7"
                }
                Key {
                    key: 0x0038
                    text: "8"
                }
                Key {
                    key: 0x0039
                    text: "9"
                }
                Key {
                    key: 0x0030
                    text: "0"
                }
            }
            KeyboardRow {
                Key {
                    key: 0x0040
                    text: "@"
                }
                Key {
                    key: 0x0023
                    text: "#"
                }
                Key {
                    key: 0x0024
                    text: "$"
                    alternativeKeys: "$€£¥¢"
                }
                Key {
                    key: 0x0025
                    text: "%"
                    alternativeKeys: "%‰"
                }
                Key {
                    key: 0x0026
                    text: "&"
                    alternativeKeys: "&§"
                }
                Key {
                    key: 0x0028
                    text: "("
                }
                Key {
                    key: 0x0029
                    text: ")"
                }
                Key {
                    key: 0x002D
                    text: "-"
                    alternativeKeys: "-–_"
                }
                Key {
                    key: 0x2022
                    text: "•"
                }
                Key {
                    key: 0x005C
                    text: "\\"
                }
            }
            KeyboardRow {
                Key {
                    weight: 150
                    displayText: "→"
                    functionKey: true
                    highlighted: true
                    onClicked: secondPage = !secondPage
                }
                Key {
                    key: 0x0021
                    text: "!"
                    alternativeKeys: "!¡"
                }
                Key {
                    key: 0x003B
                    text: ";"
                }
                Key {
                    key: 0x003A
                    text: ":"
                }
                Key {
                    key: 0x0027
                    text: "'"
                    alternativeKeys: "'‘’"
                }
                Key {
                    key: 0x0022
                    text: "\""
                    alternativeKeys: "\"“”«»"
                }
                Key {
                    key: 0x003F
                    text: "?"
                    alternativeKeys: "?¿"
                }
                Key {
                    key: 0x002F
                    text: "/"
                }
                BackspaceKey { weight: 150 }
            }
            KeyboardRow {
                SymbolModeKey {
                    weight: 200
                    displayText: "abcd"
                }
                Key {
                    key: Qt.Key_Comma
                    text: ","
                }
                SpaceBar { weight: 400 }
                Key {
                    key: Qt.Key_Period
                    text: "."
                    alternativeKeys: ".…"
                }
                EnterKey { weight: 200 }
            }
        }
    }
    Component {
        id: page2
        KeyboardLayout {
            keyWeight: 100
            KeyboardRow {
                Key {
                    key: 0x007E
                    text: "~"
                }
                Key {
                    key: 0x0060
                    text: "`"
                }
                Key {
                    key: 0x007C
                    text: "|"
                }
                Key {
                    key: 0x00B7
                    text: "·"
                }
                Key {
                    key: 0x221A
                    text: "√"
                }
                Key {
                    key: 0x03C0
                    text: "π"
                }
                Key {
                    key: 0x00F7
                    text: "÷"
                }
                Key {
                    key: 0x00D7
                    text: "×"
                }
                Key {
                    key: 0x007B
                    text: "{"
                }
                Key {
                    key: 0x007D
                    text: "}"
                }
            }
            KeyboardRow {
                Key {
                    key: 0x20AC
                    text: "€"
                }
                Key {
                    key: 0x00A3
                    text: "£"
                }
                Key {
                    key: 0x00A5
                    text: "¥"
                }
                Key {
                    key: 0x00A2
                    text: "¢"
                }
                Key {
                    key: 0x005E
                    text: "^"
                }
                Key {
                    key: 0x00B0
                    text: "°"
                }
                Key {
                    key: 0x003D
                    text: "="
                }
                Key {
                    key: 0x002B
                    text: "+"
                }
                Key {
                    key: 0x005B
                    text: "["
                }
                Key {
                    key: 0x005D
                    text: "]"
                }
            }
            KeyboardRow {
                Key {
                    weight: 150
                    displayText: "←"
                    functionKey: true
                    highlighted: true
                    onClicked: secondPage = !secondPage
                }
                Key {
                    key: 0x005F
                    text: "_"
                }
                Key {
                    key: 0x003C
                    text: "<"
                }
                Key {
                    key: 0x003E
                    text: ">"
                }
                Key {
                    key: 0x00A7
                    text: "§"
                }
                Key {
                    key: 0x00A9
                    text: "©"
                }
                Key {
                    key: 0x00AE
                    text: "®"
                }
                Key {
                    key: 0x2122
                    text: "™"
                }
                BackspaceKey { weight: 150 }
            }
            KeyboardRow {
                SymbolModeKey {
                    weight: 200
                    displayText: "abcd"
                }
                Key {
                    key: Qt.Key_Comma
                    text: ","
                }
                SpaceBar { weight: 400 }
                Key {
                    key: Qt.Key_Period
                    text: "."
                    alternativeKeys: ".…"
                }
                EnterKey { weight: 200 }
            }
        }
    }
}
