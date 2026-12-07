mod apps;
mod bridge;
mod bridge_system;
mod keys;
mod notifications;
mod polkit;
mod session;
mod sms;
mod system;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QString, QUrl};

fn main() {
    // Lets the shared Theme re-read ~/.config/mosaic/theme.ini (live accent changes).
    // SAFETY: set before any other thread starts.
    unsafe { std::env::set_var("QML_XHR_ALLOW_FILE_READ", "1") };
    // The shell's own keyboard, which also types into apps (text-input).
    if std::env::var_os("QT_IM_MODULE").is_none() {
        // SAFETY: as above.
        unsafe { std::env::set_var("QT_IM_MODULE", "qtvirtualkeyboard") };
    }
    // Windows Phone style keyboard (qml/keyboard/.../Styles/mosaic).
    if std::env::var_os("QT_VIRTUALKEYBOARD_STYLE").is_none() {
        // SAFETY: as above.
        unsafe { std::env::set_var("QT_VIRTUALKEYBOARD_STYLE", "mosaic") };
    }
    // A session started by greetd has no locale: Portuguese (Brazil) for the
    // shell's dates and the keyboard's first layout.
    if std::env::var("LANG").map(|l| l.is_empty() || l == "C" || l == "POSIX").unwrap_or(true) {
        // SAFETY: as above.
        unsafe { std::env::set_var("LANG", "pt_BR.UTF-8") };
    }
    let mut app = QGuiApplication::new();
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
    let dev = concat!(env!("CARGO_MANIFEST_DIR"), "/../mosaic-controls/qml");
    if std::path::Path::new(dev).join("Mosaic/Controls/qmldir").exists() {
        return dev.to_string();
    }
    "/usr/share/mosaic/qml".to_string()
}

/// Import path holding the keyboard style (QtQuick/VirtualKeyboard/Styles/
/// mosaic/style.qml): next to this crate in development, else the installed
/// /usr/share/mosaic/qml.
fn keyboard_path() -> String {
    let dev = concat!(env!("CARGO_MANIFEST_DIR"), "/qml/keyboard");
    if std::path::Path::new(dev).join("QtQuick/VirtualKeyboard/Styles/mosaic/style.qml").exists() {
        return dev.to_string();
    }
    "/usr/share/mosaic/qml".to_string()
}
