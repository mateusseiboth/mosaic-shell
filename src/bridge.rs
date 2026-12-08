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
        /// Ids of the most recently installed apps (newest .desktop files, up to 3, last 14 days).
        #[qproperty(QStringList, recent)]
        type AppModel = super::AppModelRust;

        /// Launch app `index` on the compositor socket `socket`.
        #[qinvokable]
        fn launch(self: &AppModel, index: i32, socket: &QString) -> bool;

        /// If $XDG_RUNTIME_DIR/mosaic-screenshot-request exists, remove it and
        /// return where to save the screenshot; otherwise "".
        #[qinvokable]
        fn screenshot_requested(self: &AppModel) -> QString;

        /// A Waydroid window appeared: have Android resize its freeform
        /// tasks to the whole display (root helper, shortly after and again).
        #[qinvokable]
        fn fit_waydroid(self: &AppModel);

        /// Live tile data by desktop id, as JSON {"id": {"count", "back": [...]}}.
        #[qinvokable]
        fn live_tiles(self: &AppModel) -> QString;

        /// Pin requests waiting to become Start tiles, as JSON
        /// [{"name","title","icon","exec","back"}]; they are consumed.
        #[qinvokable]
        fn take_pins(self: &AppModel) -> QString;

        /// Run a pinned tile's command on the compositor socket.
        #[qinvokable]
        fn launch_command(self: &AppModel, exec: &QString, socket: &QString) -> bool;

        /// Run a command with no window (nightly backup, screen reader).
        #[qinvokable]
        fn run_background(self: &AppModel, command: &QString) -> bool;

        /// Re-read the .desktop files.
        #[qinvokable]
        fn refresh(self: Pin<&mut AppModel>);

        /// The Start layout saved in ~/.config/mosaic/start.json ("" if none).
        #[qinvokable]
        fn load_start_layout(self: &AppModel) -> QString;

        /// Save the Start layout (JSON) and tell everyone it changed.
        #[qinvokable]
        fn save_start_layout(self: Pin<&mut AppModel>, json: &QString);

        #[qsignal]
        fn start_layout_changed(self: Pin<&mut AppModel>);

        /// An app exited with an error right after launch.
        #[qsignal]
        fn launch_failed(self: Pin<&mut AppModel>, id: &QString);
    }

    impl cxx_qt::Initialize for AppModel {}
    impl cxx_qt::Threading for AppModel {}
}

use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QString, QStringList};

use crate::apps::{self, App};
use crate::live_tiles;

#[derive(Default)]
pub struct AppModelRust {
    ids: QStringList,
    names: QStringList,
    icons: QStringList,
    glyphs: QStringList,
    execs: QStringList,
    recent: QStringList,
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
        let qt = self.qt_thread();
        let id = app.id.clone();
        let on_exit = Box::new(move || {
            let _ = qt.queue(move |mut o| o.as_mut().launch_failed(&QString::from(&id)));
        });
        match apps::launch(app, &socket.to_string(), on_exit) {
            Ok(()) => true,
            Err(e) => {
                eprintln!("mosaic-shell: failed to launch {}: {e}", app.id);
                false
            }
        }
    }

    fn fit_waydroid(&self) {
        const HELPER: &str = "/usr/local/libexec/mosaic-waydroid-fit";
        if !std::path::Path::new(HELPER).exists() {
            return;
        }
        std::thread::spawn(|| {
            // The task may only exist a moment after its window does.
            for delay in [700u64, 2500] {
                std::thread::sleep(std::time::Duration::from_millis(delay));
                let _ = std::process::Command::new("sudo").args(["-n", HELPER]).status();
            }
        });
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

    fn live_tiles(&self) -> QString {
        let all = live_tiles::load_live(&mosaic_cache());
        QString::from(&serde_json::to_string(&all).unwrap_or_else(|_| "{}".into()))
    }

    fn take_pins(&self) -> QString {
        let pins: Vec<serde_json::Value> = live_tiles::take_pins(&mosaic_cache())
            .into_iter()
            .map(|(name, pin)| {
                serde_json::json!({"name": name, "title": pin.title, "icon": pin.icon, "exec": pin.exec, "back": pin.back})
            })
            .collect();
        QString::from(&serde_json::to_string(&pins).unwrap_or_else(|_| "[]".into()))
    }

    fn run_background(&self, command: &QString) -> bool {
        crate::apps::run_in_background(&command.to_string())
            .map_err(|e| eprintln!("mosaic-shell: {command}: {e}"))
            .is_ok()
    }

    fn launch_command(&self, exec: &QString, socket: &QString) -> bool {
        let app = App {
            id: String::new(),
            name: String::new(),
            exec: exec.to_string(),
            icon: String::new(),
            glyph: String::new(),
            installed: None,
        };
        match apps::launch(&app, &socket.to_string(), Box::new(|| {})) {
            Ok(()) => true,
            Err(e) => {
                eprintln!("mosaic-shell: failed to run pinned tile: {e}");
                false
            }
        }
    }

    fn load_start_layout(&self) -> QString {
        QString::from(&std::fs::read_to_string(start_layout_path()).unwrap_or_default())
    }

    fn save_start_layout(mut self: Pin<&mut Self>, json: &QString) {
        let path = start_layout_path();
        let body = json.to_string();
        if std::fs::read_to_string(&path).ok().as_deref() == Some(body.as_str()) {
            return;
        }
        if let Some(dir) = path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        // Write then rename: a crash never leaves half a layout.
        let tmp = path.with_extension("json.tmp");
        if std::fs::write(&tmp, &body).is_ok() && std::fs::rename(&tmp, &path).is_ok() {
            self.as_mut().start_layout_changed();
        } else {
            eprintln!("mosaic-shell: could not save {}", path.display());
        }
    }

    fn refresh(mut self: Pin<&mut Self>) {
        let list = apps::discover();
        // Unchanged: keep the tiles as they are (no rebuild, no flicker).
        let same = list.len() == self.apps.len()
            && list.iter().zip(self.apps.iter()).all(|(a, b)| a.id == b.id && a.name == b.name && a.icon == b.icon);
        if same && !self.apps.is_empty() {
            return;
        }
        let ids: QStringList = list.iter().map(|a| QString::from(&a.id)).collect();
        let names: QStringList = list.iter().map(|a| QString::from(&a.name)).collect();
        let icons: QStringList = list.iter().map(|a| QString::from(&a.icon)).collect();
        let glyphs: QStringList = list.iter().map(|a| QString::from(&a.glyph)).collect();
        let execs: QStringList = list.iter().map(|a| QString::from(&a.exec_name())).collect();
        let recent: QStringList = apps::recent(&list, 3, 14).iter().map(QString::from).collect();
        self.as_mut().rust_mut().apps = list;
        self.as_mut().set_execs(execs);
        self.as_mut().set_recent(recent);
        self.as_mut().set_glyphs(glyphs);
        self.as_mut().set_ids(ids);
        self.as_mut().set_names(names);
        self.as_mut().set_icons(icons);
    }
}

/// ~/.cache/mosaic, where apps leave live tile data and pin requests.
fn mosaic_cache() -> std::path::PathBuf {
    let base = std::env::var("XDG_CACHE_HOME")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|_| std::path::PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".cache"));
    base.join("mosaic")
}

fn start_layout_path() -> std::path::PathBuf {
    let base = std::env::var("XDG_CONFIG_HOME")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|_| std::path::PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".config"));
    base.join("mosaic/start.json")
}
