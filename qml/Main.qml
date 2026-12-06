import QtQuick
import Mosaic.Controls
import QtQuick.Window
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import Mosaic.Shell

// The shell is the Wayland compositor: apps are its clients, and their
// windows are QML items we can animate (turnstile in, back to Start...).
WaylandCompositor {
    id: comp
    socketName: "mosaic-0"

    AppModel { id: apps }

    // Open windows: {shellSurface, toplevel}.
    ListModel { id: windows }

    XdgShell {
        onToplevelCreated: (toplevel, xdgSurface) => {
            toplevel.sendMaximized(Qt.size(appArea.width, appArea.height))
            windows.append({ shellSurface: xdgSurface, toplevel: toplevel })
            shell.showWindow(windows.count - 1)
        }
    }

    // Ask clients to leave decorations to us (we draw none: apps are full screen).
    XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }

    WaylandOutput {
        sizeFollowsWindow: true
        window: Window {
            id: win
            // lisa: 1080x2400 at scale 2.5 = 432x960 logical.
            width: 432
            height: 960
            visible: true
            visibility: Qt.platform.pluginName === "eglfs" ? Window.FullScreen : Window.Windowed
            color: Theme.background
            title: "mosaic-shell"

            Item {
                id: shell
                anchors.fill: parent

                // "home" (Start/app list), "launching" (splash), "app", "switcher".
                property string mode: "home"
                property int current: -1
                property string pendingId: ""

                function launch(appIndex, title, icon) {
                    // WP resumes a running app instead of opening a second copy.
                    const id = apps.ids[appIndex]
                    for (let i = 0; i < windows.count; i++)
                        if (windows.get(i).toplevel.appId === id) { pages.toStart(); showWindow(i); return }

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

                function goHome() {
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
                            width: pages.width
                            height: pages.height
                            apps: apps
                            onLaunch: (i, title, icon) => shell.launch(i, title, icon)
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
                    anchors.bottomMargin: nav.height
                    visible: shell.mode === "app" || shell.mode === "switcher"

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
                            required property var shellSurface
                            required property int index
                            readonly property bool shown: index === shell.current && shell.mode === "app"
                            readonly property bool card: switcher.active

                            shellSurface: surf.shellSurface
                            autoCreatePopupItems: true
                            visible: shown || card

                            // As a switcher card: shrunk, side by side, centred on `offset`.
                            x: card ? appArea.width / 2 + (index - switcher.offset) * switcher.spacing - width / 2 : 0
                            y: card && index === switcher.closing ? switcher.closingY : 0
                            scale: card ? switcher.cardScale : 1
                            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                            Text {
                                visible: surf.card
                                y: -48
                                width: surf.width
                                elide: Text.ElideRight
                                text: surf.shellSurface.toplevel ? surf.shellSurface.toplevel.title : ""
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: 28
                            }
                            onShownChanged: if (shown) { enter.restart(); takeFocus() }

                            // Turnstile in: swing in around the left edge.
                            transform: Rotation {
                                id: swing
                                origin.x: 0
                                origin.y: surf.height / 2
                                axis { x: 0; y: 1; z: 0 }
                            }
                            NumberAnimation {
                                id: enter
                                target: swing; property: "angle"
                                from: -75; to: 0; duration: 300; easing.type: Easing.OutCubic
                            }

                            onSurfaceDestroyed: {
                                const wasCurrent = index === shell.current
                                windows.remove(index)
                                if (shell.current > index) shell.current--
                                if (switcher.closing === index) switcher.closing = -1
                                if (wasCurrent) {
                                    shell.current = -1
                                    if (shell.mode === "app") shell.goHome()
                                }
                                if (shell.mode === "switcher") {
                                    if (windows.count === 0) shell.goHome()
                                    else switcher.offset = Math.min(Math.round(switcher.offset), windows.count - 1)
                                }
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
                        const steps = [
                            () => { save("start"); start.turnProgress = 0.45 },
                            () => { save("turnstile"); start.turnProgress = 0; pages.currentIndex = 1 },
                            () => save("applist"),
                            () => pages.toStart(),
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
                }

                NavBar {
                    id: nav
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    onHome: shell.goHome()
                    onBackHeld: shell.openSwitcher()
                    onBack: {
                        if (shell.mode === "switcher" && shell.current >= 0) shell.showWindow(shell.current)
                        else if (shell.mode !== "home") shell.goHome()
                        else if (pages.currentIndex > 0) pages.toStart()
                    }
                    // TODO: search.
                }
            }
        }
    }
}
