use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
    let files = [
        QmlFile::from("qml/Main.qml"),
        QmlFile::from("qml/StartScreen.qml"),
        QmlFile::from("qml/Tile.qml"),
        QmlFile::from("qml/AppList.qml"),
        QmlFile::from("qml/NavBar.qml"),
        QmlFile::from("qml/StatusBar.qml"),
    ];
    CxxQtBuilder::new_qml_module(QmlModule::new("Mosaic.Shell").qml_files(files))
        .qt_module("Quick")
        .file("src/bridge.rs")
        .build();
}
