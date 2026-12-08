import QtQuick
import QtCore
import Mosaic.Controls

// Search (the navigation bar's magnifier): type to find installed apps and
// people (People's contacts), each under its own lower-case header. Tap an
// app to open it, a person to open their card.
Rectangle {
    id: search

    property var apps          // AppModel
    property bool open: false
    // For the --screenshots walk.
    property alias box: box
    signal launch(int index)
    signal openContact(string id, string name)

    function show() { open = true; box.text = ""; readContacts(); box.forceActiveFocus() }
    function hide() { open = false; box.focus = false; Qt.inputMethod.hide() }

    // Accent-insensitive, like the app list: "camera" finds "Câmera".
    function plain(t) { return (t || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "") }

    // ~/.local/share/mosaic/contacts.json (People), read when search opens.
    property var contacts: []
    function readContacts() {
        const url = StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/mosaic/contacts.json"
        const x = new XMLHttpRequest()
        try { x.open("GET", url, false); x.send() } catch (e) { contacts = []; return }
        try { contacts = (JSON.parse(x.responseText || "{}").contacts || []) } catch (e) { contacts = [] }
    }
    function nameOf(c) {
        const full = ((c.first_name || "") + " " + (c.last_name || "")).trim()
        return full || c.company || ""
    }

    // Rows for the list: {section, kind, ...}. Apps first, then people.
    readonly property var results: {
        if (!apps) return []
        const q = plain(box.text.trim())
        const appRows = []
        for (let i = 0; i < apps.names.length; i++)
            if (!q || plain(apps.names[i]).includes(q))
                appRows.push({ section: "aplicativos", kind: "app", index: i, name: apps.names[i] })
        // People only once something is typed (the whole address book is not a result).
        const peopleRows = !q ? [] : contacts
            .filter(c => plain(nameOf(c)).includes(q) || (c.phones || []).some(p => (p.number || "").replace(/\D/g, "").includes(q)))
            .map(c => ({ section: "pessoas", kind: "person", id: c.id, name: nameOf(c),
                         detail: (c.phones && c.phones[0]) ? c.phones[0].number : "" }))
        return appRows.concat(peopleRows)
    }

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
        placeholder: "aplicativos e pessoas"
        onAccepted: {
            const first = search.results[0]
            if (!first) return
            search.choose(first)
        }
    }

    function choose(row) {
        hide()
        if (row.kind === "app") launch(row.index)
        else openContact(row.id, row.name)
    }

    ListView {
        id: list
        anchors { top: box.bottom; topMargin: Theme.margin; left: parent.left; right: parent.right; bottom: parent.bottom }
        anchors.leftMargin: Theme.pageMargin
        clip: true
        model: search.results
        section.property: "section"
        section.delegate: Text {
            required property string section
            height: 44
            verticalAlignment: Text.AlignBottom
            bottomPadding: 6
            text: section
            color: Theme.accent
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontMediumLarge
        }
        delegate: Tilt {
            id: row
            required property var modelData
            readonly property bool isApp: modelData.kind === "app"
            width: ListView.view.width - Theme.pageMargin
            height: 58
            onClicked: search.choose(modelData)
            Rectangle {
                id: badge
                anchors.verticalCenter: parent.verticalCenter
                width: 44; height: 44
                color: Theme.accent
                Image {
                    anchors.centerIn: parent
                    width: 28; height: 28
                    visible: row.isApp
                    source: row.isApp ? (search.apps.glyphs[row.modelData.index] || search.apps.icons[row.modelData.index] || "") : ""
                    sourceSize: Qt.size(56, 56)
                    fillMode: Image.PreserveAspectFit
                }
                Icon { anchors.centerIn: parent; visible: !row.isApp; name: "person"; size: 26; color: "#ffffff" }
            }
            Column {
                anchors.left: badge.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: parent.width
                    text: row.modelData.name
                    elide: Text.ElideRight
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontMediumLarge
                }
                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: row.modelData.detail || ""
                    elide: Text.ElideRight
                    color: Theme.subtle
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSmall
                }
            }
        }
    }
}
