# mosaic-shell

A phone shell for Linux with the look and feel of Windows Phone 8.1 / 10 Mobile: Start screen with live tiles, the alphabetical app list, turnstile animations, on-screen navigation bar and task switcher.

The shell **is** the Wayland compositor (Qt Quick + QtWayland Compositor), so app windows are scene items it can animate. Every app opens full screen between the status bar and the navigation bar, as on a phone. The logic around it is in Rust ([cxx-qt](https://github.com/KDAB/cxx-qt)).

Developed for the Xiaomi 11 Lite 5G NE (`lisa`) running Arch Linux ARM on a mainline kernel, and on a desktop where it runs nested in a window.

| Start | Turnstile | All apps |
|---|---|---|
| ![Start](docs/screenshots/start.png) | ![Turnstile](docs/screenshots/turnstile.png) | ![All apps](docs/screenshots/applist.png) |

## Part of Mosaic

| Repository | What |
|---|---|
| **mosaic-shell** | Start, app list, window management, status bar, navigation |
| [mosaic-greeter](https://github.com/mateusseiboth/mosaic-greeter) | Login screen for greetd that lets you pick the session (Mosaic, Phosh, Plasma Mobile…) |
| [mosaic-controls](https://github.com/mateusseiboth/mosaic-controls) | Shared QML controls: Pivot, AppBar, tilt, toggles, theme, icons |

## Status

Early work. It does today:

- Start screen: small / medium / wide tiles packed in four columns, live tiles that flip, a live clock tile, the tilt-and-sink press effect.
- Turnstile out when an app launches; the app window swings in; splash in the accent colour while it starts.
- App list (swipe left, or the arrow under the tiles) with letter headers and the letter jump grid.
- Navigation bar: back, Start, search. Hold back for the task switcher: cards side by side, tap to switch, swipe down to close.
- Apps found from `.desktop` files; tile glyphs come from each app's `-symbolic` icon, drawn white.

Next: Action Center, a real status bar (signal, Wi-Fi, battery over D-Bus), volume and power UI, lock screen, live tile updates over D-Bus, and the built-in apps (Settings, Phone, Messaging, Music, Camera).

## Building

Needs Rust, Qt 6 (Base, Declarative, Wayland Compositor) and a checkout of [mosaic-controls](https://github.com/mateusseiboth/mosaic-controls) next to this one:

```sh
git clone https://github.com/mateusseiboth/mosaic-controls
git clone https://github.com/mateusseiboth/mosaic-shell
cd mosaic-shell
cargo run
```

On a desktop it opens a 432×960 window (a 1080×2400 phone at 2.5x) and acts as a nested compositor: apps launched from the tiles appear inside it. Fedora packages: `rust cargo qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwayland-devel`. Arch: `rust qt6-base qt6-declarative qt6-wayland`.

`MOSAIC_QML_PATH` overrides where `Mosaic.Controls` is loaded from (default: `../mosaic-controls/qml`, then `/usr/share/mosaic/qml`).

## Not affiliated with Microsoft

Mosaic is an independent project inspired by the Windows Phone design. It is not affiliated with or endorsed by Microsoft. Windows and Windows Phone are trademarks of Microsoft Corporation. Mosaic ships no Microsoft fonts, logos or sounds: text uses Selawik (OFL) when installed, and icons come from the open Fluent UI System Icons (MIT) and each app's own icon theme.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
