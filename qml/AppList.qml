import QtQuick
import Mosaic.Controls

// All apps (10 Mobile layout): a search box at the top, "Adicionados
// recentemente", then the alphabetical list with letter tiles. Tapping a
// letter opens the jump grid; holding an app opens its menu (pin to Start).
Item {
    id: root

    property var apps        // AppModel
    signal launch(int appIndex, string title, string icon)
    signal pin(string appId)

    readonly property bool menuOpen: menu.appIndex >= 0

    function firstRowOf(letter) {
        for (let i = 0; i < model.count; i++)
            if (model.get(i).letter === letter) return i
        return -1
    }

    function letterOf(name) {
        const c = name.normalize("NFD").charAt(0).toLowerCase()
        return (c >= "a" && c <= "z") ? c : "#"
    }

    ListModel { id: model }

    function rebuild() {
        model.clear()
        const n = apps.names
        const q = search.text.trim().toLowerCase()
        let rows = []
        for (let i = 0; i < n.length; i++) {
            if (q && !n[i].toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
                        .includes(q.normalize("NFD").replace(/[̀-ͯ]/g, "")))
                continue
            rows.push({ name: n[i], icon: apps.icons[i] || "", glyph: apps.glyphs[i] || "", appIndex: i, letter: letterOf(n[i]) })
        }
        // "#" first, then a-z; by name within a letter (accent-insensitive).
        const key = r => r.letter === "#" ? " " : r.letter
        rows.sort((a, b) => key(a).localeCompare(key(b)) || a.name.localeCompare(b.name, Qt.locale().name, { sensitivity: "base" }))
        for (const r of rows) model.append(r)
        // A rebuilt model scrolls to its first row, hiding the search box above it.
        list.positionViewAtBeginning()
    }
    Connections {
        target: root.apps
        function onNamesChanged() { root.rebuild() }
    }
    Component.onCompleted: rebuild()

    // Context menu (driver and Back use these).
    function openMenuFor(row) {
        if (row < 0 || row >= model.count) return
        const item = list.itemAtIndex(row)
        openMenuAt(model.get(row).appIndex, item)
    }
    // The menu opens under the row, or above the bottom edge when there is no room.
    function openMenuAt(appIndex, item) {
        menu.appIndex = appIndex
        const below = item ? item.mapToItem(root, 0, 0).y + item.height : root.height / 3
        menu.y = Math.min(root.height - menu.height, below)
    }
    function closeMenu() { menu.appIndex = -1 }

    // One app row: accent square with the glyph, the name; tilts when pressed.
    component AppRow: Tilt {
        id: row
        property string name
        property string icon
        property string glyph
        property int appIndex
        property int modelRow: -1
        height: 60
        onClicked: root.launch(appIndex, name, icon)
        onPressAndHold: modelRow >= 0 ? root.openMenuFor(modelRow) : root.openMenuAt(appIndex, row)

        Rectangle {
            id: badge
            x: Theme.margin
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
                anchors.centerIn: parent
                width: 26; height: 26
                source: row.glyph
                sourceSize: Qt.size(64, 64)
                visible: row.glyph.length > 0
            }
        }
        Text {
            anchors.left: badge.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: Theme.margin
            anchors.verticalCenter: parent.verticalCenter
            text: row.name
            elide: Text.ElideRight
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontMediumLarge
        }
    }
    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: 26
        model: model
        clip: true
        interactive: !root.menuOpen

        // The search box and "Adicionados recentemente" scroll with the list.
        header: Column {
            id: top
            width: ListView.view ? ListView.view.width : root.width
            spacing: 4
            // The recent apps arrive after the list: ListView keeps its first
            // row in place and the header would grow upwards, out of sight.
            onHeightChanged: list.positionViewAtBeginning()
            Item { width: 1; height: Theme.margin }
            TextBox {
                id: searchBox
                x: Theme.margin
                width: parent.width - Theme.margin * 2
                placeholder: "Pesquisar"
                onTextChanged: search.text = text
            }
            Item { width: 1; height: Theme.margin }

            // Newly installed apps, only when not searching.
            Text {
                visible: recentRepeater.count > 0 && search.text.length === 0
                x: Theme.margin
                height: 34
                verticalAlignment: Text.AlignVCenter
                text: "Adicionados recentemente"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontNormal
                font.weight: Font.DemiBold
            }
            Repeater {
                id: recentRepeater
                model: search.text.length === 0 && root.apps ? root.apps.recent : []
                delegate: AppRow {
                    required property string modelData
                    readonly property int idx: root.apps.ids.indexOf(modelData)
                    width: root.width
                    visible: idx >= 0
                    name: idx >= 0 ? root.apps.names[idx] : ""
                    icon: idx >= 0 ? (root.apps.icons[idx] || "") : ""
                    glyph: idx >= 0 ? (root.apps.glyphs[idx] || "") : ""
                    appIndex: idx
                }
            }
            Item { width: 1; height: recentRepeater.count > 0 && search.text.length === 0 ? Theme.margin : 0 }
        }

        section.property: "letter"
        section.delegate: Tilt {
            id: sec
            required property string section
            width: ListView.view.width
            height: 64
            onClicked: if (search.text.length === 0) jump.open = true
            Rectangle {
                x: Theme.margin
                anchors.verticalCenter: parent.verticalCenter
                width: 48; height: 48
                color: "transparent"
                border.color: Theme.accent
                border.width: 2
                Text {
                    anchors.left: parent.left; anchors.bottom: parent.bottom
                    anchors.margins: 4
                    text: sec.section
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLarge
                    font.weight: Font.Light
                }
            }
        }

        delegate: AppRow {
            required name
            required icon
            required glyph
            required appIndex
            required property int index
            width: ListView.view.width
            modelRow: index
        }

        footer: Item { width: 1; height: Theme.margin * 2 }
    }

    // The search text lives here so the header can be recreated freely.
    QtObject {
        id: search
        property string text: ""
        onTextChanged: root.rebuild()
    }

    // ---- Context menu for an app (hold): the list dims, the menu opens under it.
    Rectangle {
        anchors.fill: parent
        color: "#99000000"
        visible: root.menuOpen
        MouseArea { anchors.fill: parent; onClicked: root.closeMenu() }
    }
    Rectangle {
        id: menu
        property int appIndex: -1
        visible: appIndex >= 0
        width: parent.width
        height: menuColumn.height + Theme.margin * 2
        color: Theme.chrome
        z: 5
        MouseArea { anchors.fill: parent }
        Column {
            id: menuColumn
            x: Theme.pageMargin
            y: Theme.margin
            width: parent.width - Theme.pageMargin * 2
            Tilt {
                width: parent.width
                height: 48
                onClicked: {
                    const id = root.apps.ids[menu.appIndex]
                    root.closeMenu()
                    root.pin(id)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "fixar na tela inicial"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontMediumLarge
                }
            }
        }
    }

    // ---- Jump grid
    Rectangle {
        id: jump
        property bool open: false
        anchors.fill: parent
        color: Theme.light ? "#e6ffffff" : "#e6000000"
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
                delegate: Tilt {
                    id: cellRect
                    required property string modelData
                    readonly property bool has: !!jump.present[modelData]
                    width: 88; height: 88
                    tiltEnabled: has
                    onClicked: {
                        if (!has) return
                        // ListView counts a section header as part of its first
                        // item, so Beginning already shows the letter tile on top.
                        const first = root.firstRowOf(cellRect.modelData)
                        if (first >= 0) list.positionViewAtIndex(first, ListView.Beginning)
                        jump.open = false
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: cellRect.has ? Theme.accent : Theme.chrome
                    }
                    Text {
                        anchors.left: parent.left; anchors.bottom: parent.bottom
                        anchors.margins: 8
                        text: cellRect.modelData
                        color: cellRect.has ? "#ffffff" : (Theme.light ? Theme.disabled : "#555555")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontLarge
                        font.weight: Font.Light
                    }
                }
            }
        }
    }

    Keys.onEscapePressed: { if (menuOpen) closeMenu(); else jump.open = false }
}
