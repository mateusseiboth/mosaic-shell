import QtQuick
import QtQuick.VirtualKeyboard

// After a traced word, its alternatives in the suggestion strip above the
// keyboard (over the word suggestions); tap one to swap the word.
Rectangle {
    id: bar

    // The keyboard (Qt's Keyboard.qml root), for its style.
    property Item keyboard: null
    readonly property var style: keyboard ? keyboard.style : null

    anchors.left: parent ? parent.left : undefined
    anchors.right: parent ? parent.right : undefined
    y: -height
    z: 5
    height: style ? style.selectionListHeight : 0
    color: style ? style.selectionListBackgroundColor : "#212021"
    readonly property bool shown: WordFlowState.alternatives.length > 0
    visible: shown

    // Taps on the strip stay here.
    MouseArea { anchors.fill: parent }

    Row {
        anchors.fill: parent
        Repeater {
            model: WordFlowState.alternatives
            delegate: Item {
                id: choice
                required property string modelData
                width: Math.round(label.implicitWidth + label.anchors.leftMargin * 2)
                height: bar.height
                Rectangle {
                    anchors.fill: parent
                    color: bar.style ? bar.style.accentColor : "#0050ef"
                    visible: tap.pressed
                }
                Text {
                    id: label
                    anchors.left: parent.left
                    anchors.leftMargin: bar.style ? Math.round(140 * bar.style.scaleHint) : 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: choice.modelData
                    color: tap.pressed ? "#ffffff" : (bar.style ? bar.style.selectionListTextColor : "#ffffff")
                    font.family: bar.style ? bar.style.fontFamily : "Selawik"
                    font.pixelSize: bar.style ? 170 * bar.style.scaleHint : 17
                }
                MouseArea {
                    id: tap
                    anchors.fill: parent
                    onClicked: WordFlowState.choose(choice.modelData)
                }
            }
        }
    }
}
