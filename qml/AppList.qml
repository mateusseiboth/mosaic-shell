import QtQuick
import Mosaic.Controls

// All apps: alphabetical list with letter headers. Tapping a header opens
// the jump grid to go straight to another letter.
Item {
    id: root

    property var apps        // AppModel
    signal launch(int appIndex, string title, string icon)

    function letterOf(name) {
        const c = name.normalize("NFD").charAt(0).toLowerCase()
        return (c >= "a" && c <= "z") ? c : "#"
    }

    ListModel { id: model }

    function rebuild() {
        model.clear()
        const n = apps.names
        let rows = []
        for (let i = 0; i < n.length; i++)
            rows.push({ name: n[i], icon: apps.icons[i] || "", glyph: apps.glyphs[i] || "", appIndex: i, letter: letterOf(n[i]) })
        // "#" first, then a-z; by name within a letter (accent-insensitive).
        const key = r => r.letter === "#" ? " " : r.letter
        rows.sort((a, b) => key(a).localeCompare(key(b)) || a.name.localeCompare(b.name, Qt.locale().name, { sensitivity: "base" }))
        for (const r of rows) model.append(r)
    }
    Connections {
        target: root.apps
        function onNamesChanged() { root.rebuild() }
    }
    Component.onCompleted: rebuild()

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: 24 + 12
        model: model
        clip: true

        section.property: "letter"
        section.delegate: Item {
            required property string section
            width: ListView.view.width
            height: 64
            Rectangle {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 48; height: 48
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                Text {
                    anchors.left: parent.left; anchors.bottom: parent.bottom
                    anchors.margins: 4
                    text: section
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontMedium
                }
            }
            MouseArea { anchors.fill: parent; onClicked: jump.open = true }
        }

        delegate: Item {
            id: row
            required property string name
            required property string icon
            required property string glyph
            required property int appIndex
            width: ListView.view.width
            height: 60

            Rectangle {
                id: badge
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 48; height: 48
                color: Theme.accent
                Image {
                    anchors.centerIn: parent
                    width: 30; height: 30
                    source: row.icon
                    sourceSize: Qt.size(64, 64)
                    fillMode: Image.PreserveAspectFit
                    visible: row.icon.length > 0 && row.glyph.length === 0
                }
                Image {
                    id: rowGlyph
                    anchors.centerIn: parent
                    width: 26; height: 26
                    source: row.glyph
                    sourceSize: Qt.size(64, 64)
                    visible: row.glyph.length > 0
                }
            }
            Text {
                anchors.left: badge.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: row.name
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontMedium
            }
            scale: tap.pressed ? 0.97 : 1
            MouseArea {
                id: tap
                anchors.fill: parent
                onClicked: root.launch(row.appIndex, row.name, row.icon)
            }
        }
    }

    // ---- Jump grid
    Rectangle {
        id: jump
        property bool open: false
        anchors.fill: parent
        color: "#e6000000"
        visible: opacity > 0
        opacity: open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        MouseArea { anchors.fill: parent; onClicked: jump.open = false }

        readonly property var present: {
            let s = {}
            for (let i = 0; i < model.count; i++) s[model.get(i).letter] = true
            return s
        }

        Grid {
            anchors.centerIn: parent
            columns: 4
            spacing: 8
            Repeater {
                model: "#abcdefghijklmnopqrstuvwxyz".split("")
                delegate: Rectangle {
                    id: cellRect
                    required property string modelData
                    readonly property bool has: !!jump.present[modelData]
                    width: 88; height: 88
                    color: has ? Theme.accent : Theme.chrome
                    Text {
                        anchors.left: parent.left; anchors.bottom: parent.bottom
                        anchors.margins: 8
                        text: cellRect.modelData
                        color: cellRect.has ? Theme.foreground : "#555"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontLarge
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: cellRect.has
                        onClicked: {
                            for (let i = 0; i < model.count; i++)
                                if (model.get(i).letter === cellRect.modelData) {
                                    list.positionViewAtIndex(i, ListView.Beginning)
                                    // Leave room for the section header above the first app.
                                    list.contentY -= 64
                                    break
                                }
                            jump.open = false
                        }
                    }
                }
            }
        }
    }
}
