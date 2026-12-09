use std::path::{Path, PathBuf};
use std::process::Command;

use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

/// Where Qt keeps qtwaylandscanner: `qmake -query QT_HOST_LIBEXECS`.
fn qt_libexec() -> PathBuf {
    let qmake = std::env::var("QMAKE").unwrap_or_else(|_| "qmake6".into());
    let out = Command::new(&qmake).args(["-query", "QT_HOST_LIBEXECS"]).output().expect("qmake");
    PathBuf::from(String::from_utf8_lossy(&out.stdout).trim())
}

fn run_to_file(program: &Path, args: &[&str], xml: &Path, out: &Path) {
    let output = Command::new(program).args(args).arg(xml).output().unwrap_or_else(|e| panic!("{}: {e}", program.display()));
    assert!(output.status.success(), "{} failed", program.display());
    std::fs::write(out, output.stdout).expect("write generated protocol code");
}

/// C and Qt server code for the Wayland protocols the shell adds itself
/// (wlr-screencopy), generated into OUT_DIR.
fn generate_protocols() -> PathBuf {
    let generated = PathBuf::from(std::env::var("OUT_DIR").unwrap()).join("protocols");
    std::fs::create_dir_all(&generated).unwrap();
    let name = "wlr-screencopy-unstable-v1";
    let xml = PathBuf::from(format!("protocols/{name}.xml"));
    println!("cargo::rerun-if-changed={}", xml.display());
    let scanner = Path::new("wayland-scanner");
    let header = generated.join(format!("wayland-{name}-server-protocol.h"));
    let status = Command::new(scanner).arg("server-header").arg(&xml).arg(&header).status().expect("wayland-scanner");
    assert!(status.success());
    let code = generated.join(format!("{name}-protocol.c"));
    let status = Command::new(scanner).arg("private-code").arg(&xml).arg(&code).status().expect("wayland-scanner");
    assert!(status.success());
    let qt_scanner = qt_libexec().join("qtwaylandscanner");
    run_to_file(&qt_scanner, &["server-header"], &xml, &generated.join(format!("qwayland-server-{name}.h")));
    run_to_file(&qt_scanner, &["server-code"], &xml, &generated.join(format!("qwayland-server-{name}.cpp")));
    generated
}

/// Compiles the generated C protocol code. Runs after the cxx-qt build so the
/// static library comes after the code that uses it on the linker line.
fn compile_protocol_code(generated: &Path) {
    let code = generated.join("wlr-screencopy-unstable-v1-protocol.c");
    cc::Build::new().file(&code).include(generated).compile("mosaic-wayland-protocols");
    println!("cargo::rustc-link-lib=wayland-server");
}

fn main() {
    let protocols = generate_protocols();
    println!("cargo::rerun-if-changed=cpp");
    let files = [
        QmlFile::from("qml/Main.qml"),
        QmlFile::from("qml/StartScreen.qml"),
        QmlFile::from("qml/Tile.qml"),
        QmlFile::from("qml/AppList.qml"),
        QmlFile::from("qml/NavBar.qml"),
        QmlFile::from("qml/StatusBar.qml"),
        QmlFile::from("qml/ActionCenter.qml"),
        QmlFile::from("qml/Toast.qml"),
        QmlFile::from("qml/VolumePanel.qml"),
        QmlFile::from("qml/LockScreen.qml"),
        QmlFile::from("qml/PowerCurtain.qml"),
        QmlFile::from("qml/SearchPanel.qml"),
        QmlFile::from("qml/PolkitDialog.qml"),
        QmlFile::from("qml/AlarmBanner.qml"),
        QmlFile::from("qml/MediaControls.qml"),
        QmlFile::from("qml/FirstRun.qml"),
        QmlFile::from("qml/Magnifier.qml"),
        QmlFile::from("qml/ClipboardHelper.qml"),
    ];
    CxxQtBuilder::new_qml_module(QmlModule::new("Mosaic.Shell").qml_files(files))
        .qt_module("Quick")
        .qt_module("WaylandCompositor")
        .include_dir(&protocols)
        .cpp_file("cpp/screencopy.h")
        .cpp_file("cpp/screencopy.cpp")
        .cpp_file(protocols.join("qwayland-server-wlr-screencopy-unstable-v1.cpp"))
        .files(["src/bridge.rs", "src/bridge_system.rs", "src/bridge_schedule.rs"])
        .build();
    compile_protocol_code(&protocols);
}
