import QtQuick
import Mosaic.Controls
import QtQuick.Window
import QtCore
import QtQuick.VirtualKeyboard
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import Mosaic.Shell

// The shell is the Wayland compositor: apps are its clients, and their
// windows are QML items we can animate (turnstile in, back to Start...).
WaylandCompositor {
    id: comp
    socketName: "mosaic-0"

    AppModel {
        id: apps
        // Not installed or crashed at start: don't leave the splash up.
        onLaunchFailed: (id) => {
            console.info("mosaic-shell: app failed to start:", id)
            if (shell.mode === "launching" && shell.pendingId === id) shell.goHome()
        }
    }
    SystemStatus { id: sysStatus }
    Session { id: session }
    PolkitAgent { id: polkitAgent }

    // Shell preferences shared with Settings: ~/.config/mosaic/shell.ini
    //   screen_timeout = seconds before the screen turns off (0 = never)
    //   quiet          = do not disturb (no toasts)
    // Re-read every few seconds so a change made in Settings applies at once.
    QtObject {
        id: prefs
        readonly property string url: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/mosaic/shell.ini"
        property int screenTimeout: 60
        property bool quiet: false
        function read() {
            const x = new XMLHttpRequest()
            try { x.open("GET", url, false); x.send() } catch (e) { return }
            const t = x.responseText || ""
            const m = /screen_timeout=(\d+)/.exec(t)
            if (m) screenTimeout = parseInt(m[1])
            const q = /quiet=(true|false)/.exec(t)
            if (q) quiet = q[1] === "true"
        }
        function write() {
            store.screen_timeout = screenTimeout
            store.quiet = quiet
            store.sync()
        }
        property Settings store: Settings {
            location: prefs.url
            category: "shell"
            property int screen_timeout: 60
            property bool quiet: false
        }
        property Timer poll: Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: prefs.read() }
    }
    Notifications {
        id: notes
        onArrived: (id, app, summary, body, icon) => {
            if (actionCenter.isOpen || prefs.quiet) return
            const n = JSON.parse(json).find(x => x.id === id)
            toast.show(id, app, summary, body, (n && shell.iconFor(n.desktop_entry)) || icon)
        }
    }

    // Open windows: {shellSurface, toplevel}.
    ListModel { id: windows }

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            console.info("mosaic-shell: window opened:", toplevel.appId || "(app id not set yet)")
            toplevel.appIdChanged.connect(() => {
                console.info("mosaic-shell: app id:", toplevel.appId)
                // Android apps open as small freeform windows: fit them.
                if (toplevel.appId.startsWith("waydroid.")) apps.fitWaydroid()
            })
            // Every app stays full screen, as on the phone: a request to leave
            // the maximized state (e.g. a GTK title bar button) is answered by
            // maximizing again; minimize means "back to Start"; real fullscreen
            // (video) is allowed and returns to maximized afterwards.
            const fill = () => shell.clientSize()
            toplevel.unsetMaximized.connect(() => toplevel.sendMaximized(fill()))
            toplevel.unsetFullscreen.connect(() => toplevel.sendMaximized(fill()))
            toplevel.setFullscreen.connect(() => toplevel.sendFullscreen(fill()))
            toplevel.setMinimized.connect(() => shell.goHome())
            toplevel.maximizedChanged.connect(() => {
                if (!toplevel.maximized && !toplevel.fullscreen) toplevel.sendMaximized(fill())
            })
            toplevel.sendMaximized(shell.clientSize())
            // Diagnostics: what the shell asked for and what the app did.
            const surf = xdgSurface.surface
            const report = () => console.info("mosaic-shell: geometry", toplevel.appId,
                "win", win.width + "x" + win.height, "dpr", win.screen ? win.screen.devicePixelRatio : "?",
                "k", design.k.toFixed(3), "asked", shell.clientSize().width + "x" + shell.clientSize().height,
                "got", surf.destinationSize.width + "x" + surf.destinationSize.height,
                "geometry", xdgSurface.windowGeometry.width + "x" + xdgSurface.windowGeometry.height,
                "buffer", surf.bufferSize.width + "x" + surf.bufferSize.height, "scale", surf.bufferScale)
            surf.destinationSizeChanged.connect(report)
            // GTK sizes its first frame from the monitor, ignoring the first
            // configure; answer any mismatch by asking again (a few times).
            // Compare the window geometry the app declares (xdg), not the
            // buffer: Waydroid draws a 1x1 buffer stretched to the output, and
            // resending to it rebuilds its display and window in a loop.
            let retries = 0
            surf.destinationSizeChanged.connect(() => {
                const want = shell.clientSize()
                const geo = xdgSurface.windowGeometry
                const got = geo.width > 0 ? Qt.size(geo.width, geo.height) : surf.destinationSize
                if (got.width > 0 && !toplevel.fullscreen && retries < 4
                        && (got.width !== want.width || got.height !== want.height)) {
                    retries++
                    toplevel.sendMaximized(want)
                }
            })
            windows.append({ shellSurface: xdgSurface, toplevel: toplevel })
            shell.showWindow(windows.count - 1)
        }
    }

    // On-screen keyboard for apps: they ask for text input over these
    // protocols and the shell's keyboard (below) types into them.
    TextInputManager {}
    QtTextInputMethodManager {}
    // text-input-v3 (GTK) needs Qt 6.12's QtWayland; load it when present.
    Component.onCompleted: {
        try {
            Qt.createQmlObject("import QtWayland.Compositor; TextInputManagerV3 {}", comp)
        } catch (e) {
            console.info("mosaic-shell: no text-input-v3 in this Qt; GTK apps get no keyboard")
        }
    }

    // Ask clients to leave decorations to us (we draw none: apps are full screen).
    XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }

    // xdg-output: tell apps the monitor is the app area (between the status
    // bar and the navigation bar), so GTK and Waydroid size themselves to it.
    XdgOutputManagerV1 {
    WaylandOutput {
        id: output
        sizeFollowsWindow: true
        XdgOutputV1 {
            name: "DSI-1"
            logicalPosition: Qt.point(0, Math.round(status.height * design.k))
            logicalSize: shell.baseClientSize()
        }
        // Same integer scale as the window (3 on the phone), so QtWayland, the
        // apps and their popups all agree on the screen's logical size.
        scaleFactor: Math.max(1, Math.round(win.screen ? win.screen.devicePixelRatio : 1))
        window: Window {
            id: win
            // lisa: 1080x2400 at scale 2.5 = 432x960 logical.
            width: 432
            height: 960
            visible: true
            visibility: Qt.platform.pluginName === "eglfs" ? Window.FullScreen : Window.Windowed
            color: Theme.background
            title: "mosaic-shell"

            // The shell's UI is laid out for a 432-unit-wide screen (a 1080 px
            // phone at 2.5x) and scaled as a whole to the real logical width
            // (360 at the phone's 3x). App windows live in real logical units.
            Item {
                id: design
                readonly property real k: win.width / 432
                width: 432
                height: win.height / k
                scale: k
                transformOrigin: Item.TopLeft

            Item {
                id: shell
                anchors.fill: parent

                // The app area without the keyboard, in real logical units.
                function baseClientSize() {
                    return Qt.size(Math.round(shell.width * design.k),
                                   Math.round((shell.height - status.height - nav.height) * design.k))
                }
                // Size to ask apps for: the app area in real logical units.
                function clientSize() {
                    return Qt.size(Math.round(appArea.width * design.k), Math.round(appArea.height * design.k))
                }

                // "home" (Start/app list), "launching" (splash), "app", "switcher".
                property string mode: "home"
                property int current: -1
                property string pendingId: ""

                function launch(appIndex, title, icon) {
                    // WP resumes a running app instead of opening a second copy.
                    const id = apps.ids[appIndex]
                    const exe = apps.execs[appIndex]
                    for (let i = 0; i < windows.count; i++) {
                        const tl = windows.get(i).toplevel
                        if (!tl) continue
                        const appId = tl.appId
                        if (appId === id || (exe && appId === exe)) { pages.toStart(); showWindow(i); return }
                    }

                    splash.title = title
                    splash.icon = icon
                    pendingId = id
                    start.turnstileOut()
                    mode = "launching"
                    if (!apps.launch(appIndex, comp.socketName)) goHome()
                }

                function showWindow(i) {
                    current = i
                    mode = "app"
                    pendingId = ""
                }

                function openSwitcher() {
                    if (windows.count === 0) return
                    switcher.offset = current >= 0 ? current : windows.count - 1
                    mode = "switcher"
                }

                // Open an app by desktop id, or by a word in it ("camera", "settings").
                function launchById(id) {
                    let i = apps.ids.indexOf(id)
                    if (i < 0) i = apps.ids.findIndex(x => x.toLowerCase().includes(id.toLowerCase()))
                    if (i >= 0) launch(i, apps.names[i], apps.icons[i])
                }

                function iconFor(appId) {
                    let i = apps.ids.indexOf(appId)
                    if (i < 0) i = apps.execs.indexOf(appId)
                    return i >= 0 ? (apps.glyphs[i] || apps.icons[i]) : ""
                }

                // Back inside an app, as on the phone: the app gets the Back key
                // (XF86Back) and goes back a page; Mosaic apps quit from their
                // first page. If the app is gone afterwards, the shell goes home.
                function sendBack() {
                    const seat = comp.defaultSeat
                    if (!seat) { goHome(); return }
                    seat.sendKeyEvent(Qt.Key_Back, true)
                    seat.sendKeyEvent(Qt.Key_Back, false)
                }

                function goHome() {
                    // Apps may have been installed or removed meanwhile.
                    apps.refresh()
                    if (mode === "home") { pages.toStart(); return }
                    mode = "home"
                    pendingId = ""
                    start.turnstileIn()
                }

                // ---- Start and app list, side by side (swipe left for all apps).
                ListView {
                    id: pages
                    anchors.fill: parent
                    anchors.bottomMargin: nav.height
                    orientation: ListView.Horizontal
                    snapMode: ListView.SnapOneItem
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: shell.mode === "home"
                    visible: shell.mode === "home" || shell.mode === "launching"
                    function toStart() { positionViewAtBeginning(); currentIndex = 0 }

                    model: ObjectModel {
                        StartScreen {
                            id: start
                            width: pages.width
                            height: pages.height
                            apps: apps
                            onLaunch: (i, title, icon) => shell.launch(i, title, icon)
                            onShowAllApps: pages.currentIndex = 1
                        }
                        AppList {
                            id: appList
                            width: pages.width
                            height: pages.height
                            apps: apps
                            onLaunch: (i, title, icon) => shell.launch(i, title, icon)
                            onPin: (appId) => { start.pin(appId); pages.currentIndex = 0 }
                        }
                    }
                }

                // ---- Splash while the app starts (WP shows the tile color + icon).
                Rectangle {
                    id: splash
                    property string title
                    property string icon
                    anchors.fill: parent
                    color: Theme.accent
                    visible: shell.mode === "launching"
                    opacity: visible ? 1 : 0
                    Behavior on opacity { SequentialAnimation { PauseAnimation { duration: 250 } NumberAnimation { duration: 150 } } }
                    Image {
                        anchors.centerIn: parent
                        width: 96; height: 96
                        source: splash.icon
                        sourceSize: Qt.size(192, 192)
                        fillMode: Image.PreserveAspectFit
                    }
                    Timer {
                        // Give up if no window shows up.
                        running: shell.mode === "launching"
                        interval: 15000
                        onTriggered: shell.goHome()
                    }
                }

                // ---- App windows.
                Item {
                    id: appArea
                    anchors.fill: parent
                    anchors.topMargin: status.height
                    anchors.bottomMargin: nav.height + keyboard.shownHeight
                    visible: shell.mode === "app" || shell.mode === "switcher"
                    // An app that draws bigger than asked never spills over the bars.
                    clip: shell.mode === "app"

                    // Apps shrink while the keyboard is up, so the text field stays visible.
                    onHeightChanged: {
                        for (let i = 0; i < windows.count; i++) {
                            const tl = windows.get(i).toplevel
                            if (tl) tl.sendMaximized(shell.clientSize())
                        }
                    }

                    // Task switcher state. `offset` is the (fractional) index of
                    // the card in the middle of the screen.
                    QtObject {
                        id: switcher
                        readonly property bool active: shell.mode === "switcher"
                        readonly property real cardScale: 0.6
                        readonly property real spacing: appArea.width * cardScale + 24
                        property real offset: 0
                        property bool dragging: false
                        property int closing: -1
                        property real closingY: 0
                        Behavior on offset { enabled: !switcher.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on closingY { enabled: !switcher.dragging; NumberAnimation { duration: 200 } }
                    }

                    Repeater {
                        model: windows
                        delegate: ShellSurfaceItem {
                            id: surf
                            // Not "required property var shellSurface": that would
                            // shadow ShellSurfaceItem's own property and the window
                            // would never be shown.
                            required property var model
                            required property int index
                            readonly property bool shown: index === shell.current && shell.mode === "app"
                            readonly property bool card: switcher.active

                            shellSurface: model.shellSurface
                            autoCreatePopupItems: true
                            visible: shown || card

                            // The item is the window's size in real logical units (QtWayland
                            // sends touches in item coordinates, so this keeps them 1:1) and
                            // is drawn at 1/k to undo the UI's scale; the switcher shrinks
                            // it further into a card, centred on `offset`.
                            readonly property size realSize: surf.surface && surf.surface.destinationSize.width > 0
                                ? surf.surface.destinationSize : shell.clientSize()
                            width: realSize.width
                            height: realSize.height
                            property real cardFactor: card ? switcher.cardScale : 1
                            Behavior on cardFactor { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            // An app wider than the app area (a minimum width, e.g.
                            // LocalSend's 400 px) is scaled down to fit. Extra height is
                            // just clipped: Waydroid declares the full output height but
                            // draws only in the area it was given.
                            readonly property real fit: Math.min(1,
                                shell.clientSize().width / Math.max(1, realSize.width))
                            readonly property real visualScale: cardFactor * fit / design.k
                            x: card ? appArea.width / 2 + (index - switcher.offset) * switcher.spacing - width * visualScale / 2 : 0
                            y: (card ? (appArea.height - height * visualScale) / 2 : 0)
                               + (card && index === switcher.closing ? switcher.closingY : 0)

                            // Above the card: app icon and name, close button on the right.
                            // (Drawn at 1/cardScale so it reads at normal size.)
                            Item {
                                visible: surf.card
                                y: -64 * design.k
                                width: surf.width
                                height: 52
                                scale: design.k
                                transformOrigin: Item.TopLeft
                                Rectangle {
                                    id: cardIcon
                                    width: 52; height: 52
                                    color: Theme.accent
                                    Image {
                                        anchors.centerIn: parent
                                        width: 34; height: 34
                                        source: surf.shellSurface && surf.shellSurface.toplevel ? shell.iconFor(surf.shellSurface.toplevel.appId) : ""
                                        sourceSize: Qt.size(68, 68)
                                    }
                                }
                                Text {
                                    anchors.left: cardIcon.right
                                    anchors.leftMargin: 14
                                    anchors.right: closeGlyph.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: surf.shellSurface && surf.shellSurface.toplevel ? surf.shellSurface.toplevel.title : ""
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 30
                                }
                                Icon {
                                    id: closeGlyph
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "dismiss"
                                    size: 40
                                }
                            }
                            onShownChanged: if (shown) { enter.restart(); takeFocus() }

                            // Turnstile in: swing in around the left edge.
                            transform: [
                                Scale { origin.x: 0; origin.y: 0; xScale: surf.visualScale; yScale: surf.visualScale },
                                Rotation {
                                    id: swing
                                    origin.x: 0
                                    origin.y: surf.height * surf.visualScale / 2
                                    axis { x: 0; y: 1; z: 0 }
                                }
                            ]
                            NumberAnimation {
                                id: enter
                                target: swing; property: "angle"
                                from: -75; to: 0; duration: 300; easing.type: Easing.OutCubic
                            }

                            onSurfaceDestroyed: {
                                // Update the shell first: removing the model row
                                // destroys this delegate (and its scope).
                                const i = index
                                const wasCurrent = i === shell.current
                                if (shell.current > i) shell.current--
                                if (switcher.closing === i) switcher.closing = -1
                                if (wasCurrent) {
                                    shell.current = -1
                                    if (shell.mode === "app") shell.goHome()
                                }
                                const left = windows.count - 1
                                if (shell.mode === "switcher") {
                                    if (left === 0) shell.goHome()
                                    else switcher.offset = Math.min(Math.round(switcher.offset), left - 1)
                                }
                                windows.remove(i)
                            }
                        }
                    }

                    // Switcher input: the cards are live app windows, so this sits
                    // on top and keeps touches away from the apps.
                    MouseArea {
                        id: switcherInput
                        anchors.fill: parent
                        enabled: switcher.active
                        property real px
                        property real py
                        property real startOffset
                        property string axis: ""
                        property int target: -1

                        // The × above card i, in this item's coordinates.
                        function closeHit(i, mx, my) {
                            const s = switcher.cardScale
                            const cx = width / 2 + (i - switcher.offset) * switcher.spacing
                            const cardTop = height / 2 - height * s / 2
                            const right = cx + width * s / 2
                            return my < cardTop + 4 && my > cardTop - 64 * s - 16 && mx > right - 52 * s && mx < right + 12
                        }

                        function cardAt(mx) {
                            const i = Math.round(switcher.offset + (mx - width / 2) / switcher.spacing)
                            return i >= 0 && i < windows.count ? i : -1
                        }

                        onPressed: (m) => {
                            px = m.x; py = m.y; axis = ""
                            startOffset = switcher.offset
                            target = cardAt(m.x)
                            switcher.dragging = true
                        }
                        onPositionChanged: (m) => {
                            const dx = m.x - px, dy = m.y - py
                            if (axis === "" && Math.hypot(dx, dy) > 12)
                                axis = Math.abs(dx) > Math.abs(dy) ? "h" : (dy > 0 && target >= 0 ? "v" : "h")
                            if (axis === "h") {
                                switcher.offset = Math.max(-0.3, Math.min(windows.count - 0.7, startOffset - dx / switcher.spacing))
                            } else if (axis === "v") {
                                switcher.closing = target
                                switcher.closingY = Math.max(0, dy)
                            }
                        }
                        onReleased: (m) => {
                            switcher.dragging = false
                            if (axis === "h") {
                                switcher.offset = Math.max(0, Math.min(windows.count - 1, Math.round(switcher.offset)))
                            } else if (axis === "v") {
                                if (switcher.closingY > height * 0.18) {
                                    // Swipe down closes the app; it vanishes when its surface goes.
                                    switcher.closingY = height
                                    windows.get(target).toplevel.sendClose()
                                    closeTimeout.restart()
                                } else {
                                    switcher.closingY = 0
                                }
                            } else if (target >= 0 && closeHit(target, m.x, m.y)) {
                                switcher.closing = target
                                switcher.closingY = height
                                windows.get(target).toplevel.sendClose()
                                closeTimeout.restart()
                            } else if (target >= 0) {
                                shell.showWindow(target)
                            } else {
                                shell.current >= 0 ? shell.showWindow(shell.current) : shell.goHome()
                            }
                        }
                        // An app that ignores the close request slides back up.
                        Timer {
                            id: closeTimeout
                            interval: 2000
                            onTriggered: { switcher.closingY = 0; switcher.closing = -1 }
                        }
                    }

                    Text {
                        visible: switcher.active
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 24
                        text: "deslize para baixo para fechar"
                        color: Theme.subtle
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSmall
                    }
                }

                // Remote screenshot of the shell's own UI (app windows are not
                // included): touch $XDG_RUNTIME_DIR/mosaic-screenshot-request and
                // the shell writes mosaic-screenshot.png next to it.
                Timer {
                    interval: 1000
                    running: true
                    repeat: true
                    onTriggered: {
                        const path = apps.screenshotRequested()
                        if (path) win.contentItem.grabToImage(r => r.saveToFile(path))
                    }
                }

                // Development: `--polish-shots=<dir>` walks Start edit mode, the
                // app list and its menu, saving a PNG per state, then quits.
                Timer {
                    readonly property string dir: {
                        const a = Qt.application.arguments.find(s => s.startsWith("--polish-shots="))
                        return a ? a.split("=")[1] : ""
                    }
                    property int step: 0
                    property var steps: []
                    interval: 900
                    repeat: true
                    running: dir.length > 0
                    onTriggered: {
                        const save = n => win.contentItem.grabToImage(r => r.saveToFile(dir + "/" + n + ".png"))
                        const all = [
                            () => save("p-start"),
                            () => start.enterEdit(2),
                            () => save("p-edit"),
                            () => start.resize(2),
                            () => save("p-edit-resized"),
                            () => { start.exitEdit(); pages.currentIndex = 1 },
                            () => save("p-applist"),
                            () => appList.openMenuFor(0),
                            () => save("p-applist-menu"),
                            () => { appList.closeMenu(); polkitDialog.cookie = "demo"; polkitDialog.user = "lisa"
                                    polkitDialog.message = "É necessária autenticação para alterar as configurações de rede do sistema" },
                            () => save("p-polkit"),
                            () => polkitDialog.close(),
                        ]
                        if (step < all.length) all[step]()
                        else Qt.quit()
                        step++
                    }
                }

                // Development: `--screenshots=<dir>` saves start.png, turnstile.png
                // and applist.png, then quits.
                Timer {
                    readonly property string dir: {
                        const a = Qt.application.arguments.find(s => s.startsWith("--screenshots="))
                        return a ? a.split("=")[1] : ""
                    }
                    property int step: 0
                    interval: 1200
                    repeat: true
                    running: dir.length > 0
                    // Optional `--demo-apps=id1,id2`: open them, then show the switcher.
                    readonly property var demo: {
                        const a = Qt.application.arguments.find(s => s.startsWith("--demo-apps="))
                        return a ? a.split("=")[1].split(",") : []
                    }
                    onTriggered: {
                        const save = n => win.contentItem.grabToImage(r => r.saveToFile(dir + "/" + n + ".png"))
                        const open = id => { const i = apps.ids.indexOf(id); if (i >= 0) shell.launch(i, apps.names[i], apps.icons[i]) }
                        const iconFor = id => shell.iconFor(id)
                        const steps = [
                            () => { save("start"); start.turnProgress = 0.45 },
                            () => { save("turnstile"); start.turnProgress = 0; pages.currentIndex = 1 },
                            () => save("applist"),
                            () => pages.toStart(),
                            () => actionCenter.open(),
                            () => save("actioncenter"),
                            () => actionCenter.expanded = true,
                            () => save("actioncenter-expanded"),
                            () => { actionCenter.expanded = false; actionCenter.close();
                                     toast.show(0, "Mensagens", "Ana", "Chego em 10 minutos, me espera na entrada", iconFor("org.mosaic.Messaging")) },
                            () => save("toast"),
                            () => { toast.shown = false; volume.poke() },
                            () => save("volume"),
                            () => lockScreen.lockNow(),
                            () => save("lock"),
                            () => { lockScreen.showPin(); lockScreen.showRejected() },
                            () => save("lock-pin"),
                            () => { lockScreen.locked = false; curtain.show() },
                            () => save("power"),
                            () => curtain.hide(),
                        ]
                        if (demo.length > 0) steps.push(
                            () => open(demo[0]),
                            () => {},
                            () => { shell.goHome(); if (demo[1]) open(demo[1]) },
                            () => {},
                            () => save("app"),
                            () => shell.openSwitcher(),
                            () => save("switcher"),
                        )
                        if (step < steps.length) steps[step]()
                        else Qt.quit()
                        step++
                    }
                }

                StatusBar {
                    id: status
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    z: 25   // stays visible over the Action Center, as on the phone
                    status: sysStatus

                    // Pull down from the status bar for the Action Center.
                    DragHandler {
                        target: null
                        xAxis.enabled: false
                        onTranslationChanged: if (active) actionCenter.progress = Math.max(0, Math.min(1, translation.y / (shell.height * 0.6)))
                        onActiveChanged: if (!active) actionCenter.settle()
                    }
                    TapHandler { onTapped: actionCenter.open() }
                }

                ActionCenter {
                    id: actionCenter
                    anchors.fill: parent
                    anchors.bottomMargin: nav.height
                    z: 20
                    status: sysStatus
                    notifications: notes
                    iconFor: (id) => shell.iconFor(id)
                    onOpenSettings: shell.launchById(apps.ids.includes("org.mosaic.Settings") ? "org.mosaic.Settings" : "settings")
                    onOpenApp: (id) => shell.launchById(id)
                    onToggleRotationLock: rotationLocked = !rotationLocked
                    onLockRequested: lockScreen.lockNow()
                    quiet: prefs.quiet
                    onToggleQuiet: { prefs.quiet = !prefs.quiet; prefs.write() }
                }

                Toast {
                    id: toast
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    z: 30
                    onTapped: (id) => notes.activate(id)
                    onDismissed: (id) => notes.dismiss(id)
                }

                VolumePanel {
                    id: volume
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    z: 31
                    status: sysStatus
                }

                SearchPanel {
                    id: search
                    anchors.fill: parent
                    anchors.bottomMargin: nav.height
                    z: 15
                    apps: apps
                    onLaunch: (i) => shell.launch(i, apps.names[i], apps.icons[i])
                }

                Timer { id: doubleTap; interval: 350 }

                // The on-screen keyboard, just above the navigation bar.
                InputPanel {
                    id: keyboard
                    z: 90
                    width: parent.width
                    readonly property real shownHeight: active ? height : 0
                    y: active ? parent.height - nav.height - height : parent.height
                    Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }
                }

                LockScreen {
                    id: lockScreen
                    anchors.fill: parent
                    z: 100
                    session: session
                    notifications: notes
                    iconFor: (id) => shell.iconFor(id)
                    battery: sysStatus.battery
                    charging: sysStatus.charging
                }

                // An app asked for admin rights: password dialog over everything
                // but the lock screen.
                PolkitDialog {
                    id: polkitDialog
                    anchors.fill: parent
                    anchors.bottomMargin: nav.height + keyboard.shownHeight
                    z: 95
                    agent: polkitAgent
                }

                PowerCurtain {
                    id: curtain
                    anchors.fill: parent
                    z: 110
                    onPowerOff: session.powerOff()
                    onRestart: session.reboot()
                    // Leaving the shell ends the session: greetd shows the login screen.
                    onLogout: Qt.quit()
                }

                // ---- Screenshot: power + volume down (either order). Saved to
                // ~/Pictures/Screenshots; the screen flashes and a toast confirms.
                QtObject {
                    id: shot
                    property real volDownAt: 0
                    function take() {
                        powerHold.stop()
                        const path = session.screenshotPath()
                        flash.restart()
                        win.contentItem.grabToImage(r => {
                            if (r.saveToFile(path))
                                toast.show(0, "Capturas de tela", "Captura de tela salva", path.split("/").pop(), Theme.iconSource("image"))
                        })
                    }
                }
                Rectangle {
                    id: flashLayer
                    anchors.fill: parent
                    z: 250
                    color: "white"
                    opacity: 0
                    visible: opacity > 0
                    SequentialAnimation on opacity {
                        id: flash
                        running: false
                        NumberAnimation { to: 0.8; duration: 60 }
                        NumberAnimation { to: 0; duration: 260 }
                    }
                }

                // ---- Low battery: warn once at 20% and once at 10% while discharging.
                Connections {
                    target: sysStatus
                    property int last: 101
                    function onBatteryChanged() {
                        const b = sysStatus.battery
                        if (b < 0) return
                        if (!sysStatus.charging && !prefs.quiet) {
                            for (const level of [20, 10])
                                if (b <= level && last > level)
                                    toast.show(0, "Bateria", "Bateria fraca", b + "% restante. Conecte o carregador.", Theme.iconSource("battery_10"))
                        }
                        last = b
                    }
                }

                // Power key: a short press locks, holding it ~1 s drops the
                // power-off curtain. Read from evdev on the phone (HardwareKeys);
                // on a desktop the Shortcuts below stand in.
                HardwareKeys {
                    id: hwKeys
                    onPower: (down) => {
                        if (down) {
                            if (screen.off) { screen.wake(); return }
                            if (Date.now() - shot.volDownAt < 600) { shot.take(); return }
                            powerHold.restart()
                        } else if (powerHold.running) {
                            powerHold.stop()
                            // Short press: lock and turn the screen off, like the phone.
                            if (!curtain.shown) screen.sleep()
                        }
                    }
                    onActivity: if (!screen.off) idle.restart()
                    onVolumeUp: volume.step(5)
                    onVolumeDown: {
                        // Holding power: that's the screenshot chord, not volume.
                        if (powerHold.running) { shot.take(); return }
                        shot.volDownAt = Date.now()
                        volume.step(-5)
                    }
                }
                // Screen off = backlight at 0 and a black layer that swallows
                // touches. Turns off after a minute without input.
                QtObject {
                    id: screen
                    property bool off: false
                    function sleep() {
                        lockScreen.lockNow()
                        off = true
                        sysStatus.setScreen(false)
                    }
                    function wake() {
                        off = false
                        sysStatus.setScreen(true)
                        idle.restart()
                    }
                }
                Timer {
                    id: idle
                    interval: Math.max(5, prefs.screenTimeout) * 1000
                    running: !screen.off && hwKeys.available && prefs.screenTimeout > 0
                    onTriggered: if (!curtain.shown) screen.sleep()
                }
                Rectangle {
                    anchors.fill: parent
                    z: 300
                    color: "black"
                    visible: screen.off
                    MouseArea { anchors.fill: parent }
                }

                Timer {
                    id: powerHold
                    interval: 900
                    onTriggered: curtain.show()
                }
                Shortcut {
                    enabled: !hwKeys.available
                    sequence: Qt.Key_PowerOff
                    context: Qt.ApplicationShortcut
                    onActivated: lockScreen.lockNow()
                }

                // Hardware keys reach the shell before any app.
                Shortcut { enabled: !hwKeys.available; sequence: "VolumeUp"; context: Qt.ApplicationShortcut; onActivated: volume.step(5) }
                Shortcut { enabled: !hwKeys.available; sequence: "VolumeDown"; context: Qt.ApplicationShortcut; onActivated: volume.step(-5) }

                NavBar {
                    id: nav
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    // Start goes home at once; a second tap within 350 ms opens the
                    // recent apps (task switcher).
                    onHome: {
                        actionCenter.close()
                        start.exitEdit()
                        appList.closeMenu()
                        search.hide()
                        if (doubleTap.running) {
                            doubleTap.stop()
                            shell.openSwitcher()
                        } else {
                            doubleTap.start()
                            shell.goHome()
                        }
                    }
                    onSearch: search.open ? search.hide() : search.show()
                    onBackHeld: shell.openSwitcher()
                    onBack: {
                        if (actionCenter.isOpen) { actionCenter.close(); return }
                        if (polkitDialog.open) { polkitDialog.cancel(); return }
                        if (start.editing) { start.exitEdit(); return }
                        if (appList.menuOpen) { appList.closeMenu(); return }
                        if (Qt.inputMethod.visible) { Qt.inputMethod.hide(); return }
                        if (search.open) { search.hide(); return }
                        if (shell.mode === "switcher" && shell.current >= 0) shell.showWindow(shell.current)
                        else if (shell.mode === "app") shell.sendBack()
                        else if (shell.mode !== "home") shell.goHome()
                        else if (pages.currentIndex > 0) pages.toStart()
                    }
                }
            }
            }
        }
    }
    }
}
