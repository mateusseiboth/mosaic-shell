import QtQuick
import Mosaic.Controls

// Start: tiles packed into a 4-column grid, scrolling vertically.
Flickable {
    id: start

    property var apps        // AppModel
    property real margin: 12
    property real gap: 6
    readonly property real cell: (width - margin * 2 - gap * 3) / 4

    signal launch(int appIndex, string title, string icon)
    signal showAllApps()

    contentWidth: width
    contentHeight: grid.height + margin * 2 + 80
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.DragOverBounds

    // Tile list: {kind: "clock"|"app", app: index, size}.
    property var pins: []
    property var placed: []

    function buildPins() {
        // Until pinning is configurable: a clock tile, then common apps first.
        const wanted = ["phone", "calls", "contacts", "people", "messag", "chat", "camera", "snapshot",
                        "photo", "loupe", "music", "calendar", "mail", "geary", "settings", "epiphany",
                        "firefox", "browser", "maps", "weather", "clocks", "calculator", "nautilus",
                        "files", "store", "software", "texteditor", "terminal", "ptyxis", "console"]
        const ids = apps.ids
        let order = []
        // Mosaic's own apps first (e.g. our Settings over another desktop's).
        for (let i = 0; i < ids.length; i++)
            if (ids[i].startsWith("org.mosaic.")) order.push(i)
        for (const w of wanted)
            for (let i = 0; i < ids.length; i++)
                if (ids[i].toLowerCase().includes(w) && !order.includes(i)) order.push(i)
        for (let i = 0; i < ids.length && order.length < 14; i++)
            if (!order.includes(i)) order.push(i)
        order = order.slice(0, 14)

        // Roughly the stock phone layout: medium/small mix with a wide tile now and then.
        const sizes = ["small", "small", "small", "small", "medium", "wide", "small", "small",
                       "small", "small", "medium", "small", "small", "wide"]
        let p = [{ kind: "clock", app: -1, size: "medium" }]
        order.forEach((a, i) => p.push({ kind: "app", app: a, size: sizes[i % sizes.length] }))
        pins = p
        placed = pack(p)
    }

    // First-fit packing into 4 columns, row by row.
    function pack(list) {
        const used = []
        const free = (r, c) => !(used[r] && used[r][c])
        const out = []
        for (const t of list) {
            const w = t.size === "small" ? 1 : t.size === "medium" ? 2 : 4
            const h = t.size === "small" ? 1 : 2
            let done = false
            for (let r = 0; !done; r++) {
                for (let c = 0; c + w <= 4 && !done; c++) {
                    let ok = true
                    for (let dr = 0; dr < h && ok; dr++)
                        for (let dc = 0; dc < w && ok; dc++)
                            ok = free(r + dr, c + dc)
                    if (!ok) continue
                    for (let dr = 0; dr < h; dr++) {
                        used[r + dr] = used[r + dr] || []
                        for (let dc = 0; dc < w; dc++) used[r + dr][c + dc] = true
                    }
                    out.push(Object.assign({ row: r, col: c }, t))
                    done = true
                }
            }
        }
        return out
    }

    // ---- Turnstile: tiles swing away around the left edge, top first.
    property real turnProgress: 0   // 0 = in place, 1 = gone
    function turnstileOut() { turnAnim.from = 0; turnAnim.to = 1; turnAnim.restart() }
    function turnstileIn()  { turnAnim.from = 1; turnAnim.to = 0; turnAnim.restart() }
    NumberAnimation {
        id: turnAnim
        target: start
        property: "turnProgress"
        duration: 450
    }

    Connections {
        target: start.apps
        function onIdsChanged() { start.buildPins() }
    }
    Component.onCompleted: buildPins()

    Item {
        id: grid
        x: start.margin
        y: start.margin + 24
        width: start.width - start.margin * 2
        height: {
            let rows = 0
            for (const t of start.placed) rows = Math.max(rows, t.row + (t.size === "small" ? 1 : 2))
            return rows * (start.cell + start.gap)
        }

        Repeater {
            model: start.placed
            delegate: Tile {
                id: t
                required property var modelData
                required property int index

                size: modelData.size
                cell: start.cell
                gap: start.gap
                x: modelData.col * (start.cell + start.gap)
                y: modelData.row * (start.cell + start.gap)
                screenX: x + grid.x

                readonly property bool isClock: modelData.kind === "clock"
                title: isClock ? "Relógio" : start.apps.names[modelData.app] || ""
                icon: isClock ? "" : start.apps.icons[modelData.app] || ""
                glyph: isClock ? "" : start.apps.glyphs[modelData.app] || ""
                frontText: isClock ? clock.time : ""
                backText: isClock ? clock.date : (size === "small" ? "" : title)

                // Each tile turns within its own slice of the animation:
                // lower rows start later, so the wave runs top to bottom.
                readonly property real delay: Math.min(0.5, (y - start.contentY) / start.height * 0.4 + modelData.col * 0.03)
                turn: Math.max(0, Math.min(1, (start.turnProgress - delay) / 0.5)) * 90

                onClicked: if (!isClock) start.launch(modelData.app, title, icon)
            }
        }
    }

    // "All apps" arrow at the bottom, like WP 8.1.
    Text {
        anchors.right: parent.right
        anchors.rightMargin: start.margin + 4
        y: grid.y + grid.height + 12
        text: "→"
        color: Theme.foreground
        font.pixelSize: Theme.fontLarge
        opacity: 1 - start.turnProgress
        MouseArea { anchors.fill: parent; anchors.margins: -12; onClicked: start.showAllApps() }
    }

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
    Timer { interval: 10000; running: true; repeat: true; triggeredOnStart: true; onTriggered: clock.update() }
}
