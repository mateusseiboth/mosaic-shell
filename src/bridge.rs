//! `AppModel` QML element: installed apps as parallel string lists, plus launch().

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qstringlist.h");
        type QStringList = cxx_qt_lib::QStringList;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QStringList, ids)]
        #[qproperty(QStringList, names)]
        #[qproperty(QStringList, icons)]
        #[qproperty(QStringList, glyphs)]
        #[qproperty(QStringList, execs)]
        type AppModel = super::AppModelRust;

        /// Launch app `index` on the compositor socket `socket`.
        #[qinvokable]
        fn launch(self: &AppModel, index: i32, socket: &QString) -> bool;

        /// If $XDG_RUNTIME_DIR/mosaic-screenshot-request exists, remove it and
        /// return where to save the screenshot; otherwise "".
        #[qinvokable]
        fn screenshot_requested(self: &AppModel) -> QString;

        /// Re-read the .desktop files.
        #[qinvokable]
        fn refresh(self: Pin<&mut AppModel>);
    }

    impl cxx_qt::Initialize for AppModel {}
}

use core::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::{QString, QStringList};

use crate::apps::{self, App};

#[derive(Default)]
pub struct AppModelRust {
    ids: QStringList,
    names: QStringList,
    icons: QStringList,
    glyphs: QStringList,
    execs: QStringList,
    apps: Vec<App>,
}

impl cxx_qt::Initialize for qobject::AppModel {
    fn initialize(self: Pin<&mut Self>) {
        self.refresh();
    }
}

impl qobject::AppModel {
    fn launch(&self, index: i32, socket: &QString) -> bool {
        let Some(app) = self.apps.get(index as usize) else { return false };
        match apps::launch(app, &socket.to_string()) {
            Ok(()) => true,
            Err(e) => {
                eprintln!("mosaic-shell: failed to launch {}: {e}", app.id);
                false
            }
        }
    }

    fn screenshot_requested(&self) -> QString {
        let Ok(dir) = std::env::var("XDG_RUNTIME_DIR") else { return QString::default() };
        let req = std::path::Path::new(&dir).join("mosaic-screenshot-request");
        if std::fs::remove_file(&req).is_ok() {
            QString::from(&format!("{dir}/mosaic-screenshot.png"))
        } else {
            QString::default()
        }
    }

    fn refresh(mut self: Pin<&mut Self>) {
        let list = apps::discover();
        let ids: QStringList = list.iter().map(|a| QString::from(&a.id)).collect();
        let names: QStringList = list.iter().map(|a| QString::from(&a.name)).collect();
        let icons: QStringList = list.iter().map(|a| QString::from(&a.icon)).collect();
        let glyphs: QStringList = list.iter().map(|a| QString::from(&a.glyph)).collect();
        let execs: QStringList = list.iter().map(|a| QString::from(&a.exec_name())).collect();
        self.as_mut().rust_mut().apps = list;
        self.as_mut().set_execs(execs);
        self.as_mut().set_glyphs(glyphs);
        self.as_mut().set_ids(ids);
        self.as_mut().set_names(names);
        self.as_mut().set_icons(icons);
    }
}
