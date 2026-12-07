import QtQuick
import Mosaic.Controls

// Search (the navigation bar's magnifier): type to filter the installed
// apps, tap one to open it.
Rectangle {
    id: search

    property var apps          // AppModel
    property bool open: false
    signal launch(int index)

    function show() { open = true; box.text = ""; box.forceActiveFocus() }
    function hide() { open = false; box.focus = false; Qt.inputMethod.hide() }

    color: Theme.background
    visible: open

    MouseArea { anchors.fill: parent }

    Label {
        id: title
        x: Theme.pageMargin
        y: 30
        text: "Pesquisar"
        textStyle: "title"
    }

    TextBox {
        id: box
        anchors.top: title.bottom
        anchors.topMargin: Theme.margin
        x: Theme.pageMargin
        width: parent.width - Theme.pageMargin * 2
        placeholder: "aplicativos"
        onAccepted: if (results.count > 0) { search.launch(results.model[0]); search.hide() }
    }

    ListView {
        id: results
        anchors { top: box.bottom; topMargin: Theme.margin; left: parent.left; right: parent.right; bottom: parent.bottom }
        anchors.leftMargin: Theme.pageMargin
        clip: true
        model: {
            if (!search.apps) return []
            // Accent-insensitive, like the app list: "camera" finds "Câmera".
            const plain = t => t.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
            const q = plain(box.text.trim())
            const names = search.apps.names
            const out = []
            for (let i = 0; i < names.length; i++)
                if (!q || plain(names[i]).includes(q)) out.push(i)
            return out
        }
        delegate: Tilt {
            id: row
            required property int modelData
            width: ListView.view.width - Theme.pageMargin
            height: 58
            onClicked: { search.launch(modelData); search.hide() }
            Rectangle {
                id: badge
                anchors.verticalCenter: parent.verticalCenter
                width: 44; height: 44
                color: Theme.accent
                Image {
                    anchors.centerIn: parent
                    width: 28; height: 28
                    source: search.apps.glyphs[row.modelData] || search.apps.icons[row.modelData] || ""
                    sourceSize: Qt.size(56, 56)
                    fillMode: Image.PreserveAspectFit
                }
            }
            Text {
                anchors.left: badge.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: search.apps.names[row.modelData]
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontMediumLarge
            }
        }
    }
}
