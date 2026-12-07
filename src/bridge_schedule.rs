//! `Schedule` QML element: rings alarms and shows calendar reminders while
//! the apps that set them are closed. QML calls `check()` every few seconds
//! with the local time (see schedule.rs for the files and the rules).
//!
//! `Telephony` QML element: tells the shell when a call starts and stops
//! ringing (see calls.rs).
//!
//! `Orientation` QML element: which way the phone is held (see orientation.rs).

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
}

use core::pin::Pin;
use std::path::PathBuf;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

use crate::calls::{self, CallEvent};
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
