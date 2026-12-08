import QtQuick
import Mosaic.Controls

// Start: tiles packed into a 4-column grid, scrolling vertically.
//
// Editing works like the phone: hold a tile to enter edit mode (the others
// recede), drag it to move (the grid reflows), use the corner buttons to
// unpin or resize, tap outside or press Back to finish. The layout is kept
// in ~/.config/mosaic/start.json.
Flickable {
    id: start

    property var apps        // AppModel
    // Live counts per desktop id (notifications not yet seen), from the shell.
    property var counts: ({})
    // WP 8.1 metrics (×0.9): 24 px page margin, 12 px between tiles.
    property real margin: 21.6
    property real gap: 10.8
    // 4 small-tile columns (two medium tiles across), or 6 with "mostrar mais
    // blocos" (three medium tiles across, as WP 8.1).
    property int columns: 4
    readonly property real cell: (width - margin * 2 - gap * (columns - 1)) / columns
    onColumnsChanged: pack()
    // Start background (WP 8.1): tiles turn into windows onto this picture,
    // which stays put while the tiles scroll over it. "" = plain accent tiles.
    property string background: ""

    signal launch(int appIndex, string title, string icon)
    signal showAllApps()
    // The clock tile opens the alarms app.
    signal openClock()

    contentWidth: width
    contentHeight: grid.y + grid.height + 80
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.DragOverBounds
    interactive: !tileDragging

    // ---- Layout: one row per tile, in order. Packing fills row/col.
    // Roles: kind ("clock" | "app"), appId (desktop id), app (index in AppModel), size, row, col.
    ListModel { id: tiles }
    property int rows: 0

    readonly property var defaultWanted: ["phone", "calls", "contacts", "people", "messag", "chat", "camera",
        "snapshot", "photo", "loupe", "music", "calendar", "mail", "geary", "settings", "epiphany",
        "firefox", "browser", "maps", "weather", "clocks", "calculator", "nautilus", "files", "store",
        "software", "texteditor", "terminal", "ptyxis", "console"]

    function defaultLayout() {
        const ids = apps.ids
        let order = []
        // Mosaic's own apps first (e.g. our Settings over another desktop's).
        for (let i = 0; i < ids.length; i++)
            if (ids[i].startsWith("org.mosaic.")) order.push(i)
        for (const w of defaultWanted)
            for (let i = 0; i < ids.length; i++)
                if (ids[i].toLowerCase().includes(w) && !order.includes(i)) order.push(i)
        order = order.slice(0, 14)
        // Roughly the stock phone layout: medium/small mix with a wide tile now and then.
        const sizes = ["small", "small", "small", "small", "medium", "wide", "small", "small",
                       "small", "small", "medium", "small", "small", "wide"]
        const out = [{ id: "mosaic:clock", size: "medium" }]
        order.forEach((a, i) => out.push({ id: ids[a], size: sizes[i % sizes.length] }))
        return out
    }

    // Every row carries the same roles (ListModel needs that); pins keep
    // their own title, icon, command and back text.
    function makeRow(kind, appId, app, size, pin) {
        const p = pin || {}
        return { kind: kind, appId: appId, app: app, size: size || "medium", row: 0, col: 0,
                 pinTitle: p.title || "", pinIcon: p.icon || "", pinExec: p.exec || "",
                 pinBack: (p.back || []).join("\n") }
    }

    function load() {
        let saved = null
        try {
            const text = apps.loadStartLayout()
            if (text) saved = JSON.parse(text).tiles
        } catch (e) {
            console.warn("mosaic-shell: start.json unreadable, using the default layout")
        }
        const list = saved || defaultLayout()
        tiles.clear()
        for (const t of list) {
            if (t.id === "mosaic:clock") {
                tiles.append(makeRow("clock", t.id, -1, t.size))
                continue
            }
            if (t.id.startsWith("pin:")) {
                tiles.append(makeRow("pin", t.id, -1, t.size, t))
                continue
            }
            const i = apps.ids.indexOf(t.id)
            if (i < 0) continue   // uninstalled: drop it
            tiles.append(makeRow("app", t.id, i, t.size))
        }
        pack()
        if (!saved && apps.ids.length > 0) save()
    }

    property bool saving: false
    function save() {
        const out = []
        for (let i = 0; i < tiles.count; i++) {
            const t = tiles.get(i)
            const entry = { id: t.appId, size: t.size }
            if (t.kind === "pin")
                Object.assign(entry, { title: t.pinTitle, icon: t.pinIcon, exec: t.pinExec,
                                       back: t.pinBack ? t.pinBack.split("\n") : [] })
            out.push(entry)
        }
        saving = true
        apps.saveStartLayout(JSON.stringify({ version: 1, tiles: out }))
        saving = false
    }

    function spanOf(size) { return size === "small" ? [1, 1] : size === "medium" ? [2, 2] : [4, 2] }

    // First-fit packing into `columns` columns, row by row, in model order.
    function pack() {
        const used = []
        const free = (r, c) => !(used[r] && used[r][c])
        let rowsUsed = 0
        for (let i = 0; i < tiles.count; i++) {
            const [w, h] = spanOf(tiles.get(i).size)
            let done = false
            for (let r = 0; !done; r++) {
                for (let c = 0; c + w <= start.columns && !done; c++) {
                    let ok = true
                    for (let dr = 0; dr < h && ok; dr++)
                        for (let dc = 0; dc < w && ok; dc++)
                            ok = free(r + dr, c + dc)
                    if (!ok) continue
                    for (let dr = 0; dr < h; dr++) {
                        used[r + dr] = used[r + dr] || []
                        for (let dc = 0; dc < w; dc++) used[r + dr][c + dc] = true
                    }
                    tiles.setProperty(i, "row", r)
                    tiles.setProperty(i, "col", c)
                    rowsUsed = Math.max(rowsUsed, r + h)
                    done = true
                }
            }
        }
        rows = rowsUsed
    }

    // Pin requests left by apps (~/.cache/mosaic/pins): a contact, a page…
    function takePins() {
        const pins = JSON.parse(apps.takePins())
        for (const p of pins) {
            const id = "pin:" + p.name
            let known = false
            for (let i = 0; i < tiles.count; i++) if (tiles.get(i).appId === id) known = true
            if (!known) tiles.append(makeRow("pin", id, -1, "medium", p))
        }
        if (pins.length === 0) return
        pack()
        save()
        pinned(pins[pins.length - 1].title)
    }
    signal pinned(string title)
    // A pinned tile was tapped: run its command.
    signal launchPin(string exec, string title, string icon)
    Timer { interval: 2000; running: true; repeat: true; onTriggered: start.takePins() }

    // Pin from elsewhere (the app list): add as medium at the end.
    function pin(appId) {
        for (let i = 0; i < tiles.count; i++) if (tiles.get(i).appId === appId) return
        const i = apps.ids.indexOf(appId)
        if (i < 0) return
        tiles.append(makeRow("app", appId, i, "medium"))
        pack()
        save()
    }

    Connections {
        target: start.apps
        function onIdsChanged() { start.load() }
        function onStartLayoutChanged() { if (!start.saving) start.load() }
    }
    Component.onCompleted: load()

    // ---- Edit mode
    property bool editing: false
    property int selected: -1
    // A tile is being dragged in edit mode (not Flickable.dragging).
    property bool tileDragging: false

    function enterEdit(i) { editing = true; selected = i }
    function exitEdit() { editing = false; selected = -1; tileDragging = false }
    function unpin(i) {
        tiles.remove(i)
        selected = -1
        pack()
        save()
        if (tiles.count === 0) exitEdit()
    }
    function resize(i) {
        const next = { small: "medium", medium: "wide", wide: "small" }
        tiles.setProperty(i, "size", next[tiles.get(i).size] || "medium")
        pack()
        save()
    }
    // While dragging: move the tile in front of the one under the finger.
    function dragOver(cx, cy) {
        const step = cell + gap
        for (let j = 0; j < tiles.count; j++) {
            if (j === selected) continue
            const t = tiles.get(j)
            const [w, h] = spanOf(t.size)
            const x0 = t.col * step, y0 = t.row * step
            if (cx >= x0 && cx < x0 + w * step && cy >= y0 && cy < y0 + h * step) {
                tiles.move(selected, j, 1)
                selected = j
                pack()
                return
            }
        }
    }

    // ---- Turnstile: tiles swing away around the left edge, top first.
    property real turnProgress: 0   // 0 = in place, 1 = gone
    function turnstileOut() { exitEdit(); turnAnim.from = 0; turnAnim.to = 1; turnAnim.restart() }
    function turnstileIn()  { turnAnim.from = 1; turnAnim.to = 0; turnAnim.restart() }
    NumberAnimation {
        id: turnAnim
        target: start
        property: "turnProgress"
        duration: 450
    }

    // Tapping empty space ends edit mode.
    MouseArea {
        width: start.width
        height: Math.max(start.height, start.contentHeight)
        enabled: start.editing
        onClicked: start.exitEdit()
    }

    Item {
        id: grid
        x: start.margin
        y: start.margin + 24
        width: start.width - start.margin * 2
        height: start.rows * (start.cell + start.gap)

        Repeater {
            id: repeater
            model: tiles
            delegate: Tile {
                id: t
                required property string kind
                required property string appId
                required property int app
                required size
                required property int row
                required property int col
                required property int index
                required property string pinTitle
                required property string pinIcon
                required property string pinExec
                required property string pinBack

                cell: start.cell
                gap: start.gap
                x: col * (start.cell + start.gap)
                y: row * (start.cell + start.gap)
                screenX: x + grid.x
                z: dragActive ? 10 : 0

                readonly property bool isClock: kind === "clock"
                readonly property bool isPin: kind === "pin"
                readonly property var live: start.live[appId] || ({})
                title: isClock ? "Relógio" : isPin ? pinTitle : start.apps.names[app] || ""
                icon: isClock ? "" : isPin ? pinIcon : start.apps.icons[app] || ""
                glyph: isClock || isPin ? "" : start.apps.glyphs[app] || ""
                frontText: isClock ? clock.time : ""
                // Only live tiles turn over; an app tile with nothing new stays put.
                backText: size === "small" ? "" : isClock ? clock.date : isPin ? pinBack : (live.back || []).join("\n")

                // The app's own count wins over the shell's unread notifications.
                count: isClock || isPin ? 0 : (live.count || start.counts[appId] || 0)
                background: start.background
                // Where the picture's top-left corner is, in this tile's coordinates.
                backgroundOrigin: Qt.point(-(grid.x + x), -(grid.y + y - start.contentY))
                backgroundSize: Qt.size(start.width, start.height)
                editing: start.editing
                selected: start.editing && index === start.selected

                // Each tile turns within its own slice of the animation:
                // lower rows start later, so the wave runs top to bottom.
                readonly property real delay: Math.min(0.5, (y - start.contentY) / start.height * 0.4 + col * 0.03)
                turn: Math.max(0, Math.min(1, (start.turnProgress - delay) / 0.5)) * 90

                onClicked: {
                    if (start.editing) { start.selected = index; return }
                    if (isClock) { start.openClock(); return }
                    if (isPin) { start.launchPin(pinExec, title, icon); return }
                    start.launch(app, title, glyph || icon)
                }
                onPressAndHold: start.enterEdit(index)
                onDragActiveChanged: start.tileDragging = dragActive
                onDragMoved: (cx, cy) => start.dragOver(cx, cy)
            }
        }

        // Edit buttons on the selected tile: unpin (top-right), resize (bottom-right).
        Item {
            id: editButtons
            readonly property Item target: start.selected >= 0 ? repeater.itemAt(start.selected) : null
            visible: target !== null && !start.tileDragging
            x: target ? target.x : 0
            y: target ? target.y : 0
            width: target ? target.width : 0
            height: target ? target.height : 0
            z: 20

            component EditButton: Tilt {
                id: eb
                property string glyph
                width: 44; height: 44
                Rectangle {
                    anchors.centerIn: parent
                    width: 34; height: 34; radius: 17
                    color: Theme.foreground
                    border.color: Theme.background
                    border.width: 2
                    Icon {
                        anchors.centerIn: parent
                        name: eb.glyph
                        size: 18
                        color: Theme.background
                    }
                }
            }

            EditButton {
                glyph: "pin_off"
                x: parent.width - width / 2 - 6
                y: -height / 2 + 6
                onClicked: start.unpin(start.selected)
            }
            EditButton {
                glyph: "arrow_expand"
                x: parent.width - width / 2 - 6
                y: parent.height - height / 2 - 6
                onClicked: start.resize(start.selected)
            }
        }
    }

    // "All apps" arrow at the bottom, like WP 8.1.
    Tilt {
        anchors.right: parent.right
        anchors.rightMargin: start.margin - 6
        y: grid.y + grid.height + 8
        width: 48; height: 48
        opacity: (1 - start.turnProgress) * (start.editing ? 0 : 1)
        enabled: !start.editing
        onClicked: start.showAllApps()
        Rectangle {
            anchors.centerIn: parent
            width: 40; height: 40; radius: 20
            color: "transparent"
            border.color: Theme.foreground
            border.width: 2
            Icon { anchors.centerIn: parent; name: "arrow_left"; size: 20; rotation: 180 }
        }
    }

    // Live tile data by desktop id (count, back lines): any app writes
    // ~/.cache/mosaic/tiles/<desktop id>.json (see live_tiles.rs).
    property var live: ({})
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: start.live = JSON.parse(start.apps.liveTiles()) }

    // Shared clock text for the live clock tile.
    QtObject {
        id: clock
        property string time: ""
        property string date: ""
        function update() {
            const d = new Date()
            time = Qt.formatTime(d, "HH:mm")
            date = d.toLocaleDateString(Qt.locale(), "dddd\nd 'de' MMMM")
        }
    }
    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: 1000 * (60 - new Date().getSeconds())
        onTriggered: { clock.update(); interval = 1000 * (60 - new Date().getSeconds()) }
    }
}
