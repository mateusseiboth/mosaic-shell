import QtQuick
import Mosaic.Controls

// What is playing (any MPRIS player) with previous, play/pause and next,
// as in the 10 Mobile volume banner and on the lock screen.
Item {
    id: row

    property var media      // Media
    // Cover and text, or only the buttons (lock screen keeps it compact).
    property bool showCover: true

    implicitHeight: 56
    visible: media && media.available

    component RoundButton: Tilt {
        id: rb
        property string glyph
        width: 44; height: 44
        Rectangle {
            anchors.centerIn: parent
            width: 40; height: 40; radius: 20
            color: rb.pressed ? Theme.foreground : "transparent"
            border.color: Theme.foreground
            border.width: 1.5
            Icon {
                anchors.centerIn: parent
                name: rb.glyph
                size: 18
                color: rb.pressed ? Theme.background : Theme.foreground
            }
        }
    }

    Rectangle {
        id: cover
        visible: row.showCover
        width: row.showCover ? 52 : 0
        height: 52
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
        Icon { anchors.centerIn: parent; name: "music_note_2"; size: 24; visible: art.status !== Image.Ready }
        Image {
            id: art
            anchors.fill: parent
            source: row.media ? row.media.art : ""
            sourceSize: Qt.size(104, 104)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Column {
        anchors.left: cover.right
        anchors.leftMargin: row.showCover ? 12 : 0
        anchors.right: buttons.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        Text {
            width: parent.width
            text: row.media ? row.media.title : ""
            elide: Text.ElideRight
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontNormal
        }
        Text {
            width: parent.width
            visible: text.length > 0
            text: row.media ? row.media.artist : ""
            elide: Text.ElideRight
            color: Theme.subtle
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSmall
        }
    }

    Row {
        id: buttons
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        RoundButton { glyph: "previous"; onClicked: row.media.previous() }
        RoundButton { glyph: row.media && row.media.playing ? "pause" : "play"; onClicked: row.media.playPause() }
        RoundButton { glyph: "next"; onClicked: row.media.next() }
    }
}
