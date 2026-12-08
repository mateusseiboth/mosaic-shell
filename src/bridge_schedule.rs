//! `Schedule` QML element: rings alarms and shows calendar reminders while
//! the apps that set them are closed. QML calls `check()` every few seconds
//! with the local time (see schedule.rs for the files and the rules).
//!
//! `Telephony` QML element: tells the shell when a call starts and stops
//! ringing (see calls.rs).
//!
//! `Orientation` QML element: which way the phone is held (see orientation.rs).
//!
//! `Media` QML element: what any MPRIS player is playing, and its buttons
//! (see media.rs).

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
        /// Minutes an alarm sleeps on "adiar" (from alarms.json).
        #[qproperty(i32, snooze_minutes)]
        type Schedule = super::ScheduleRust;

        /// What is due now, as JSON: {"alarms":[…],"reminders":[…]}.
        /// `weekday` 0 = Sunday; `unix` in seconds.
        #[qinvokable]
        fn check(self: Pin<&mut Schedule>, weekday: i32, hour: i32, minute: i32, unix: i64) -> QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        type Telephony = super::TelephonyRust;

        /// A call started ringing (number may be empty: private number).
        #[qsignal]
        fn ringing(self: Pin<&mut Telephony>, number: &QString);
        /// No call rings any more.
        #[qsignal]
        fn silent(self: Pin<&mut Telephony>);
    }

    impl cxx_qt::Threading for Telephony {}
    impl cxx_qt::Initialize for Telephony {}

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        /// Clockwise turn that keeps the picture upright: 0, 90 or 270.
        #[qproperty(i32, angle)]
        /// 90 or 270: width and height swap.
        #[qproperty(bool, sideways)]
        type Orientation = super::OrientationRust;
    }

    impl cxx_qt::Threading for Orientation {}
    impl cxx_qt::Initialize for Orientation {}

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        /// A player is there (playing or paused).
        #[qproperty(bool, available)]
        #[qproperty(bool, playing)]
        #[qproperty(QString, title)]
        #[qproperty(QString, artist)]
        #[qproperty(QString, art)]
        type Media = super::MediaRust;

        #[qinvokable]
        fn play_pause(self: &Media);
        #[qinvokable]
        fn next(self: &Media);
        #[qinvokable]
        fn previous(self: &Media);
    }

    impl cxx_qt::Threading for Media {}
    impl cxx_qt::Initialize for Media {}

    unsafe extern "RustQt" {
        /// Modo de condução: whether the chosen car (`device`, a BlueZ
        /// object path) is connected, and the automatic replies.
        #[qobject]
        #[qml_element]
        #[qproperty(QString, device)]
        #[qproperty(bool, car_connected)]
        type Driving = super::DrivingRust;

        /// Should `number` get the automatic reply now (once every 20 min)?
        #[qinvokable]
        fn take_reply(self: &Driving, number: &QString) -> bool;
        #[qinvokable]
        fn send_reply(self: &Driving, number: &QString, text: &QString);
        /// A drive ended: answer everyone again next time.
        #[qinvokable]
        fn clear_replies(self: &Driving);
        /// Does the driving_reply choice cover a "text" or a "call"?
        #[qinvokable]
        fn wants_reply(self: &Driving, choice: &QString, kind: &QString) -> bool;
        /// "Mensagem de Ana. Chego às 8"
        #[qinvokable]
        fn spoken_text(self: &Driving, sender: &QString, text: &QString) -> QString;
    }

    impl cxx_qt::Threading for Driving {}
    impl cxx_qt::Initialize for Driving {}
}

use core::pin::Pin;
use std::path::PathBuf;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::calls::{self, CallEvent};
use crate::driving;
use crate::media::{self, NowPlaying};
use crate::orientation;
use crate::schedule::{self, Alarm, Minute, Reminder};

pub struct ScheduleRust {
    snooze_minutes: i32,
    /// The minute alarms were last looked at, so a minute rings once.
    last_minute: Option<(i32, i32, i32)>,
    /// Reminders up to this time were already shown.
    last_unix: i64,
}

impl Default for ScheduleRust {
    fn default() -> Self {
        Self { snooze_minutes: 10, last_minute: None, last_unix: 0 }
    }
}

#[derive(serde::Serialize)]
struct Due {
    alarms: Vec<Alarm>,
    reminders: Vec<Reminder>,
}

impl qobject::Schedule {
    fn check(mut self: Pin<&mut Self>, weekday: i32, hour: i32, minute: i32, unix: i64) -> QString {
        let alarms = self.as_mut().take_due_alarms((weekday, hour, minute));
        let reminders = self.as_mut().take_due_reminders(unix);
        let due = Due { alarms, reminders };
        QString::from(&serde_json::to_string(&due).unwrap_or_else(|_| "{}".into()))
    }

    fn take_due_alarms(mut self: Pin<&mut Self>, now: (i32, i32, i32)) -> Vec<Alarm> {
        if self.last_minute == Some(now) {
            return Vec::new();
        }
        self.as_mut().rust_mut().last_minute = Some(now);
        let path = alarms_path();
        let Some(file) = std::fs::read_to_string(&path).ok().and_then(|t| schedule::parse_alarms(&t)) else {
            return Vec::new();
        };
        let snooze = file.snooze_minutes as i32;
        if snooze != self.snooze_minutes {
            self.as_mut().set_snooze_minutes(snooze);
        }
        let minute = Minute { weekday: now.0 as u32, hour: now.1 as u32, minute: now.2 as u32 };
        let due = schedule::find_due_alarms(&file, minute);
        save_alarms_after(&path, &file, &due);
        due
    }

    fn take_due_reminders(mut self: Pin<&mut Self>, unix: i64) -> Vec<Reminder> {
        // First check after start: only what falls from now on (no replay of the past).
        let since = if self.last_unix == 0 { unix - 1 } else { self.last_unix };
        self.as_mut().rust_mut().last_unix = unix;
        let Some(file) = std::fs::read_to_string(reminders_path()).ok().and_then(|t| schedule::parse_reminders(&t))
        else {
            return Vec::new();
        };
        schedule::find_due_reminders(&file, since, unix)
    }
}

/// One-time alarms that rang are switched off in the file (as the phone does).
fn save_alarms_after(path: &PathBuf, file: &schedule::AlarmFile, rung: &[Alarm]) {
    let after = schedule::apply_rung(file, rung);
    if after == *file {
        return;
    }
    let Ok(body) = serde_json::to_string_pretty(&after) else { return };
    let tmp = path.with_extension("json.tmp");
    if std::fs::write(&tmp, body).is_err() || std::fs::rename(&tmp, path).is_err() {
        eprintln!("mosaic-shell: could not update {}", path.display());
    }
}

fn home() -> PathBuf {
    PathBuf::from(std::env::var("HOME").unwrap_or_default())
}

fn alarms_path() -> PathBuf {
    let config = std::env::var("XDG_CONFIG_HOME").map(PathBuf::from).unwrap_or_else(|_| home().join(".config"));
    config.join("mosaic/alarms.json")
}

fn reminders_path() -> PathBuf {
    let data = std::env::var("XDG_DATA_HOME").map(PathBuf::from).unwrap_or_else(|_| home().join(".local/share"));
    data.join("mosaic/reminders.json")
}

#[derive(Default)]
pub struct TelephonyRust;

impl cxx_qt::Initialize for qobject::Telephony {
    fn initialize(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        calls::watch(Box::new(move |event: CallEvent| {
            let _ = qt.queue(move |o| emit(o, event));
        }));
    }
}

fn emit(o: Pin<&mut qobject::Telephony>, event: CallEvent) {
    match event {
        CallEvent::Ringing(number) => o.ringing(&QString::from(&number)),
        CallEvent::Silent => o.silent(),
    }
}

#[derive(Default)]
pub struct OrientationRust {
    angle: i32,
    sideways: bool,
}

impl cxx_qt::Initialize for qobject::Orientation {
    fn initialize(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        orientation::watch(Box::new(move |angle| {
            let _ = qt.queue(move |mut o| {
                o.as_mut().set_angle(angle);
                o.as_mut().set_sideways(orientation::is_sideways(angle));
            });
        }));
    }
}

#[derive(Default)]
pub struct MediaRust {
    available: bool,
    playing: bool,
    title: QString,
    artist: QString,
    art: QString,
    player: String,
}

impl cxx_qt::Initialize for qobject::Media {
    fn initialize(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        media::watch(Box::new(move |now: NowPlaying| {
            let _ = qt.queue(move |o| show_now_playing(o, now));
        }));
    }
}

fn show_now_playing(mut o: Pin<&mut qobject::Media>, now: NowPlaying) {
    o.as_mut().set_available(!now.player.is_empty());
    o.as_mut().set_playing(now.playing);
    o.as_mut().set_title(QString::from(&now.title));
    o.as_mut().set_artist(QString::from(&now.artist));
    o.as_mut().set_art(QString::from(&now.art));
    o.as_mut().rust_mut().player = now.player;
}

impl qobject::Media {
    fn play_pause(&self) {
        self.press("PlayPause");
    }

    fn next(&self) {
        self.press("Next");
    }

    fn previous(&self) {
        self.press("Previous");
    }

    fn press(&self, method: &'static str) {
        let player = self.player.clone();
        if player.is_empty() {
            return;
        }
        std::thread::spawn(move || {
            let Ok(conn) = zbus::block_on(zbus::Connection::session()) else { return };
            zbus::block_on(media::send(&conn, &player, method));
        });
    }
}

#[derive(Default)]
pub struct DrivingRust {
    device: QString,
    car_connected: bool,
    watched: std::sync::Arc<std::sync::Mutex<String>>,
    replies: std::sync::Mutex<driving::Replies>,
}

impl cxx_qt::Initialize for qobject::Driving {
    fn initialize(mut self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        driving::watch(
            self.watched.clone(),
            Box::new(move |connected| {
                let _ = qt.queue(move |o| o.set_car_connected(connected));
            }),
        );
        // The watcher thread follows the device chosen in Configurações.
        self.as_mut()
            .on_device_changed(|o| {
                if let Ok(mut watched) = o.watched.lock() {
                    *watched = o.device.to_string();
                }
            })
            .release();
    }
}

impl qobject::Driving {

    fn take_reply(&self, number: &QString) -> bool {
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        self.replies.lock().map(|mut r| r.take(&number.to_string(), now)).unwrap_or(false)
    }

    fn send_reply(&self, number: &QString, text: &QString) {
        driving::send_sms(number.to_string(), text.to_string());
    }

    fn wants_reply(&self, choice: &QString, kind: &QString) -> bool {
        driving::wants_reply(&choice.to_string(), &kind.to_string())
    }

    fn clear_replies(&self) {
        if let Ok(mut r) = self.replies.lock() {
            r.clear();
        }
    }

    fn spoken_text(&self, sender: &QString, text: &QString) -> QString {
        QString::from(&driving::spoken_text(&sender.to_string(), &text.to_string()))
    }
}
