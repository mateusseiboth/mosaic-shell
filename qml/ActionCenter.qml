import QtQuick
import Mosaic.Controls

// Action Center: pulled down from the status bar. Date and "all settings"
// at the top, quick actions (one row, or all with "expandir"), brightness,
// then notifications grouped by app. Drag the handle up (or press back) to close.
Item {
    id: ac

    property var status          // SystemStatus
    property var notifications   // Notifications
    // 0 = closed, 1 = fully open. Driven by drags in Main.qml and by open()/close().
    property real progress: 0
    readonly property bool isOpen: progress > 0.5
    property bool expanded: false

    signal openSettings()
    signal openApp(string desktopEntry)
    signal toggleRotationLock()
    signal lockRequested()
    // Do not disturb: no toasts (the shell owns the flag).
    property bool quiet: false
    signal toggleQuiet()
    property bool rotationLocked: false
    // Quick actions chosen in Configurações (keys, in order); empty = all, in
    // the default order. The first four are the row shown when collapsed.
    property var order: []
    readonly property var shown: {
        const byKey = {}
        for (const a of actions) byKey[a.key] = a
        const picked = order.map(k => byKey[k]).filter(a => a !== undefined)
        return picked.length > 0 ? picked : actions
    }
    // Maps a desktop id to an icon URL (the shell knows the installed apps).
    property var iconFor: (id) => ""

    function open() { anim.to = 1; anim.restart() }
    function close() { anim.to = 0; anim.restart() }
    function settle() { progress > 0.35 ? open() : close() }
    NumberAnimation { id: anim; target: ac; property: "progress"; duration: Theme.durationNormal; easing.type: Easing.OutCubic }

    visible: progress > 0
    clip: true

    // Today's date, refreshed each time the sheet comes down.
    property date today: new Date()
    onVisibleChanged: if (visible) today = new Date()

    Rectangle {
        id: sheet
        width: parent.width
        height: parent.height
        y: (ac.progress - 1) * height
        color: Theme.background

        // Taps on empty space go nowhere (but don't reach the apps below).
        MouseArea { anchors.fill: parent }

        Rectangle {
            id: top
            width: parent.width
            height: topColumn.height + Theme.margin * 2
            color: Theme.chrome

            Column {
                id: topColumn
                y: 30
                x: Theme.margin
                width: parent.width - Theme.margin * 2
                spacing: Theme.margin

                Item {
                    width: parent.width
                    height: 24
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ac.today.toLocaleDateString(Qt.locale(), "dddd, d 'de' MMMM")
                        color: Theme.foreground
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSmall
                        font.weight: Font.DemiBold
                    }
                    Tilt {
                        anchors.right: parent.right
                        width: allSettings.width + 26
                        height: parent.height
                        onClicked: { ac.close(); ac.openSettings() }
                        Row {
                            id: allSettings
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Icon { name: "settings"; size: 16; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: "Todas as configurações"
                                color: Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }
                        }
                    }
                }

                // ---- Quick actions
                Grid {
                    id: quick
                    columns: 4
                    spacing: 4
                    readonly property real cell: (topColumn.width - spacing * 3) / 4

                    Repeater {
                        model: ac.expanded ? ac.shown.length : Math.min(4, ac.shown.length)
                        delegate: Tilt {
                            id: qa
                            required property int index
                            readonly property var action: ac.shown[index]
                            readonly property bool on: action.on()
                            readonly property bool usable: action.available()
                            width: quick.cell
                            height: 66
                            tiltEnabled: usable
                            onClicked: if (usable) action.toggle()

                            Rectangle {
                                anchors.fill: parent
                                color: qa.on ? Theme.accent : Theme.chromeLight
                                opacity: qa.usable ? 1 : 0.45
                            }
                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 11
                                name: qa.action.icon
                                size: 22
                                color: qa.on ? "#ffffff" : Theme.foreground
                                opacity: qa.usable ? 1 : 0.5
                            }
                            Text {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 5 }
                                horizontalAlignment: Text.AlignHCenter
                                text: qa.action.label
                                elide: Text.ElideRight
                                color: qa.on ? "#ffffff" : Theme.foreground
                                opacity: qa.usable ? 1 : 0.5
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                        }
                    }
                }

                Text {
                    anchors.right: parent.right
                    visible: ac.shown.length > 4
                    text: ac.expanded ? "Recolher" : "Expandir"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: ac.expanded = !ac.expanded }
                }

                // Brightness, when there is a backlight to control.
                Row {
                    visible: ac.status && ac.status.brightness >= 0
                    width: parent.width
                    spacing: 10
                    Icon { name: "brightness_high"; size: 20; anchors.verticalCenter: parent.verticalCenter }
                    Slider {
                        width: parent.width - 30
                        from: 0; to: 1
                        value: ac.status ? Math.max(0, ac.status.brightness) : 0
                        onMoved: ac.status.setBacklight(value)
                    }
                }
            }
        }

        // ---- Notifications
        Item {
            id: notifHeader
            anchors.top: top.bottom
            width: parent.width
            height: 44
            Text {
                x: Theme.margin
                anchors.verticalCenter: parent.verticalCenter
                text: ac.notifications && ac.notifications.count > 0 ? "Notificações" : "Nenhuma notificação nova"
                color: Theme.subtle
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Text {
                visible: ac.notifications && ac.notifications.count > 0
                anchors.right: parent.right
                anchors.rightMargin: Theme.margin
                anchors.verticalCenter: parent.verticalCenter
                text: "Limpar tudo"
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pixelSize: 13
                MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: ac.notifications.clearAll() }
            }
        }

        ListView {
            id: list
            anchors { top: notifHeader.bottom; left: parent.left; right: parent.right; bottom: handle.top }
            clip: true
            model: ac.notifications ? JSON.parse(ac.notifications.json) : []
            section.property: "app"
            section.delegate: Row {
                required property string section
                x: Theme.margin
                height: 34
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: section
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                }
            }
            delegate: Item {
                id: n
                required property var modelData
                width: ListView.view.width
                height: (buttons.visible ? buttons.y + buttons.height : body.y + body.height) + 12

                // Swipe right to dismiss: it slides off, then goes; a short
                // swipe glides back.
                property real restX: 0
                x: drag.active ? Math.max(0, drag.translation.x) : restX
                opacity: 1 - Math.max(0, x) / width
                Behavior on x { enabled: !drag.active; NumberAnimation { duration: Theme.durationNormal; easing.type: Easing.OutCubic } }
                DragHandler {
                    id: drag
                    target: null
                    yAxis.enabled: false
                    onActiveChanged: if (!active && translation.x > n.width * 0.3) {
                        n.restX = n.width
                        dismissLater.start()
                    }
                }
                Timer {
                    id: dismissLater
                    interval: Theme.durationNormal
                    onTriggered: ac.notifications.dismiss(n.modelData.id)
                }
                TapHandler {
                    onTapped: {
                        ac.notifications.activate(n.modelData.id)
                        ac.close()
                        if (n.modelData.desktop_entry) ac.openApp(n.modelData.desktop_entry)
                    }
                }

                Rectangle {
                    id: iconBox
                    x: Theme.margin
                    y: 6
                    width: 32; height: 32
                    color: Theme.accent
                    Image {
                        anchors.centerIn: parent
                        width: 22; height: 22
                        source: ac.iconFor(n.modelData.desktop_entry) || n.modelData.icon
                        sourceSize: Qt.size(44, 44)
                        fillMode: Image.PreserveAspectFit
                    }
                }
                Text {
                    id: title
                    anchors.left: iconBox.right
                    anchors.leftMargin: 10
                    anchors.right: time.left
                    y: 4
                    text: n.modelData.summary
                    elide: Text.ElideRight
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontNormal
                    font.weight: Font.DemiBold
                }
                Text {
                    id: time
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.margin
                    anchors.baseline: title.baseline
                    text: Qt.formatTime(new Date(n.modelData.time * 1000), "HH:mm")
                    color: Theme.subtle
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }
                Text {
                    id: body
                    anchors.left: title.left
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.margin
                    anchors.top: title.bottom
                    text: n.modelData.body
                    visible: text.length > 0
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    wrapMode: Text.Wrap
                    color: Theme.subtle
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSmall
                }

                // The app's buttons ("Responder", "Marcar como lida"…), as on 10 Mobile.
                Flow {
                    id: buttons
                    visible: (n.modelData.actions || []).length > 0
                    anchors.left: title.left
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.margin
                    anchors.top: body.visible ? body.bottom : title.bottom
                    anchors.topMargin: 8
                    spacing: 6
                    Repeater {
                        model: n.modelData.actions || []
                        delegate: Tilt {
                            id: actionButton
                            required property var modelData
                            width: actionLabel.implicitWidth + 24
                            height: 34
                            onClicked: {
                                ac.notifications.invoke(n.modelData.id, actionButton.modelData.key)
                                ac.close()
                            }
                            Rectangle {
                                anchors.fill: parent
                                color: actionButton.pressed ? Theme.accent : Theme.chromeLight
                            }
                            Text {
                                id: actionLabel
                                anchors.centerIn: parent
                                text: actionButton.modelData.label
                                color: actionButton.pressed ? "#ffffff" : Theme.foreground
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSmall
                            }
                        }
                    }
                }
            }
        }

        // Handle at the bottom: drag up (or tap) to close.
        Item {
            id: handle
            anchors.bottom: parent.bottom
            width: parent.width
            height: 40
            Rectangle {
                anchors.centerIn: parent
                width: 36; height: 4
                color: Theme.subtle
            }
            DragHandler {
                target: null
                xAxis.enabled: false
                onTranslationChanged: if (active) ac.progress = Math.max(0, Math.min(1, 1 + translation.y / ac.height))
                onActiveChanged: if (!active) ac.settle()
            }
            TapHandler { onTapped: ac.close() }
        }
    }

    // ---- Quick action definitions
    readonly property var actions: [
        { icon: "wifi", key: "wifi", label: "Wi-Fi",
          on: () => !!(status && status.wifiEnabled), available: () => !!status,
          toggle: () => status.setWifi(!status.wifiEnabled) },
        { icon: "bluetooth", key: "bluetooth", label: "Bluetooth",
          on: () => !!(status && status.btEnabled), available: () => !!(status && status.btAvailable),
          toggle: () => status.setBluetooth(!status.btEnabled) },
        { icon: "airplane", key: "airplane", label: "Modo avião",
          on: () => !!(status && !status.wifiEnabled && !status.wwanEnabled && !status.btEnabled),
          available: () => !!status,
          toggle: () => status.setAirplane(status.wifiEnabled || status.wwanEnabled || status.btEnabled) },
        { icon: "arrow_rotate_clockwise", key: "rotation", label: "Bloq. rotação",
          on: () => ac.rotationLocked, available: () => true,
          toggle: () => ac.toggleRotationLock() },
        { icon: "speaker_mute", key: "mute", label: "Silencioso",
          on: () => !!(status && status.muted), available: () => !!(status && status.volume >= 0),
          toggle: () => status.setMute(!status.muted) },
        { icon: "camera", key: "camera", label: "Câmera",
          on: () => false, available: () => true,
          toggle: () => { ac.close(); ac.openApp("camera") } },
        { icon: "flashlight", key: "flashlight", label: "Lanterna",
          on: () => !!(status && status.torchOn), available: () => !!(status && status.torchAvailable),
          toggle: () => status.setTorch(!status.torchOn) },
        { icon: "cellular", key: "cellular", label: "Dados celulares",
          on: () => !!(status && status.wwanEnabled), available: () => !!(status && status.cellStrength >= 0),
          toggle: () => status.setMobileData(!status.wwanEnabled) },
        { icon: "alert", key: "quiet", label: "Não perturbe",
          on: () => ac.quiet, available: () => true,
          toggle: () => ac.toggleQuiet() },
        { icon: "location", key: "location", label: "Localização",
          on: () => false, available: () => false, toggle: () => {} },
        { icon: "hotspot", key: "hotspot", label: "Hotspot",
          on: () => false, available: () => false, toggle: () => {} },
        { icon: "battery_10", key: "battery_saver", label: "Econ. bateria",
          on: () => !!(status && status.batterySaverOn), available: () => !!(status && status.saverAvailable),
          toggle: () => status.setBatterySaver(!status.batterySaverOn) },
        { icon: "settings", key: "settings", label: "Configurações",
          on: () => false, available: () => true,
          toggle: () => { ac.close(); ac.openSettings() } },
        { icon: "lock_closed", key: "lock", label: "Bloquear",
          on: () => false, available: () => true,
          toggle: () => { ac.close(); ac.lockRequested() } }
    ]
}
