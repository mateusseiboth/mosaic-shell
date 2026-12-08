//! QML elements for system state (`SystemStatus`) and notifications
//! (`Notifications`). Both do their D-Bus work on threads of their own and
//! hand results back to the Qt thread.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(i32, battery)]
        #[qproperty(bool, charging)]
        #[qproperty(bool, wifi_enabled)]
        #[qproperty(i32, wifi_strength)]
        #[qproperty(QString, wifi_ssid)]
        #[qproperty(bool, wwan_enabled)]
        #[qproperty(i32, cell_strength)]
        #[qproperty(QString, cell_tech)]
        #[qproperty(bool, bt_available)]
        #[qproperty(bool, bt_enabled)]
        #[qproperty(f64, brightness)]
        #[qproperty(i32, volume)]
        #[qproperty(bool, muted)]
        #[qproperty(bool, no_sim)]
        #[qproperty(bool, torch_available)]
        #[qproperty(bool, torch_on)]
        #[qproperty(bool, saver_available)]
        #[qproperty(bool, battery_saver_on)]
        type SystemStatus = super::SystemStatusRust;

        #[qinvokable]
        fn set_wifi(self: &SystemStatus, on: bool);
        #[qinvokable]
        fn set_bluetooth(self: &SystemStatus, on: bool);
        #[qinvokable]
        fn set_airplane(self: &SystemStatus, on: bool);
        #[qinvokable]
        fn set_backlight(self: &SystemStatus, value: f64);
        #[qinvokable]
        fn volume_step(self: &SystemStatus, percent: i32);
        #[qinvokable]
        fn set_volume_level(self: &SystemStatus, value: f64);
        #[qinvokable]
        fn set_mute(self: &SystemStatus, on: bool);
        #[qinvokable]
        fn set_torch(self: &SystemStatus, on: bool);
        #[qinvokable]
        fn set_mobile_data(self: &SystemStatus, on: bool);
        /// Screen on/off: backlight to 0 and back to where it was.
        #[qinvokable]
        fn set_screen(self: &SystemStatus, on: bool);
        /// Battery saver (power-profiles-daemon's power-saver profile).
        #[qinvokable]
        fn set_battery_saver(self: &SystemStatus, on: bool);

        #[qobject]
        #[qml_element]
        /// JSON array of notifications, newest first.
        #[qproperty(QString, json)]
        #[qproperty(i32, count)]
        /// False when another notification server owns the bus name.
        #[qproperty(bool, available)]
        type Notifications = super::NotificationsRust;

        #[qinvokable]
        fn dismiss(self: Pin<&mut Notifications>, id: i32);
        #[qinvokable]
        fn activate(self: Pin<&mut Notifications>, id: i32);
        #[qinvokable]
        fn clear_all(self: Pin<&mut Notifications>);
        /// A button on notification `id` (`key` from its actions).
        #[qinvokable]
        fn invoke(self: Pin<&mut Notifications>, id: i32, key: &QString);

        #[qsignal]
        fn arrived(self: Pin<&mut Notifications>, id: i32, app: &QString, summary: &QString, body: &QString, icon: &QString);
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, display_name)]
        #[qproperty(bool, checking)]
        type Session = super::SessionRust;

        /// Check the PIN/password with PAM; answers with unlocked() or rejected().
        #[qinvokable]
        fn unlock(self: Pin<&mut Session>, secret: &QString);
        #[qinvokable]
        fn power_off(self: &Session);
        #[qinvokable]
        fn reboot(self: &Session);
        /// Where to save a new screenshot (~/Pictures/Screenshots/…png, folder created).
        #[qinvokable]
        fn screenshot_path(self: &Session) -> QString;
        /// GTK / libadwaita apps: light or dark style and the accent nearest to `accent` ("#rrggbb").
        #[qinvokable]
        fn apply_desktop_theme(self: &Session, accent: &QString, light: bool);

        #[qsignal]
        fn unlocked(self: Pin<&mut Session>);
        #[qsignal]
        fn rejected(self: Pin<&mut Session>);
    }

    impl cxx_qt::Threading for Session {}
    impl cxx_qt::Initialize for Session {}

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        /// True when at least one button device could be opened.
        #[qproperty(bool, available)]
        type HardwareKeys = super::HardwareKeysRust;

        /// Power key went down (true) or up (false).
        #[qsignal]
        fn power(self: Pin<&mut HardwareKeys>, down: bool);
        #[qsignal]
        fn volume_up(self: Pin<&mut HardwareKeys>);
        #[qsignal]
        fn volume_down(self: Pin<&mut HardwareKeys>);
        /// Some input happened (touch…): keep the screen on.
        #[qsignal]
        fn activity(self: Pin<&mut HardwareKeys>);
    }

    impl cxx_qt::Threading for HardwareKeys {}
    impl cxx_qt::Initialize for HardwareKeys {}

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        /// False when the agent couldn't register (another agent, no polkit).
        #[qproperty(bool, available)]
        #[qproperty(bool, checking)]
        type PolkitAgent = super::PolkitAgentRust;

        /// Check the password for request `cookie`; answers with done() or rejected().
        #[qinvokable]
        fn answer(self: Pin<&mut PolkitAgent>, cookie: &QString, password: &QString);
        #[qinvokable]
        fn cancel(self: &PolkitAgent, cookie: &QString);

        #[qsignal]
        fn ask(self: Pin<&mut PolkitAgent>, cookie: &QString, message: &QString, user: &QString);
        #[qsignal]
        fn cancelled(self: Pin<&mut PolkitAgent>, cookie: &QString);
        #[qsignal]
        fn done(self: Pin<&mut PolkitAgent>, cookie: &QString);
        #[qsignal]
        fn rejected(self: Pin<&mut PolkitAgent>, cookie: &QString);
    }

    impl cxx_qt::Threading for PolkitAgent {}
    impl cxx_qt::Initialize for PolkitAgent {}

    impl cxx_qt::Threading for SystemStatus {}
    impl cxx_qt::Initialize for SystemStatus {}
    impl cxx_qt::Threading for Notifications {}
    impl cxx_qt::Initialize for Notifications {}
}

use core::pin::Pin;
use std::sync::mpsc::{self, RecvTimeoutError, Sender};
use std::time::Duration;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::notifications::{self, Event, Notification, Reply};
use crate::system::{self, Command, Status};

// ---------------------------------------------------------------------------
// SystemStatus

#[derive(Default)]
pub struct SystemStatusRust {
    battery: i32,
    charging: bool,
    wifi_enabled: bool,
    wifi_strength: i32,
    wifi_ssid: QString,
    wwan_enabled: bool,
    cell_strength: i32,
    cell_tech: QString,
    bt_available: bool,
    bt_enabled: bool,
    brightness: f64,
    volume: i32,
    muted: bool,
    no_sim: bool,
    torch_available: bool,
    torch_on: bool,
    saver_available: bool,
    battery_saver_on: bool,
    commands: Option<Sender<Command>>,
}

impl cxx_qt::Initialize for qobject::SystemStatus {
    fn initialize(mut self: Pin<&mut Self>) {
        self.as_mut().apply(Status::default());
        let (tx, rx) = mpsc::channel::<Command>();
        self.as_mut().rust_mut().commands = Some(tx);
        let qt = self.qt_thread();

        std::thread::spawn(move || {
            // After block_on returns, zbus's helper thread keeps the connection running.
            let conn = zbus::block_on(zbus::Connection::system()).ok();
            let mut last: Option<Status> = None;
            loop {
                let status = zbus::block_on(system::read(conn.as_ref()));
                if last.as_ref() != Some(&status) {
                    last = Some(status.clone());
                    if qt.queue(move |o| o.apply(status)).is_err() {
                        return;
                    }
                }
                // Refresh every few seconds, or right after a command.
                match rx.recv_timeout(Duration::from_secs(3)) {
                    Ok(cmd) => zbus::block_on(system::apply(conn.as_ref(), cmd)),
                    Err(RecvTimeoutError::Timeout) => {}
                    Err(RecvTimeoutError::Disconnected) => return,
                }
            }
        });
    }
}

impl qobject::SystemStatus {
    fn apply(mut self: Pin<&mut Self>, s: Status) {
        self.as_mut().set_battery(s.battery);
        self.as_mut().set_charging(s.charging);
        self.as_mut().set_wifi_enabled(s.wifi_enabled);
        self.as_mut().set_wifi_strength(s.wifi_strength);
        self.as_mut().set_wifi_ssid(QString::from(&s.wifi_ssid));
        self.as_mut().set_wwan_enabled(s.wwan_enabled);
        self.as_mut().set_cell_strength(s.cell_strength);
        self.as_mut().set_cell_tech(QString::from(&s.cell_tech));
        self.as_mut().set_bt_available(s.bt_available);
        self.as_mut().set_bt_enabled(s.bt_enabled);
        self.as_mut().set_brightness(s.brightness);
        self.as_mut().set_volume(s.volume);
        self.as_mut().set_muted(s.muted);
        self.as_mut().set_no_sim(s.no_sim);
        self.as_mut().set_torch_available(s.torch_available);
        self.as_mut().set_torch_on(s.torch_on);
        self.as_mut().set_saver_available(s.saver_available);
        self.as_mut().set_battery_saver_on(s.battery_saver);
    }

    fn send(&self, cmd: Command) {
        if let Some(tx) = &self.commands {
            let _ = tx.send(cmd);
        }
    }
    fn set_wifi(&self, on: bool) {
        self.send(Command::Wifi(on));
    }
    fn set_bluetooth(&self, on: bool) {
        self.send(Command::Bluetooth(on));
    }
    fn set_airplane(&self, on: bool) {
        self.send(Command::Airplane(on));
    }
    fn set_backlight(&self, value: f64) {
        self.send(Command::Brightness(value));
    }
    fn volume_step(&self, percent: i32) {
        self.send(Command::VolumeStep(percent));
    }
    fn set_volume_level(&self, value: f64) {
        self.send(Command::Volume(value));
    }
    fn set_mute(&self, on: bool) {
        self.send(Command::Mute(on));
    }
    fn set_torch(&self, on: bool) {
        self.send(Command::Torch(on));
    }
    fn set_mobile_data(&self, on: bool) {
        self.send(Command::MobileData(on));
    }
    fn set_screen(&self, on: bool) {
        self.send(Command::Screen(on));
    }

    fn set_battery_saver(&self, on: bool) {
        self.send(Command::BatterySaver(on));
    }
}

// ---------------------------------------------------------------------------
// Notifications

#[derive(Default)]
pub struct NotificationsRust {
    json: QString,
    count: i32,
    available: bool,
    list: Vec<Notification>,
    replies: Option<Sender<Reply>>,
}

impl cxx_qt::Initialize for qobject::Notifications {
    fn initialize(mut self: Pin<&mut Self>) {
        // What was in the Action Center before a restart, renumbered clear of
        // the server's ids (which start at 1) and the SMS ones.
        let saved = std::fs::read_to_string(notifications::saved_path()).unwrap_or_default();
        let restored: Vec<Notification> = notifications::restore(&saved)
            .into_iter()
            .enumerate()
            .map(|(i, n)| Notification { id: RESTORED_FIRST_ID + i as u32, ..n })
            .collect();
        self.as_mut().rust_mut().list = restored;
        self.as_mut().publish();
        self.as_mut().set_available(true);
        let (tx, rx) = mpsc::channel::<Reply>();
        self.as_mut().rust_mut().replies = Some(tx);

        let qt = self.qt_thread();
        let qt_err = self.qt_thread();
        let qt_sms = self.qt_thread();
        let sink = Box::new(move |ev: Event| {
            let _ = qt.queue(move |o| o.on_event(ev));
        });
        // Incoming SMS notify even when Messaging isn't running.
        crate::sms::watch(Box::new(move |ev: Event| {
            let _ = qt_sms.queue(move |o| o.on_event(ev));
        }));
        std::thread::spawn(move || {
            if let Err(e) = notifications::run(sink, rx) {
                eprintln!("mosaic-shell: notification server not started: {e}");
                let _ = qt_err.queue(|mut o| o.as_mut().set_available(false));
            }
        });
    }
}

impl qobject::Notifications {
    fn on_event(mut self: Pin<&mut Self>, ev: Event) {
        match ev {
            Event::Added(n) => {
                let (id, app, summary, body, icon) = (n.id as i32, n.app.clone(), n.summary.clone(), n.body.clone(), n.icon.clone());
                let transient = n.transient;
                self.as_mut().rust_mut().list.insert(0, n);
                self.as_mut().publish();
                self.as_mut().arrived(id, &QString::from(&app), &QString::from(&summary), &QString::from(&body), &QString::from(&icon));
                // Transient: the toast was enough, it is not kept.
                if transient {
                    self.as_mut().rust_mut().list.retain(|n| n.id != id as u32);
                    self.as_mut().publish();
                }
            }
            Event::Removed(id) => {
                self.as_mut().rust_mut().list.retain(|n| n.id != id);
                self.as_mut().publish();
            }
        }
    }

    fn publish(mut self: Pin<&mut Self>) {
        save_notifications(&self.list);
        let grouped = notifications::group_by_app(&self.list);
        let json = serde_json::to_string(&grouped).unwrap_or_else(|_| "[]".into());
        let count = self.list.len() as i32;
        self.as_mut().set_json(QString::from(&json));
        self.as_mut().set_count(count);
    }

    fn reply(&self, r: Reply) {
        if let Some(tx) = &self.replies {
            let _ = tx.send(r);
        }
    }

    fn dismiss(mut self: Pin<&mut Self>, id: i32) {
        let id = id as u32;
        self.as_mut().rust_mut().list.retain(|n| n.id != id);
        self.as_mut().publish();
        // 2 = dismissed by the user
        self.reply(Reply::Closed { id, reason: 2 });
    }

    fn activate(mut self: Pin<&mut Self>, id: i32) {
        self.reply(Reply::Activated(id as u32));
        self.as_mut().dismiss(id);
    }

    fn invoke(mut self: Pin<&mut Self>, id: i32, key: &QString) {
        self.reply(Reply::Action { id: id as u32, key: key.to_string() });
        // Like the default action: the notification has done its job.
        let id = id as u32;
        self.as_mut().rust_mut().list.retain(|n| n.id != id);
        self.as_mut().publish();
    }

    fn clear_all(mut self: Pin<&mut Self>) {
        let ids: Vec<u32> = self.list.iter().map(|n| n.id).collect();
        self.as_mut().rust_mut().list.clear();
        self.as_mut().publish();
        for id in ids {
            self.reply(Reply::Closed { id, reason: 2 });
        }
    }
}

/// Restored notifications start here (SMS ones start at 1 000 000).
const RESTORED_FIRST_ID: u32 = 2_000_000;

/// Keep the Action Center across restarts (write then rename).
fn save_notifications(list: &[Notification]) {
    let path = notifications::saved_path();
    let Ok(body) = serde_json::to_string(list) else { return };
    if std::fs::read_to_string(&path).ok().as_deref() == Some(body.as_str()) {
        return;
    }
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let tmp = path.with_extension("json.tmp");
    if std::fs::write(&tmp, body).is_err() || std::fs::rename(&tmp, &path).is_err() {
        eprintln!("mosaic-shell: could not save {}", path.display());
    }
}

// ---------------------------------------------------------------------------
// Session: lock screen unlock and power off

#[derive(Default)]
pub struct SessionRust {
    display_name: QString,
    checking: bool,
}

impl cxx_qt::Initialize for qobject::Session {
    fn initialize(self: Pin<&mut Self>) {
        self.set_display_name(QString::from(&crate::session::display_name()));
    }
}

impl qobject::Session {
    fn unlock(mut self: Pin<&mut Self>, secret: &QString) {
        if *self.checking() {
            return;
        }
        self.as_mut().set_checking(true);
        let secret = secret.to_string();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let ok = crate::session::check(&secret);
            let _ = qt.queue(move |mut o| {
                o.as_mut().set_checking(false);
                if ok {
                    o.as_mut().unlocked();
                } else {
                    o.as_mut().rejected();
                }
            });
        });
    }

    fn power_off(&self) {
        std::thread::spawn(crate::session::power_off);
    }
    fn reboot(&self) {
        std::thread::spawn(crate::session::reboot);
    }
    fn apply_desktop_theme(&self, accent: &QString, light: bool) {
        crate::desktop_theme::apply(&accent.to_string(), light);
    }

    fn screenshot_path(&self) -> QString {
        QString::from(&crate::session::screenshot_path())
    }
}

// ---------------------------------------------------------------------------
// HardwareKeys: power and volume buttons straight from evdev

#[derive(Default)]
pub struct HardwareKeysRust {
    available: bool,
}

impl cxx_qt::Initialize for qobject::HardwareKeys {
    fn initialize(self: Pin<&mut Self>) {
        use crate::keys::{ACTIVITY, KEY_POWER, KEY_VOLUMEDOWN, KEY_VOLUMEUP};
        let qt = self.qt_thread();
        let opened = crate::keys::watch(Box::new(move |code, down| {
            let _ = qt.queue(move |mut o| match (code, down) {
                (KEY_POWER, d) => o.as_mut().power(d),
                (KEY_VOLUMEUP, true) => o.as_mut().volume_up(),
                (KEY_VOLUMEDOWN, true) => o.as_mut().volume_down(),
                (ACTIVITY, _) => o.as_mut().activity(),
                _ => {}
            });
        }));
        self.set_available(opened > 0);
    }
}

// ---------------------------------------------------------------------------
// PolkitAgent: password dialog for apps asking for admin rights

#[derive(Default)]
pub struct PolkitAgentRust {
    available: bool,
    checking: bool,
    handle: Option<crate::polkit::Handle>,
}

impl cxx_qt::Initialize for qobject::PolkitAgent {
    fn initialize(mut self: Pin<&mut Self>) {
        use crate::polkit::Event;
        let qt = self.qt_thread();
        let sink = Box::new(move |ev: Event| {
            let _ = qt.queue(move |mut o| match ev {
                Event::Ask { cookie, message, user } => {
                    o.as_mut().ask(&QString::from(&cookie), &QString::from(&message), &QString::from(&user))
                }
                Event::Cancelled(cookie) => o.as_mut().cancelled(&QString::from(&cookie)),
            });
        });
        match crate::polkit::start(sink) {
            Ok(h) => {
                self.as_mut().rust_mut().handle = Some(h);
                self.as_mut().set_available(true);
            }
            Err(e) => eprintln!("mosaic-shell: polkit agent not registered: {e}"),
        }
    }
}

impl qobject::PolkitAgent {
    fn answer(mut self: Pin<&mut Self>, cookie: &QString, password: &QString) {
        let Some(h) = self.handle.clone() else { return };
        self.as_mut().set_checking(true);
        let (cookie, password) = (cookie.to_string(), password.to_string());
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let ok = h.answer(&cookie, &password);
            let _ = qt.queue(move |mut o| {
                o.as_mut().set_checking(false);
                if ok {
                    o.as_mut().done(&QString::from(&cookie));
                } else {
                    o.as_mut().rejected(&QString::from(&cookie));
                }
            });
        });
    }

    fn cancel(&self, cookie: &QString) {
        if let Some(h) = &self.handle {
            h.cancel(&cookie.to_string());
        }
    }
}
