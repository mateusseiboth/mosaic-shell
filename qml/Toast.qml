import QtQuick
import Mosaic.Controls

// Toast: a banner that drops from the top when a notification arrives.
// Tap to open, swipe right (or up) to dismiss; it leaves on its own after a while.
Item {
    id: toast

    property int nid: -1
    property string app
    property string summary
    property string body
    property string icon
    property bool shown: false

    signal tapped(int id)
    signal dismissed(int id)

    function show(id, a, s, b, i) {
        nid = id; app = a; summary = s; body = b; icon = i
        shown = true
        hide.restart()
    }

    height: banner.height
    visible: banner.y > -banner.height

    Timer { id: hide; interval: 5000; onTriggered: toast.shown = false }

    Rectangle {
        id: banner
        width: parent.width
        height: Math.max(64, col.height + 20)
        color: Theme.chromeLight
        y: toast.shown ? 0 : -height - 4
        x: drag.active ? Math.max(0, drag.translation.x) : 0
        Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }

        Rectangle {
            id: iconBox
            x: Theme.margin
            anchors.verticalCenter: parent.verticalCenter
            width: 36; height: 36
            color: Theme.accent
            Image {
                anchors.centerIn: parent
                width: 24; height: 24
                source: toast.icon
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
            }
        }
        Column {
            id: col
            anchors.left: iconBox.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: Theme.margin
            anchors.verticalCenter: parent.verticalCenter
            Text {
                width: parent.width
                text: toast.summary || toast.app
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontNormal
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: toast.body
                visible: text.length > 0
                maximumLineCount: 2
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSmall
            }
        }

        TapHandler { onTapped: { toast.shown = false; toast.tapped(toast.nid) } }
        DragHandler {
            id: drag
            target: null
            onActiveChanged: if (!active) {
                if (translation.x > banner.width * 0.3 || translation.y < -20) {
                    toast.shown = false
                    toast.dismissed(toast.nid)
                }
            }
        }
    }
}
