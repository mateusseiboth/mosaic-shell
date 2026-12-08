import QtQuick
import Mosaic.Controls
import QtQuick.Window
import QtMultimedia
import QtTextToSpeech
import QtCore
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Settings
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import QtWayland.Compositor.PresentationTime
import Mosaic.Shell
import Mosaic.Keyboard
import Mosaic.Screencopy

// The shell is the Wayland compositor: apps are its clients, and their
// windows are QML items we can animate (turnstile in, back to Start...).
WaylandCompositor {
    id: comp
    socketName: "mosaic-0"
    // What an app copied stays pasteable after it quits.
    retainedSelection: true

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
    // GTK apps follow the accent and the light or dark theme chosen in Configurações.
    Connections {
        target: Theme
        function onAccentChanged() { session.applyDesktopTheme(Theme.accent.toString(), Theme.light) }
        function onLightChanged() { session.applyDesktopTheme(Theme.accent.toString(), Theme.light) }
    }
    PolkitAgent { id: polkitAgent }
    Orientation { id: orientation }
    Media { id: nowPlaying }
    Schedule { id: schedule }

    // Incoming call with Telefone closed: wake up, ring, and show the app over
    // the lock screen (which comes back once the call screen is left).
    Telephony {
        id: telephony
        onRinging: (number) => {
            driving.answer(number, "call")
            // Modo de condução with "Ignorar chamadas": no ring, no call screen.
            if (driving.active && prefs.drivingIgnoreCalls) return
            if (screen.off) screen.wake()
            lockScreen.callOverride = true
            ringtonePlayer.source = "file://" + (prefs.ringtone || "/usr/share/sounds/freedesktop/stereo/phone-incoming-call.oga")
            ringtonePlayer.play()
            shell.launchById("org.mosaic.Phone")
        }
        onSilent: ringtonePlayer.stop()
    }
    MediaPlayer { id: ringtonePlayer; loops: MediaPlayer.Infinite; audioOutput: AudioOutput {} }

    // Modo de condução: on while the car chosen in Configurações is
    // connected over Bluetooth.
    Driving {
        id: driving
        device: prefs.drivingMode ? prefs.drivingDevice : ""
        readonly property bool active: prefs.drivingMode && carConnected
        onActiveChanged: if (!active) clearReplies()

        // The automatic reply, once per person every 20 minutes.
        function answer(number, kind) {
            if (!active || !wantsReply(prefs.drivingReply, kind) || !takeReply(number)) return
            sendReply(number, prefs.drivingReplyText)
        }
    }

    // Reading aloud (driving mode), with the voice chosen in Configurações > Fala.
    TextToSpeech {
        id: speech
        rate: prefs.speechRate / 5
        function sayWithVoice(text) {
            const voice = availableVoices().find(v => v.name === prefs.speechVoice)
            if (voice) speech.voice = voice
            say(text)
        }
    }

    // A phone number's name in People (~/.local/share/mosaic/contacts.json),
    // or the number itself.
    function contactName(number) {
        const digits = n => (n || "").replace(/\D/g, "").slice(-9)
        const key = digits(number)
        if (key.length < 8) return number
        const x = new XMLHttpRequest()
        try {
            x.open("GET", StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/mosaic/contacts.json", false)
            x.send()
            const people = JSON.parse(x.responseText || "{}").contacts || []
            const match = people.find(c => (c.phones || []).some(p => digits(p.number) === key))
            if (!match) return number
            return ((match.first_name || "") + " " + (match.last_name || "")).trim() || match.company || number
        } catch (e) {
            return number
        }
    }

    // Shell preferences shared with Settings: ~/.config/mosaic/shell.ini,
    // section [shell] (the full list is in mosaic-settings' README):
    //   screen_timeout, quiet, keyboard_layouts, keyboard_prediction,
//   keyboard_capitalize, keyboard_double_space_period, keyboard_sound,
//   keyboard_word_flow, driving_*, speech_voice, speech_rate, magnifier,
//   narrator, backup_auto,
//   quick_actions, rotation_lock,
    //   start_columns, start_background, lock_background, lock_notifications,
    //   night_light(_schedule/_strength/_start/_end), clock_24h,
    //   notification_sound
    // Re-read every few seconds so a change made in Settings applies at once.
    QtObject {
        id: prefs
        readonly property string url: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/mosaic/shell.ini"
        property int screenTimeout: 60
        property bool quiet: false
        // Keyboard languages turned on in Settings ("pt_BR,en_US"); none = the system's.
        property var keyboardLayouts: []
        onKeyboardLayoutsChanged: VirtualKeyboardSettings.activeLocales = keyboardLayouts
        // Word suggestions come from the default (Hunspell) input method.
        property bool keyboardPrediction: true
        onKeyboardPredictionChanged: VirtualKeyboardSettings.defaultInputMethodDisabled = !keyboardPrediction
        // "Primeira letra da frase em maiúscula" off: no automatic capitals anywhere.
        property bool keyboardCapitalize: true
        onKeyboardCapitalizeChanged: VirtualKeyboardSettings.inputMethodHints = keyboardCapitalize ? Qt.ImhNone : Qt.ImhNoAutoUppercase
        // Two quick spaces type ". "; key clicks, quiet on silent (both read
        // by qml/keyboard through KeyboardPrefs).
        property bool keyboardDoubleSpacePeriod: true
        onKeyboardDoubleSpacePeriodChanged: KeyboardPrefs.doubleSpacePeriod = keyboardDoubleSpacePeriod
        property bool keyboardSound: true
        // Word Flow: trace words across the letters.
        property bool keyboardWordFlow: true
        onKeyboardWordFlowChanged: WordFlowState.enabled = keyboardWordFlow
        readonly property bool keyClicks: keyboardSound && !quiet
        onKeyClicksChanged: KeyboardPrefs.sound = keyClicks
        // Action Center quick actions, in order; empty = the default set.
        property var quickActions: []
        property bool rotationLock: false
        property int startColumns: 4
        property string startBackground: ""
        property string lockBackground: ""
        property bool lockNotifications: true
        property bool nightLight: false
        property bool nightLightSchedule: false
        property int nightLightStrength: 50
        property string nightLightStart: "21:00"
        property string nightLightEnd: "07:00"
        property bool clock24h: true
        property string notificationSound: ""
        property string ringtone: ""
        // Modo de condução (Configurações > Sistema).
        property bool drivingMode: false
        property string drivingDevice: ""
        property bool drivingIgnoreTexts: true
        property bool drivingIgnoreCalls: false
        property string drivingReply: "texts"
        property string drivingReplyText: "Estou dirigindo. Respondo assim que puder."
        property bool drivingReadAloud: false
        // Configurações > Fala.
        property string speechVoice: ""
        property int speechRate: 0
        // Facilidade de acesso: Lupa, Narrador (Orca).
        property bool magnifier: false
        property bool narrator: false
        // Starts the screen reader at login (Configurações starts and stops
        // it when the switch changes).
        onNarratorChanged: if (narrator) apps.runBackground("orca --replace")
        // Backup every night at 3:00 (mosaic-settings --backup).
        property bool backupAuto: false
        // Glance screen: a dim clock while the screen is "off".
        property bool glance: false
        // The first-start pages ran once.
        property bool firstRunDone: true

        // key=value pairs of the [shell] section; QSettings quotes values with commas.
        function parse(text) {
            const out = {}
            let inShell = false
            for (const raw of text.split("\n")) {
                const line = raw.trim()
                if (line.startsWith("[")) { inShell = line === "[shell]"; continue }
                const eq = line.indexOf("=")
                if (!inShell || eq < 1) continue
                out[line.slice(0, eq).trim()] = line.slice(eq + 1).trim().replace(/^"(.*)"$/, "$1")
            }
            return out
        }
        function read() {
            const x = new XMLHttpRequest()
            try { x.open("GET", url, false); x.send() } catch (e) { return }
            const v = parse(x.responseText || "")
            const str = (k, d) => v[k] !== undefined ? v[k] : d
            const num = (k, d) => { const n = parseInt(v[k]); return isNaN(n) ? d : n }
            const bool = (k, d) => v[k] === undefined ? d : v[k] === "true"
            const list = k => (v[k] || "").split(",").map(i => i.trim()).filter(i => i.length > 0)
            const setList = (prop, next) => { if (next.join(",") !== prefs[prop].join(",")) prefs[prop] = next }

            screenTimeout = num("screen_timeout", 60)
            quiet = bool("quiet", false)
            setList("keyboardLayouts", list("keyboard_layouts"))
            keyboardPrediction = bool("keyboard_prediction", true)
            keyboardCapitalize = bool("keyboard_capitalize", true)
            keyboardDoubleSpacePeriod = bool("keyboard_double_space_period", true)
            keyboardSound = bool("keyboard_sound", true)
            keyboardWordFlow = bool("keyboard_word_flow", true)
            drivingMode = bool("driving_mode", false)
            drivingDevice = str("driving_device", "")
            drivingIgnoreTexts = bool("driving_ignore_texts", true)
            drivingIgnoreCalls = bool("driving_ignore_calls", false)
            drivingReply = str("driving_reply", "texts")
            drivingReplyText = str("driving_reply_text", "Estou dirigindo. Respondo assim que puder.")
            drivingReadAloud = bool("driving_read_aloud", false)
            speechVoice = str("speech_voice", "")
            speechRate = Math.max(-5, Math.min(5, num("speech_rate", 0)))
            magnifier = bool("magnifier", false)
            narrator = bool("narrator", false)
            backupAuto = bool("backup_auto", false)
            setList("quickActions", list("quick_actions"))
            rotationLock = bool("rotation_lock", false)
            startColumns = num("start_columns", 4) === 6 ? 6 : 4
            startBackground = str("start_background", "")
            lockBackground = str("lock_background", "")
            lockNotifications = bool("lock_notifications", true)
            nightLight = bool("night_light", false)
            nightLightSchedule = bool("night_light_schedule", false)
            nightLightStrength = Math.max(10, Math.min(100, num("night_light_strength", 50)))
            nightLightStart = str("night_light_start", "21:00")
            nightLightEnd = str("night_light_end", "07:00")
            clock24h = bool("clock_24h", true)
            notificationSound = str("notification_sound", "")
            ringtone = str("ringtone", "")
            glance = bool("glance", false)
            firstRunDone = bool("first_run_done", false)
        }
        // Only the keys the shell itself changes (from the Action Center).
        function write() {
            store.screen_timeout = screenTimeout
            store.quiet = quiet
            store.rotation_lock = rotationLock
            store.first_run_done = firstRunDone
            store.sync()
        }
        property Settings store: Settings {
            location: prefs.url
            category: "shell"
            property int screen_timeout: 60
            property bool quiet: false
            property bool rotation_lock: false
            property bool first_run_done: false
        }
        property Timer poll: Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: prefs.read() }
    }
    Notifications {
        id: notes
        onArrived: (id, app, summary, body, icon) => {
            const sms = app === "Mensagens"
            if (driving.active) {
                // Texts: automatic reply, then read aloud unless ignored.
                // Everything else waits quietly in the Action Center.
                if (sms) driving.answer(summary, "text")
                if (sms && !prefs.drivingIgnoreTexts && prefs.drivingReadAloud)
                    speech.sayWithVoice(driving.spokenText(comp.contactName(summary), body))
                return
            }
            const n = JSON.parse(json).find(x => x.id === id)
            // Urgent ones (urgency 2) come through even on silent.
            if (actionCenter.isOpen || (prefs.quiet && !(n && n.urgent))) return
            if (prefs.notificationSound && !(n && n.silent)) {
                notifySound.source = "file://" + prefs.notificationSound
                notifySound.play()
            }
            // A text shows who sent it by name when People knows the number.
            // The app's icon; without one, the picture the app sent.
            toast.show(id, app, sms ? comp.contactName(summary) : summary, body,
                       (n && shell.iconFor(n.desktop_entry)) || icon || (n && n.image) || "")
        }
    }

    // The notification sound chosen in Configurações > Sons (none by default).
    MediaPlayer { id: notifySound; audioOutput: AudioOutput {} }

    // Open windows: {shellSurface, toplevel}.
    ListModel { id: windows }

    XdgShell {
        // The app id and title come right after the window itself: decide
        // once they are in whether this is a clipboard helper or an app.
        onToplevelCreated: (toplevel, xdgSurface) => Qt.callLater(() => {
            if (clipboardHelper.isHelper(toplevel.appId, toplevel.title)) clipboardHelper.take(xdgSurface)
            else adoptWindow(toplevel, xdgSurface)
        })
        function adoptWindow(toplevel, xdgSurface) {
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
            const fill = () => shell.baseClientSize()
            toplevel.unsetMaximized.connect(() => toplevel.sendMaximized(fill()))
            toplevel.unsetFullscreen.connect(() => toplevel.sendMaximized(fill()))
            // Real fullscreen (video, games): the whole screen, bars hidden.
            toplevel.setFullscreen.connect(() => toplevel.sendFullscreen(shell.screenSize()))
            toplevel.fullscreenChanged.connect(() => shell.refreshFullscreen())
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

    // Screen capture for screen sharing (xdg-desktop-portal-wlr) and
    // screenshot tools (grim): wlr-screencopy, cpp/screencopy.cpp.
    ScreencopyManager {}

    // On-screen keyboard for apps: they ask for text input over these
    // protocols and the shell's keyboard (below) types into them.
    TextInputManager {}
    QtTextInputMethodManager {}
    // text-input-v3 (GTK) needs Qt 6.12's QtWayland; load it when present.
    // Further protocols, each loaded only when this QtWayland provides it:
    //   text-input-v3     GTK's on-screen keyboard
    //   idle-inhibit      a playing video keeps the screen on
    Component.onCompleted: {
        session.applyDesktopTheme(Theme.accent.toString(), Theme.light)
        const optional = [
            ["import QtWayland.Compositor; TextInputManagerV3 {}", "text-input-v3 (GTK apps get no keyboard)"],
            ["import QtWayland.Compositor; IdleInhibitManagerV1 {}", "idle-inhibit"],
        ]
        for (const [qml, what] of optional) {
            try {
                Qt.createQmlObject(qml, comp)
            } catch (e) {
                console.info("mosaic-shell: not available in this Qt:", what)
            }
        }
    }

    // presentation-time: smooth video timing (QtWayland 6.3+).
    PresentationTime {}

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

            // The window colour again, as an item: grabToImage() (screenshots)
            // leaves the window colour out, and the light theme's is white.
            Rectangle { anchors.fill: parent; color: Theme.background }

            // Lupa: watches for two-finger double taps over everything; the
            // shell below is drawn zoomed and moved by it.
            Magnifier {
                id: lens
                anchors.fill: parent
                z: 10000
                on: prefs.magnifier
            }

            Item {
                id: shell
                anchors.fill: parent

                // wl-copy / wl-paste windows: focus out of sight, then back to the app.
                ClipboardHelper {
                    id: clipboardHelper
                    refocus: () => {
                        const item = windowItems.itemAt(shell.current)
                        if (item && shell.mode === "app") item.takeFocus()
                    }
                }
                transform: [
                    Scale { xScale: lens.factor; yScale: lens.factor },
                    Translate { x: -lens.panX; y: -lens.panY }
                ]

                // The app area without the keyboard, in real logical units.
                function baseClientSize() {
                    return Qt.size(Math.round(appRotor.width * design.k), Math.round(appRotor.height * design.k))
                }
                // Size to ask apps for: the app area in real logical units.
                function clientSize() {
                    return Qt.size(Math.round(appArea.width * design.k), Math.round(appArea.height * design.k))
                }
                // The whole screen in real logical units (fullscreen apps), turned
                // when the phone is held sideways.
                function screenSize() {
                    const w = Math.round(shell.width * design.k), h = Math.round(shell.height * design.k)
                    return sideways ? Qt.size(h, w) : Qt.size(w, h)
                }

                // Phone held sideways with an app on screen (rotation lock off):
                // the app turns, the status bar hides, the navigation bar stays
                // on its edge with its icons turned. Start never turns, as on WP.
                readonly property int angle: mode === "app" && !prefs.rotationLock ? orientation.angle : 0
                readonly property bool sideways: angle === 90 || angle === 270

                // Where apps and the keyboard live: the screen minus the bars.
                Item {
                    id: stage
                    anchors.fill: parent
                    anchors.topMargin: shell.fullscreen || shell.sideways ? 0 : status.height
                    anchors.bottomMargin: shell.fullscreen ? 0 : nav.height
                }

                // The app on screen asked for fullscreen: status and navigation
                // bars hide (swipe up from the bottom edge to bring the latter back).
                property bool fullscreen: false
                function refreshFullscreen() {
                    const w = mode === "app" && current >= 0 ? windows.get(current) : null
                    fullscreen = !!(w && w.toplevel && w.toplevel.fullscreen)
                }
                onModeChanged: refreshFullscreen()
                onCurrentChanged: refreshFullscreen()

                // A video playing in the app on screen keeps it awake.
                function isIdleInhibited() {
                    const w = mode === "app" && current >= 0 ? windows.get(current) : null
                    return !!(w && w.shellSurface && w.shellSurface.surface && w.shellSurface.surface.inhibitsIdle)
                }

                // Where to go when window i goes away: its parent (a dialog
                // closing returns to its app), another window of the same app,
                // or -1 for Start.
                function successorOf(i) {
                    const gone = windows.get(i).toplevel
                    const parentTl = gone ? gone.parentToplevel : null
                    const appId = gone ? gone.appId : ""
                    for (let j = 0; j < windows.count; j++) {
                        if (j === i) continue
                        const tl = windows.get(j).toplevel
                        if (tl && parentTl && tl === parentTl) return j
                    }
                    for (let j = windows.count - 1; j >= 0; j--) {
                        if (j === i) continue
                        const tl = windows.get(j).toplevel
                        if (tl && appId && tl.appId === appId) return j
                    }
                    return -1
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
                    splash.icon = apps.glyphs[appIndex] || icon
                    pendingId = id
                    start.turnstileOut()
                    mode = "launching"
                    if (!apps.launch(appIndex, comp.socketName)) goHome()
                }

                // A pinned tile (a contact, a settings page…): run its command.
                function launchPin(exec, title, icon) {
                    splash.title = title
                    splash.icon = icon
                    pendingId = ""
                    start.turnstileOut()
                    mode = "launching"
                    if (!apps.launchCommand(exec, comp.socketName)) goHome()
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
                    // Leaving a call shown over the lock screen locks again.
                    lockScreen.callOverride = false
                    // Apps may have been installed or removed meanwhile.
                    apps.refresh()
                    if (mode === "home") { pages.toStart(); return }
                    // The app on screen swings out around its left edge first, as on the phone.
                    const shown = mode === "app" && current >= 0 ? windowItems.itemAt(current) : null
                    if (shown) { shown.leave(); return }
                    finishGoingHome()
                }
                function finishGoingHome() {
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
                            // Unread notifications per app, shown on its tile.
                            counts: {
                                const out = {}
                                for (const n of JSON.parse(notes.json)) {
                                    const id = n.desktop_entry || ""
                                    if (id) out[id] = (out[id] || 0) + 1
                                }
                                return out
                            }
                            columns: prefs.startColumns
                            background: prefs.startBackground
                            onLaunch: (i, title, icon) => shell.launch(i, title, icon)
                            onShowAllApps: pages.currentIndex = 1
                            onOpenClock: shell.launchById(apps.ids.includes("org.mosaic.Alarms") ? "org.mosaic.Alarms" : "clocks")
                            onLaunchPin: (exec, title, icon) => shell.launchPin(exec, title, icon)
                            // As on WP 8.1: pinning shows Start with the new tile.
                            onPinned: { shell.goHome(); start.contentY = Math.max(0, start.contentHeight - start.height) }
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

                // ---- App windows, turned upright when the phone is held sideways.
                // The rotor has the app's own (unrotated) size, so window sizes,
                // touches and the keyboard need no extra maths.
                Item {
                    id: appRotor
                    x: (stage.width - width) / 2 + stage.x
                    y: (stage.height - height) / 2 + stage.y
                    width: shell.sideways ? stage.height : stage.width
                    height: shell.sideways ? stage.width : stage.height
                    rotation: shell.angle
                    Behavior on rotation { RotationAnimation { duration: Theme.durationTurnstile; direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic } }

                    Item {
                        id: appArea
                        anchors.fill: parent
                        anchors.bottomMargin: keyboard.shownHeight
                        visible: shell.mode === "app" || shell.mode === "switcher"
                        // An app that draws bigger than asked never spills over the bars.
                        clip: shell.mode === "app"

                        // Apps shrink while the keyboard is up, so the text field stays
                        // visible; turning sideways swaps width and height.
                        onWidthChanged: resize()
                        onHeightChanged: resize()
                        function resize() {
                            for (let i = 0; i < windows.count; i++) {
                                const tl = windows.get(i).toplevel
                                if (!tl) continue
                                // A fullscreen video turned sideways gets the turned screen.
                                if (tl.fullscreen) { tl.sendFullscreen(shell.screenSize()); continue }
                                if (!shell.fullscreen) tl.sendMaximized(shell.clientSize())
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
                            id: windowItems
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
                                // Leaving for Start: swing away, then Start's tiles come in.
                                function leave() { exit.restart() }
                                SequentialAnimation {
                                    id: exit
                                    NumberAnimation {
                                        target: swing; property: "angle"
                                        from: 0; to: 80; duration: 200; easing.type: Easing.InCubic
                                    }
                                    // Still leaving (a double tap may have opened the switcher meanwhile).
                                    ScriptAction { script: { swing.angle = 0; if (shell.mode === "app") shell.finishGoingHome() } }
                                }

                                onSurfaceDestroyed: {
                                    // Update the shell first: removing the model row
                                    // destroys this delegate (and its scope).
                                    const i = index
                                    const wasCurrent = i === shell.current
                                    const next = wasCurrent ? shell.successorOf(i) : -1
                                    if (shell.current > i) shell.current--
                                    if (switcher.closing === i) switcher.closing = -1
                                    if (wasCurrent && next >= 0 && shell.mode === "app") {
                                        // Indexes after i move down by one once the row goes.
                                        shell.current = next > i ? next - 1 : next
                                    } else if (wasCurrent) {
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
                            () => save("start"),
                            () => start.turnProgress = 0.45,
                            () => save("turnstile"),
                            () => { start.turnProgress = 0; pages.currentIndex = 1 },
                            () => save("applist"),
                            () => pages.toStart(),
                            () => actionCenter.open(),
                            () => save("actioncenter"),
                            () => actionCenter.expanded = true,
                            () => save("actioncenter-expanded"),
                            () => { actionCenter.expanded = false; actionCenter.close();
                                     toast.show(0, "Mensagens", "Ana", "Chego em 10 minutos, me espera na entrada", iconFor("org.mosaic.Messaging")) },
                            () => save("toast"),
                            () => { toast.shown = false
                                    nowPlaying.title = "Garota de Ipanema"; nowPlaying.artist = "Tom Jobim"
                                    nowPlaying.playing = true; nowPlaying.available = true; volume.poke() },
                            () => save("volume"),
                            () => lockScreen.lockNow(),
                            () => save("lock"),
                            () => { lockScreen.showPin(); lockScreen.showRejected() },
                            () => save("lock-pin"),
                            () => { lockScreen.locked = false; curtain.show() },
                            () => save("power"),
                            () => { curtain.hide(); win.requestActivate(); search.show(); Qt.inputMethod.show() },
                            () => save("keyboard"),
                            () => search.box.text = "an",
                            () => save("search"),
                            () => { search.hide(); alarmBanner.ring({ kind: "alarm", title: "06:30", detail: "academia", sound: "" }) },
                            () => save("alarm"),
                            () => { alarmBanner.dismiss(); pages.toStart(); start.contentY = Math.max(0, start.contentHeight - start.height) },
                            () => save("start-end"),
                            () => { start.contentY = 0; lens.on = true; lens.toggle(120, 300) },
                            () => save("magnifier"),
                            () => { lens.on = Qt.binding(() => prefs.magnifier) },
                            () => firstRun.show(),
                            () => save("firstrun"),
                            () => firstRun.step = 1,
                            () => save("firstrun-accent"),
                            () => firstRun.open = false,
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
                    visible: !shell.fullscreen && !shell.sideways
                    z: 25   // stays visible over the Action Center, as on the phone
                    status: sysStatus
                    background: Qt.tint(Theme.background, Qt.rgba(Theme.chrome.r, Theme.chrome.g, Theme.chrome.b, actionCenter.progress))
                    clock24h: prefs.clock24h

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
                    rotationLocked: prefs.rotationLock
                    onToggleRotationLock: { prefs.rotationLock = !prefs.rotationLock; prefs.write() }
                    order: prefs.quickActions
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
                    media: nowPlaying
                }

                SearchPanel {
                    id: search
                    anchors.fill: parent
                    anchors.bottomMargin: nav.height
                    z: 15
                    apps: apps
                    onLaunch: (i) => shell.launch(i, apps.names[i], apps.icons[i])
                    onOpenContact: (id, name) => shell.launchPin("mosaic-people --contact " + id, name, "")
                }

                Timer { id: doubleTap; interval: 350 }

                // The on-screen keyboard, just above the navigation bar.
                // The keyboard turns with the app: same geometry as appRotor, but
                // above everything else. Sideways it spans the long edge with
                // wide, short keys (about half the height), as on the phone.
                Item {
                    id: kbRotor
                    z: 90
                    x: appRotor.x
                    y: appRotor.y
                    width: appRotor.width
                    height: appRotor.height
                    rotation: appRotor.rotation
                    // The hidden keyboard waits just below the rotor, which ends
                    // above the navigation bar: keep it from showing there.
                    clip: true

                    // Key clicks (Configurações > Teclado > Sons das teclas).
                    KeyClick {}

                    InputPanel {
                        id: keyboard
                        width: parent.width
                        readonly property real shownHeight: active ? height : 0
                        y: active ? parent.height - height : parent.height
                        Behavior on y { NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }
                    }
                }
                Binding {
                    target: Theme
                    property: "keyboardAspect"
                    value: shell.sideways ? kbRotor.width / (kbRotor.height * 0.5) : 3250 / 2310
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
                    background: prefs.lockBackground
                    onUnlockedNow: if (shell.mode === "home") { start.turnProgress = 1; start.turnstileIn() }
                    media: nowPlaying
                    showNotifications: prefs.lockNotifications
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

                // Alarms (Alarmes) and calendar reminders (Calendário) ring here,
                // whether or not their apps are open.
                AlarmBanner {
                    id: alarmBanner
                    z: 105
                    snoozeMinutes: schedule.snoozeMinutes
                    onWoke: if (screen.off) screen.wake()
                }
                Timer {
                    interval: 5000
                    running: true
                    repeat: true
                    triggeredOnStart: true
                    property string lastBackup: ""
                    onTriggered: {
                        const now = new Date()
                        const due = JSON.parse(schedule.check(now.getDay(), now.getHours(), now.getMinutes(),
                                                              Math.floor(now.getTime() / 1000)))
                        for (const a of due.alarms || [])
                            alarmBanner.ring({ kind: "alarm", title: Qt.formatTime(now, "HH:mm"),
                                               detail: a.label || "", sound: a.sound.startsWith("/") ? "file://" + a.sound : a.sound })
                        for (const r of due.reminders || [])
                            alarmBanner.ring({ kind: "reminder", title: r.title, detail: r.body || "", sound: "" })
                        // Automatic backup, once a night at 3:00.
                        const today = now.toDateString()
                        if (prefs.backupAuto && now.getHours() === 3 && now.getMinutes() === 0 && lastBackup !== today) {
                            lastBackup = today
                            apps.runBackground("mosaic-settings --backup")
                        }
                    }
                }

                // First start: welcome and accent colour, once.
                FirstRun {
                    id: firstRun
                    z: 99
                    onFinished: { prefs.firstRunDone = true; prefs.write() }
                    Connections {
                        target: prefs
                        // Not during the --screenshots walks (they show it themselves).
                        function onFirstRunDoneChanged() {
                            const walking = Qt.application.arguments.some(a => a.startsWith("--screenshots") || a.startsWith("--polish-shots"))
                            if (!prefs.firstRunDone && !walking) firstRun.show()
                        }
                    }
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
                // Night light (Configurações > Tela): a warm veil over everything,
                // always or between the chosen hours. Touches pass through.
                Rectangle {
                    id: nightVeil
                    anchors.fill: parent
                    z: 280
                    color: "#ff8c1a"
                    property bool scheduled: true
                    function isInWindow(now) {
                        const toMin = t => { const [h, m] = t.split(":").map(Number); return h * 60 + (m || 0) }
                        const n = now.getHours() * 60 + now.getMinutes()
                        const from = toMin(prefs.nightLightStart), to = toMin(prefs.nightLightEnd)
                        // A window past midnight (21:00 to 07:00) wraps around.
                        return from <= to ? n >= from && n < to : n >= from || n < to
                    }
                    function refresh() { scheduled = !prefs.nightLightSchedule || isInWindow(new Date()) }
                    readonly property bool lit: prefs.nightLight && scheduled
                    opacity: lit ? prefs.nightLightStrength / 100 * 0.3 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 600 } }
                    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: nightVeil.refresh() }
                    Connections {
                        target: prefs
                        function onNightLightScheduleChanged() { nightVeil.refresh() }
                        function onNightLightStartChanged() { nightVeil.refresh() }
                        function onNightLightEndChanged() { nightVeil.refresh() }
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
                        // Glance: the lowest backlight step, for the dim clock.
                        if (prefs.glance) sysStatus.setBacklight(0.01)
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
                    onTriggered: {
                        if (curtain.shown || alarmBanner.shown || shell.isIdleInhibited()) { restart(); return }
                        screen.sleep()
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    z: 300
                    color: "black"
                    visible: screen.off
                    MouseArea {
                        anchors.fill: parent
                        // With the glance screen on, a double tap wakes the phone.
                        onDoubleClicked: if (prefs.glance) screen.wake()
                    }

                    // Glance screen: time and date in dim grey; it moves a little
                    // every minute so no pixel stays lit for long.
                    Column {
                        id: glanceClock
                        visible: prefs.glance
                        x: Theme.pageMargin
                        property date now: new Date()
                        Timer {
                            interval: 60000
                            running: screen.off && prefs.glance
                            repeat: true
                            triggeredOnStart: true
                            onTriggered: {
                                glanceClock.now = new Date()
                                glanceClock.y = shell.height * (0.15 + Math.random() * 0.45)
                            }
                        }
                        Text {
                            text: Qt.formatTime(glanceClock.now, prefs.clock24h ? "HH:mm" : "h:mm")
                            color: "#808080"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontHuge
                            font.weight: Font.Light
                        }
                        Text {
                            leftPadding: 4
                            text: glanceClock.now.toLocaleDateString(Qt.locale(), "dddd, d 'de' MMMM")
                            color: "#606060"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontMedium
                        }
                    }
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

                // Fullscreen app: a swipe up from the bottom edge shows the
                // navigation bar for a moment, over the app.
                Timer { id: navPeek; interval: 3000 }
                Item {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 18
                    z: 89
                    enabled: shell.fullscreen && !navPeek.running
                    DragHandler {
                        target: null
                        xAxis.enabled: false
                        onTranslationChanged: if (active && translation.y < -20) navPeek.restart()
                    }
                }

                NavBar {
                    id: nav
                    iconRotation: shell.angle
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    anchors.bottomMargin: shell.fullscreen && !navPeek.running ? -height : 0
                    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.durationFast; easing.type: Easing.OutCubic } }
                    z: 89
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
