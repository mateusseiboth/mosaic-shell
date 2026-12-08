use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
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
        .files(["src/bridge.rs", "src/bridge_system.rs", "src/bridge_schedule.rs"])
        .build();
}
