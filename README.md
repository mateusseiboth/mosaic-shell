# mosaic-shell

A phone shell for Linux with the look and feel of Windows Phone 8.1 / 10 Mobile: Start screen with live tiles, the alphabetical app list, turnstile animations, on-screen navigation bar and task switcher.

The shell **is** the Wayland compositor (Qt Quick + QtWayland Compositor), so app windows are scene items it can animate. Every app opens full screen between the status bar and the navigation bar, as on a phone. The logic around it is in Rust ([cxx-qt](https://github.com/KDAB/cxx-qt)).

Developed for the Xiaomi 11 Lite 5G NE (`lisa`) running Arch Linux ARM on a mainline kernel, and on a desktop where it runs nested in a window.

| Start | Turnstile | All apps |
|---|---|---|
| ![Start](docs/screenshots/start.png) | ![Turnstile](docs/screenshots/turnstile.png) | ![All apps](docs/screenshots/applist.png) |

| Action Center | Expanded quick actions | Notification toast |
|---|---|---|
| ![Action Center](docs/screenshots/actioncenter.png) | ![Expanded](docs/screenshots/actioncenter-expanded.png) | ![Toast](docs/screenshots/toast.png) |

| Lock screen | Power off | Keyboard | Alarm |
|---|---|---|---|
| ![Lock](docs/screenshots/lock.png) | ![Power off](docs/screenshots/power.png) | ![Keyboard](docs/screenshots/keyboard.png) | ![Alarm](docs/screenshots/alarm.png) |

## Part of Mosaic

| Repository | What |
|---|---|
| **mosaic-shell** | Start, app list, window management, status bar, navigation |
| [mosaic-greeter](https://github.com/mateusseiboth/mosaic-greeter) | Login screen for greetd that lets you pick the session (Mosaic, Phosh, Plasma Mobile…) |
| [mosaic-controls](https://github.com/mateusseiboth/mosaic-controls) | Shared QML controls: Pivot, AppBar, tilt, toggles, theme, icons |
| [mosaic-settings](https://github.com/mateusseiboth/mosaic-settings) | Configurações: every Windows 10 Mobile settings category |
| [mosaic-phone](https://github.com/mateusseiboth/mosaic-phone) | Telefone: history, keypad, incoming and in-call screens |
| [mosaic-messaging](https://github.com/mateusseiboth/mosaic-messaging) | Mensagens: SMS conversations |
| [mosaic-people](https://github.com/mateusseiboth/mosaic-people) | Pessoas: contacts, contact card, vCard |
| [mosaic-calendar](https://github.com/mateusseiboth/mosaic-calendar) | Calendário: day, week, month and year, reminders |
| [mosaic-alarms](https://github.com/mateusseiboth/mosaic-alarms) | Alarmes |
| [mosaic-calculator](https://github.com/mateusseiboth/mosaic-calculator) | Calculadora |
| [mosaic-weather](https://github.com/mateusseiboth/mosaic-weather) | Clima: now, daily and hourly forecast |
| [mosaic-files](https://github.com/mateusseiboth/mosaic-files) | Arquivos: phone and SD card |
| [mosaic-mail](https://github.com/mateusseiboth/mosaic-mail) | Email: IMAP/SMTP accounts, conversations |
| [mosaic-notes](https://github.com/mateusseiboth/mosaic-notes) | Notas: notebooks, lists, checklists |
| [mosaic-recorder](https://github.com/mateusseiboth/mosaic-recorder) | Gravador de voz |
| [mosaic-maps](https://github.com/mateusseiboth/mosaic-maps) | Mapas: OpenStreetMap, search, directions |
| [mosaic-store](https://github.com/mateusseiboth/mosaic-store) | Loja: Flathub apps through Flatpak, Waydroid apps |
| [mosaic-camera](https://github.com/mateusseiboth/mosaic-camera) | Câmera |
| [mosaic-photos](https://github.com/mateusseiboth/mosaic-photos) | Fotos |
| [mosaic-music](https://github.com/mateusseiboth/mosaic-music) | Música |
| [mosaic-video](https://github.com/mateusseiboth/mosaic-video) | Vídeos |

## Status

Early work. It does today:

- Start screen: small / medium / wide tiles packed in four columns, live tiles that flip, a live clock tile, the tilt-and-sink press effect.
- Live tiles for any app: write `~/.cache/mosaic/tiles/<desktop id>.json` = `{"count": 3, "back": ["line", …]}` and the tile shows the count beside its glyph and turns over to the lines (Clima's `weather-tile.json` and Notas' `notes-tile.json` are read too). Pinned ("secondary") tiles: an app leaves `~/.cache/mosaic/pins/<name>.json` = `{"title", "icon", "exec", "back"?}` and the shell adds the tile to Start (kept in `start.json`); tapping it runs `exec`.
- Turnstile out when an app launches; the app window swings in; splash in the accent colour while it starts. Leaving an app, its window swings out before Start's tiles come in; after unlocking, Start's tiles come in too.
- First start ("vamos começar"): a welcome and the accent colour, once (`first_run_done` in `shell.ini`).
- Glance screen (`glance=true`, Configurações > Tela de bloqueio): with the screen "off", time and date in dim grey at the lowest backlight, moving every minute; a double tap wakes the phone.
- Modo de condução (`driving_*` in `shell.ini`, Configurações > Sistema): on while the chosen car is connected over Bluetooth (BlueZ). Notifications wait quietly in the Action Center; texts (and calls, if chosen) can be ignored, answered with an automatic SMS through ModemManager (once per person every 20 minutes, never to short codes) and read aloud with the voice from Configurações > Fala (Qt TextToSpeech).
- Lupa (`magnifier=true`): two fingers tapped twice zoom the whole screen 2x around them, again to zoom out; two fingers drag the view. Single touches still reach the apps.
- Narrador (`narrator=true`): Orca starts at login; Mosaic's controls carry names and roles for it.
- Automatic backup (`backup_auto=true`): `mosaic-settings --backup` runs every night at 3:00.
- Text notifications show the sender's name from People when the number is known.
- Search (the navigation bar's magnifier) finds apps and people (People's contacts), each under its own header; a person opens their card.
- App list (swipe left, or the arrow under the tiles) with letter headers and the letter jump grid.
- Tiles tilt toward the finger and sink at the centre, like on the phone.
- Navigation bar: back, Start, search. Hold back for the task switcher: cards side by side with the app's icon, name and ×; tap to switch, swipe down or × to close.
- Status bar with live data over D-Bus: cellular bars and network type (ModemManager), Wi-Fi strength (NetworkManager), battery and charging (UPower), clock.
- Action Center: pull down from the status bar. Quick actions that work (Wi-Fi, Bluetooth, airplane mode, mute, camera, settings), "Expandir" for the full set, brightness slider (logind), notifications grouped by app; tap to open, swipe right to dismiss, "Limpar tudo".
- Notification server (`org.freedesktop.Notifications`): any app's notifications show as a toast that drops from the top; their buttons (actions) appear in the Action Center; apps turned off in Configurações > Notificações (`notifications.ini`) stay quiet; the Action Center survives a restart (`~/.local/share/mosaic/notifications.json`). Hints from the spec are honoured: `desktop-entry` (icon and app), `image-data` (the picture, written to `~/.cache/mosaic/notifications/<id>.png`, shown when the app has no icon), `suppress-sound`, `transient` (toast only) and `urgency` 2 (shows even on silent).
- Screen sharing and screenshots for apps: the shell speaks wlr-screencopy (`cpp/screencopy.cpp`, the window's own rendering copied into the client's buffer), so `xdg-desktop-portal-wlr` can share the screen in video calls and the browser, and `grim` takes screenshots. Install `xdg-desktop-portal-wlr`, `dist/mosaic-portals.conf` as `/usr/share/xdg-desktop-portal/mosaic-portals.conf` and `dist/xdg-desktop-portal-wlr/Mosaic` as `/etc/xdg/xdg-desktop-portal-wlr/Mosaic` (one screen, no chooser, 30 frames a second). `tests/run-screencopy.sh` captures the running shell with a small C client.
- Android apps (Waydroid 1.6 or later): their notifications arrive through the same server (Waydroid forwards them over D-Bus, `desktop-entry=waydroid.<package>`), and copy and paste works both ways through `wl-copy`/`wl-paste` (Waydroid's clipboard service uses `pyclip`): the 1x1 window wl-clipboard opens to reach the clipboard never shows; it gets the keyboard for an instant and the app on screen gets it back. Install `wl-clipboard` and `python-pyclip` for it. What was copied stays pasteable after the app that copied it quits (`retainedSelection`). Android apps still type with Android's own keyboard: Waydroid's Wayland window speaks no text-input protocol.
- What is playing in any MPRIS player (Música, Firefox, mpv…) shows in the volume banner and on the lock screen with previous, play/pause and next.
- Incoming SMS (ModemManager) notify even when Messaging is closed.
- Volume keys show the volume banner (PipeWire through `wpctl`).
- On-screen keyboard (Qt Virtual Keyboard) measured from the Windows Phone 8 keyboard: ten flat keys a row on a dark board, lower-case letters, shift and backspace one and a half keys wide, `&123 , space . enter` underneath, the accent on the pressed key and its preview, a white shift key while latched (underlined for caps lock), accents on hold (á, ã, ç…), two pages of symbols, a phone pad for numbers and a language key (PT/EN) when more than one language is on (`keyboard_layouts` in `shell.ini`). It also types into apps over text-input. Word Flow: slide a finger across the letters to type a word (`keyboard_word_flow`); the trail shows in the accent colour, the word is typed as if tapped (so word suggestions still apply), traced words get a space between them and the next best guesses wait in the suggestion strip until another key is typed. Word lists (pt_BR, en_US) are in `qml/keyboard/Mosaic/Keyboard/words` (see the README there). Two quick spaces after a word type ". " (`keyboard_double_space_period`), sliding a finger along the space bar moves the cursor, and each key clicks unless `keyboard_sound=false` or the phone is on silent. The style lives in `qml/keyboard/QtQuick/VirtualKeyboard/Styles/mosaic` (derived from Qt's default style, GPL-3.0), the space bar, key click and their options in the `Mosaic.Keyboard` module (`qml/keyboard/Mosaic/Keyboard`) and the layouts in `qml/keyboard/layouts`; install them as `/usr/share/mosaic/qml/QtQuick/VirtualKeyboard/Styles/mosaic`, `/usr/share/mosaic/qml/Mosaic/Keyboard` and `/usr/share/mosaic/keyboard/layouts`. The shell sets `QT_IM_MODULE` and `QT_IM_MODULES` to its own keyboard and removes them, with `GTK_IM_MODULE` and `XMODIFIERS`, from the apps it starts, so a desktop session's ibus never takes over.
- Lock screen: clock, date and an icon per app with its notification count; swipe up for the PIN pad, checked with PAM (`dist/pam.d/mosaic`). A short press of the power key locks; holding it drops the "deslize para baixo para desligar" curtain (logind). Power off only acts on the device (`eglfs`) or with `MOSAIC_ALLOW_POWER=1`, so a nested test never turns the desktop off.
- The accent colour and the light or dark theme are shared by every app and change live (`~/.config/mosaic/theme.ini`, `accent` and `background=light|dark`); GTK / libadwaita apps follow them too (light or dark style and the nearest GNOME accent, through gsettings).
- Light theme: white Start with tiles in the accent colour, a light status bar with black icons, light Action Center, toasts and app list, a light keyboard (`#dddddd` board, `#f5f5f5` keys, black labels); the lock screen keeps its photo or accent and the navigation bar stays black.
- Alarms and calendar reminders ring even with their apps closed: the accent banner at the top, over the lock screen, with "adiar por" and "adiar" / "descartar" (reads `~/.config/mosaic/alarms.json` from Alarmes and `~/.local/share/mosaic/reminders.json` from Calendário).
- Screen rotation for apps (iio-sensor-proxy, off with the rotation lock): the app turns upright, the status bar hides, the navigation bar stays on its edge with its icons turned, and the keyboard turns with the app, spanning the long edge with wide, short keys. Start, the app list and the task switcher stay in portrait, as on the phone; upside down is ignored.
- Fullscreen apps (video, games) get the whole screen; swipe up from the bottom edge for the navigation bar. A playing video keeps the screen on (idle-inhibit).
- Dialogs (file chooser, about…) closing return to their app, not to Start.
- Wayland protocols for apps: xdg-shell, xdg-decoration, xdg-output, text-input (v2, and v3 for GTK), idle-inhibit and presentation-time when the installed QtWayland has them (wp_viewporter is not exposed to QML by QtWayland 6.11), linux-dmabuf, clipboard and drag and drop.
- Apps found from `.desktop` files; tile glyphs come from each app's `-symbolic` icon, drawn white.

Built-in apps live in their own repositories (table above). Next: live tile updates over D-Bus for any app.

### Session

`dist/mosaic-session` starts the shell on DRM/KMS. Once the compositor is up it exports `WAYLAND_DISPLAY=mosaic-0` and friends to D-Bus and systemd and starts `mosaic-session.target` (install `dist/systemd/mosaic-session.target` in `/usr/lib/systemd/user`), which brings up `graphical-session.target` and the XDG autostart entries; both stop when the shell exits. Portals use the GTK backend (`dist/mosaic-portals.conf`). X11 apps run when [xwayland-satellite](https://github.com/Supreeeme/xwayland-satellite) is installed: the session starts it on `:12` and the shell gives that display to the apps it launches.

The PIN is the user's password, so on the phone use a numeric password (as with other Linux phone shells).

## Building

Needs Rust, Qt 6 (Base, Declarative, Wayland Compositor), `wayland-scanner` and the libwayland-server headers (the shell generates the wlr-screencopy code), and at run time UPower, NetworkManager, ModemManager, BlueZ and WirePlumber (`wpctl`) for the status data and a checkout of [mosaic-controls](https://github.com/mateusseiboth/mosaic-controls) next to this one:

```sh
git clone https://github.com/mateusseiboth/mosaic-controls
git clone https://github.com/mateusseiboth/mosaic-shell
cd mosaic-shell
cargo run
```

On a desktop it opens a 432×960 window (a 1080×2400 phone at 2.5x) and acts as a nested compositor: apps launched from the tiles appear inside it. Fedora packages: `rust cargo qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwayland-devel wayland-devel`. Arch: `rust qt6-base qt6-declarative qt6-wayland wayland`.

Running nested inside a desktop session, the notification server stays off because the desktop already owns `org.freedesktop.Notifications`; run it under `dbus-run-session` to try notifications. Qt may send its log to the journal: set `QT_FORCE_STDERR_LOGGING=1` to see QML errors in the terminal.

`MOSAIC_QML_PATH` overrides where `Mosaic.Controls` is loaded from (default: `../mosaic-controls/qml`, then `/usr/share/mosaic/qml`).

Tests: `cargo test` for the Rust side; `tests/run-qml.sh` for the keyboard (space bar gestures, key click) with `qmltestrunner` under `xvfb-run`, since the offscreen platform has no input method; they tap, slide and trace with a real (synthetic) finger through the keyboard.

## Not affiliated with Microsoft

Mosaic is an independent project inspired by the Windows Phone design. It is not affiliated with or endorsed by Microsoft. Windows and Windows Phone are trademarks of Microsoft Corporation. Mosaic ships no Microsoft fonts, logos or sounds: text uses Selawik (OFL) when installed, and icons come from the open Fluent UI System Icons (MIT) and each app's own icon theme.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
