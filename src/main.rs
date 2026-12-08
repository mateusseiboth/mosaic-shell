mod apps;
mod bridge;
mod bridge_schedule;
mod bridge_system;
mod calls;
mod desktop_theme;
mod driving;
mod keys;
mod live_tiles;
mod media;
mod notifications;
mod orientation;
mod paths;
mod png;
mod polkit;
mod power_profile;
mod schedule;
mod session;
mod sms;
mod system;

use std::path::Path;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

unsafe extern "C" {
    fn mosaic_register_screencopy();
}

fn main() {
    // Lets the shared Theme re-read ~/.config/mosaic/theme.ini (live accent changes).
    // SAFETY: set before any other thread starts.
    unsafe { std::env::set_var("QML_XHR_ALLOW_FILE_READ", "1") };
    // The shell's own keyboard, which also types into apps (text-input).
    // Always ours: as the compositor the shell is the input method for every
    // app. QT_IM_MODULES (Qt 6.7+) wins over QT_IM_MODULE, and a desktop
    // session sets both to ibus.
    // SAFETY: as above.
    unsafe {
        std::env::set_var("QT_IM_MODULE", "qtvirtualkeyboard");
        std::env::set_var("QT_IM_MODULES", "qtvirtualkeyboard");
    }
    // Windows Phone style keyboard (qml/keyboard/.../Styles/mosaic).
    if std::env::var_os("QT_VIRTUALKEYBOARD_STYLE").is_none() {
        // SAFETY: as above.
        unsafe { std::env::set_var("QT_VIRTUALKEYBOARD_STYLE", "mosaic") };
    }
    // ...and its Windows Phone layouts (qml/keyboard/layouts).
    if std::env::var_os("QT_VIRTUALKEYBOARD_LAYOUT_PATH").is_none() {
        // SAFETY: as above.
        unsafe { std::env::set_var("QT_VIRTUALKEYBOARD_LAYOUT_PATH", layouts_path()) };
    }
    // A session started by greetd has no locale: Portuguese (Brazil) for the
    // shell's dates and the keyboard's first layout.
    if std::env::var("LANG").map(|l| l.is_empty() || l == "C" || l == "POSIX").unwrap_or(true) {
        // SAFETY: as above.
        unsafe { std::env::set_var("LANG", "pt_BR.UTF-8") };
    }
    let mut app = QGuiApplication::new();
    // The wlr-screencopy extension (cpp/screencopy.cpp): `ScreencopyManager`
    // in the Mosaic.Screencopy QML module.
    // SAFETY: registers a QML type; called once, before QML loads.
    unsafe { mosaic_register_screencopy() };
    let mut engine = QQmlApplicationEngine::new();

    if let Some(app) = app.as_mut() {
        app.set_application_name(&QString::from("mosaic-shell"));
    }
    if let Some(mut engine) = engine.as_mut() {
        engine.as_mut().add_import_path(&QString::from(controls_path().as_str()));
        engine.as_mut().add_import_path(&QString::from(keyboard_path().as_str()));
        engine.load(&QUrl::from("qrc:/qt/qml/Mosaic/Shell/qml/Main.qml"));
    }
    if let Some(app) = app.as_mut() {
        std::process::exit(app.exec());
    }
}

/// Where the shared `Mosaic.Controls` QML module lives: $MOSAIC_QML_PATH,
/// a mosaic-controls checkout next to this one (development), or the
/// installed copy.
fn controls_path() -> String {
    if let Ok(p) = std::env::var("MOSAIC_QML_PATH") {
        return p;
    }
    let dev = Path::new(concat!(env!("CARGO_MANIFEST_DIR"), "/../mosaic-controls/qml"));
    paths::resolve(dev, Path::new(INSTALLED_QML), "Mosaic/Controls/qmldir").display().to_string()
}

/// Import path holding the keyboard style (QtQuick/VirtualKeyboard/Styles/
/// mosaic/style.qml).
fn keyboard_path() -> String {
    let dev = Path::new(concat!(env!("CARGO_MANIFEST_DIR"), "/qml/keyboard"));
    paths::resolve(dev, Path::new(INSTALLED_QML), "QtQuick/VirtualKeyboard/Styles/mosaic/style.qml")
        .display()
        .to_string()
}

/// The keyboard layouts: one folder per language plus `fallback`.
fn layouts_path() -> String {
    let dev = Path::new(concat!(env!("CARGO_MANIFEST_DIR"), "/qml/keyboard/layouts"));
    paths::resolve(dev, Path::new("/usr/share/mosaic/keyboard/layouts"), "fallback/main.qml")
        .display()
        .to_string()
}

const INSTALLED_QML: &str = "/usr/share/mosaic/qml";
