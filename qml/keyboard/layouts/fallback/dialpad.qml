// Windows Phone style phone pad (digits with their letters) for Mosaic: four wide keys a row.
import QtQuick
import QtQuick.Layouts
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import QtQuick.VirtualKeyboard.Plugins

KeyboardLayout {
    inputMethod: PlainInputMethod {}
    inputMode: InputEngine.InputMode.Numeric
    keyWeight: 100

    KeyboardColumn {
        Layout.fillWidth: true
        Layout.fillHeight: true
        KeyboardRow {
            Key {
                key: Qt.Key_1
                text: "1"
            }
            Key {
                key: Qt.Key_2
                text: "2"
                smallText: "ABC"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_3
                text: "3"
                smallText: "DEF"
                smallTextVisible: true
            }
            BackspaceKey {}
        }
        KeyboardRow {
            Key {
                key: Qt.Key_4
                text: "4"
                smallText: "GHI"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_5
                text: "5"
                smallText: "JKL"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_6
                text: "6"
                smallText: "MNO"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_Space
                text: " "
                displayText: "espaço"
                repeat: true
                showPreview: false
                functionKey: true
                highlighted: true
            }
        }
        KeyboardRow {
            Key {
                key: Qt.Key_7
                text: "7"
                smallText: "PQRS"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_8
                text: "8"
                smallText: "TUV"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_9
                text: "9"
                smallText: "WXYZ"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_Minus
                text: "-"
            }
        }
        KeyboardRow {
            Key {
                key: Qt.Key_Asterisk
                text: "*"
            }
            Key {
                key: Qt.Key_0
                text: "0"
                smallText: "+"
                smallTextVisible: true
            }
            Key {
                key: Qt.Key_NumberSign
                text: "#"
            }
            Key {
                key: Qt.Key_Period
                text: "."
            }
        }
    }
}
