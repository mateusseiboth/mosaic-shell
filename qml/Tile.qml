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
    // Live count (unread messages, missed calls…): next to the glyph on a
    // medium or wide tile, in the corner of a small one, as on the phone.
    property int count: 0
    readonly property bool hasCount: count > 0 && frontText.length === 0
    property color tileColor: Theme.accent
    // Start background picture seen through the tile (see StartScreen).
    property string background: ""
    property point backgroundOrigin: Qt.point(0, 0)
    property size backgroundSize: Qt.size(0, 0)
    property real cell: 100
    property real gap: 6

    // Turnstile: rotation around the screen's left edge, driven by StartScreen.
    property real turn: 0
    property real screenX: x

    signal clicked()
    signal pressAndHold()
    // Edit mode (Start): the others recede, the selected one lifts and can be dragged.
    property bool editing: false
    property bool selected: false
    readonly property bool dragActive: drag.active
    signal dragMoved(real cx, real cy)
    // Editing shows every tile's front.
    onEditingChanged: if (editing) flip.flipped = false
    property real dragX: 0
    property real dragY: 0
    property point grab: Qt.point(0, 0)

    scale: editing ? (selected ? 1.04 : 0.9) : 1
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    // Reflow while editing: tiles glide to their new places.
    Behavior on x { enabled: tile.editing && !drag.active; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on y { enabled: tile.editing && !drag.active; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    readonly property int cols: size === "small" ? 1 : size === "medium" ? 2 : 4
    readonly property int rows: size === "small" ? 1 : 2
    width: cols * cell + (cols - 1) * gap
    height: rows * cell + (rows - 1) * gap

    // Tilt: lean away from the finger, sink most when pressed at the centre.
    property real nx: 0
    property real ny: 0
    readonly property real tiltMax: size === "wide" ? 5 : size === "medium" ? 8 : 11

    transform: [
        // Follows the finger while dragged.
        Translate {
            x: drag.active ? tile.dragX - tile.x : 0
            y: drag.active ? tile.dragY - tile.y : 0
        },
        Rotation {
            origin.x: tile.width / 2
            origin.y: tile.height / 2
            axis { x: 1; y: 0; z: 0 }
            angle: area.pressed ? tile.ny * tile.tiltMax : 0
            Behavior on angle { NumberAnimation { duration: 90 } }
        },
        Rotation {
            origin.x: tile.width / 2
            origin.y: tile.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: area.pressed ? -tile.nx * tile.tiltMax : 0
            Behavior on angle { NumberAnimation { duration: 90 } }
        },
        Scale {
            origin.x: tile.width / 2
            origin.y: tile.height / 2
            readonly property real depth: 1 - Math.min(1, Math.hypot(tile.nx, tile.ny))
            xScale: area.pressed ? 1 - 0.04 * depth : 1
            yScale: xScale
            Behavior on xScale { NumberAnimation { duration: 90 } }
        },
        Rotation {
            origin.x: -tile.screenX
            origin.y: tile.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: tile.turn
        }
    ]
    opacity: (tile.turn > 80 ? 0 : 1) * (editing && !selected ? 0.6 : 1)
    Behavior on opacity { enabled: tile.turn === 0; NumberAnimation { duration: 150 } }

    Flipable {
        id: flip
        anchors.fill: parent
        property bool flipped: false

        front: Rectangle {
            anchors.fill: parent
            color: tile.tileColor
            clip: tile.background.length > 0
            Image {
                visible: tile.background.length > 0
                x: tile.backgroundOrigin.x
                y: tile.backgroundOrigin.y
                width: tile.backgroundSize.width
                height: tile.backgroundSize.height
                source: tile.background.length > 0 ? "file://" + tile.background : ""
                sourceSize: Qt.size(tile.backgroundSize.width * 2, tile.backgroundSize.height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
            }
            Image {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: glyphImg.anchors.horizontalCenterOffset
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
                // Room for the count on its right.
                anchors.horizontalCenterOffset: tile.hasCount && tile.size !== "small" ? -countText.width / 2 - 4 : 0
                anchors.verticalCenterOffset: tile.size === "small" ? 0 : -8
                width: tile.size === "small" ? parent.width * 0.42 : Math.min(parent.width, parent.height) * 0.32
                height: width
                source: tile.glyph
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectFit
                visible: tile.glyph.length > 0 && tile.frontText.length === 0
            }
            Text {
                id: countText
                visible: tile.hasCount && tile.size !== "small"
                anchors.left: glyphImg.right
                anchors.leftMargin: 8
                anchors.verticalCenter: glyphImg.verticalCenter
                text: tile.count > 99 ? "99+" : tile.count
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontExtraLarge
                font.weight: Font.Light
            }
            Text {
                visible: tile.hasCount && tile.size === "small"
                anchors { right: parent.right; bottom: parent.bottom; margins: 5 }
                text: tile.count > 99 ? "99+" : tile.count
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSmall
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
            running: tile.backText.length > 0 && tile.turn === 0 && !tile.editing
            repeat: true
            // Random phase so live tiles don't flip in lockstep.
            interval: 5000 + Math.floor(Math.random() * 4000)
            onTriggered: flip.flipped = !flip.flipped
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        pressAndHoldInterval: 500
        onPressAndHold: tile.pressAndHold()
        onPressed: (m) => {
            tile.nx = Math.max(-1, Math.min(1, (m.x - width / 2) / (width / 2)))
            tile.ny = Math.max(-1, Math.min(1, (m.y - height / 2) / (height / 2)))
        }
        onClicked: tile.clicked()
    }

    DragHandler {
        id: drag
        target: null
        enabled: tile.selected
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onActiveChanged: if (active) {
            const p = tile.mapToItem(tile.parent, centroid.position.x, centroid.position.y)
            tile.grab = Qt.point(p.x - tile.x, p.y - tile.y)
            tile.dragX = tile.x
            tile.dragY = tile.y
        }
        onCentroidChanged: if (active) {
            const p = tile.mapToItem(tile.parent, centroid.position.x, centroid.position.y)
            tile.dragX = p.x - tile.grab.x
            tile.dragY = p.y - tile.grab.y
            tile.dragMoved(tile.dragX + tile.width / 2, tile.dragY + tile.height / 2)
        }
    }
}
