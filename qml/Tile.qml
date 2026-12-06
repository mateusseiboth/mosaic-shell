import QtQuick
import Mosaic.Controls

// One Start tile. Sizes in grid cells: small 1x1, medium 2x2, wide 4x2.
// When `backText` is set the tile is "live": it flips to show it now and then.
Item {
    id: tile

    property string size: "medium"
    property string title
    property string icon
    // Monochrome icon, drawn white like WP tile glyphs. Preferred over `icon`.
    property string glyph
    property string backText
    // Big text instead of the icon (e.g. the clock tile).
    property string frontText
    property color tileColor: Theme.accent
    property real cell: 100
    property real gap: 6

    // Turnstile: rotation around the screen's left edge, driven by StartScreen.
    property real turn: 0
    property real screenX: x

    signal clicked()

    readonly property int cols: size === "small" ? 1 : size === "medium" ? 2 : 4
    readonly property int rows: size === "small" ? 1 : 2
    width: cols * cell + (cols - 1) * gap
    height: rows * cell + (rows - 1) * gap

    transform: [
        // WP "tilt": press sinks the tile a little.
        Scale {
            origin.x: tile.width / 2
            origin.y: tile.height / 2
            xScale: area.pressed ? 0.96 : 1
            yScale: xScale
            Behavior on xScale { NumberAnimation { duration: 70 } }
        },
        Rotation {
            origin.x: -tile.screenX
            origin.y: tile.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: tile.turn
        }
    ]
    opacity: tile.turn > 80 ? 0 : 1

    Flipable {
        id: flip
        anchors.fill: parent
        property bool flipped: false

        front: Rectangle {
            anchors.fill: parent
            color: tile.tileColor
            Image {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: tile.size === "small" ? 0 : -8
                width: tile.size === "small" ? parent.width * 0.5 : Math.min(parent.width, parent.height) * 0.38
                height: width
                source: tile.icon
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: tile.icon.length > 0 && tile.glyph.length === 0 && tile.frontText.length === 0
            }
            Image {
                id: glyphImg
                anchors.centerIn: parent
                anchors.verticalCenterOffset: tile.size === "small" ? 0 : -8
                width: tile.size === "small" ? parent.width * 0.42 : Math.min(parent.width, parent.height) * 0.32
                height: width
                source: tile.glyph
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectFit
                visible: tile.glyph.length > 0 && tile.frontText.length === 0
            }
            Text {
                visible: tile.frontText.length > 0
                anchors { left: parent.left; top: parent.top; margins: 10 }
                text: tile.frontText
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: tile.size === "small" ? Theme.fontMedium : 44
                font.weight: Font.Light
            }
            Text {
                visible: tile.icon.length === 0 && tile.glyph.length === 0 && tile.frontText.length === 0
                anchors.centerIn: parent
                text: tile.title.charAt(0).toUpperCase()
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: tile.size === "small" ? 28 : 44
                font.weight: Font.Light
            }
            Text {
                visible: tile.size !== "small"
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
                text: tile.title
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSmall
            }
        }

        back: Rectangle {
            anchors.fill: parent
            color: Qt.darker(tile.tileColor, 1.15)
            Text {
                anchors { fill: parent; margins: 10 }
                text: tile.backText
                wrapMode: Text.Wrap
                verticalAlignment: Text.AlignBottom
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: tile.size === "small" ? Theme.fontSmall : Theme.fontMedium
                font.weight: Font.Light
            }
        }

        transform: Rotation {
            id: flipRot
            origin.x: flip.width / 2
            origin.y: flip.height / 2
            axis { x: 1; y: 0; z: 0 }
            angle: flip.flipped ? 180 : 0
            Behavior on angle { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
        }

        Timer {
            running: tile.backText.length > 0 && tile.turn === 0
            repeat: true
            // Random phase so live tiles don't flip in lockstep.
            interval: 5000 + Math.floor(Math.random() * 4000)
            onTriggered: flip.flipped = !flip.flipped
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: tile.clicked()
    }
}
