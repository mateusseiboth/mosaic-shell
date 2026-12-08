import QtQuick
import Mosaic.Controls

// First start ("vamos começar"), as on the phone: a welcome, then the accent
// colour, then Start. Shown once; `finished()` lets the shell remember it.
Rectangle {
    id: firstRun

    property bool open: false
    signal finished()

    function show() { step = 0; open = true }

    property int step: 0
    readonly property var steps: ["welcome", "accent"]

    anchors.fill: parent
    color: Theme.background
    visible: opacity > 0
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.durationNormal } }

    MouseArea { anchors.fill: parent }

    function next() {
        if (step + 1 < steps.length) { step++; return }
        open = false
        finished()
    }

    // ---- Welcome
    Item {
        anchors.fill: parent
        visible: firstRun.steps[firstRun.step] === "welcome"

        Column {
            x: Theme.pageMargin
            y: parent.height * 0.18
            width: parent.width - Theme.pageMargin * 2
            spacing: Theme.margin * 2
            Label { text: "Olá"; font.pixelSize: Theme.fontExtraExtraLarge; font.weight: Font.Light }
            Label {
                width: parent.width
                text: "Vamos preparar o seu telefone. Leva só um instante."
                textStyle: "mediumLarge"
            }
        }
    }

    // ---- Accent colour
    Item {
        anchors.fill: parent
        visible: firstRun.steps[firstRun.step] === "accent"

        Label { id: accentTitle; x: Theme.pageMargin; y: Theme.pageMargin * 2; text: "personalizar"; textStyle: "title" }
        Label {
            id: accentHeader
            x: Theme.pageMargin - 2
            anchors.top: accentTitle.bottom
            text: "cor de destaque"
            textStyle: "huge"
        }
        Grid {
            anchors.top: accentHeader.bottom
            anchors.topMargin: Theme.margin * 2
            x: Theme.pageMargin
            columns: 4
            spacing: Theme.margin
            readonly property real cell: (firstRun.width - Theme.pageMargin * 2 - spacing * 3) / 4
            Repeater {
                model: Theme.accents
                delegate: Tilt {
                    id: swatch
                    required property var modelData
                    width: parent.cell
                    height: parent.cell
                    onClicked: Theme.setAccent(modelData.color)
                    Rectangle {
                        anchors.fill: parent
                        color: swatch.modelData.color
                        border.color: Theme.foreground
                        border.width: Theme.accent.toString() === swatch.modelData.color ? 3 : 0
                    }
                }
            }
        }
    }

    AppBar {
        buttons: [
            AppBarButton {
                icon: firstRun.step + 1 < firstRun.steps.length ? "arrow_right" : "checkmark"
                text: firstRun.step + 1 < firstRun.steps.length ? "avançar" : "concluir"
                onClicked: firstRun.next()
            }
        ]
    }
}
