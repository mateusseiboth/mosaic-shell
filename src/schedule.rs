//! Alarms and calendar reminders the shell rings even when their apps are
//! closed. The apps write the files; the shell only reads them (and turns a
//! one-time alarm off once it has rung).
//!
//! ~/.config/mosaic/alarms.json (written by Alarmes):
//!   {"version":1,"snooze_minutes":10,"alarms":[{"id","hour","minute",
//!    "days":[0..6] (0 = Sunday; empty = once),"label","enabled","sound"}]}
//! ~/.local/share/mosaic/reminders.json (written by Calendário):
//!   {"version":1,"reminders":[{"id","title","when":unix,"body"}]}
//!
//! Local time comes from the caller (QML's Date), so this module needs no
//! time zone handling.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Alarm {
    pub id: String,
    pub hour: u32,
    pub minute: u32,
    #[serde(default)]
    pub days: Vec<u32>,
    #[serde(default)]
    pub label: String,
    #[serde(default = "enabled_by_default")]
    pub enabled: bool,
    #[serde(default)]
    pub sound: String,
    /// Keys this side doesn't know (the app's own): kept when the file is written back.
    #[serde(flatten)]
    pub extra: serde_json::Map<String, serde_json::Value>,
}

fn enabled_by_default() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AlarmFile {
    #[serde(default = "version_one")]
    pub version: u32,
    #[serde(default = "default_snooze")]
    pub snooze_minutes: u32,
    #[serde(default)]
    pub alarms: Vec<Alarm>,
    #[serde(flatten)]
    pub extra: serde_json::Map<String, serde_json::Value>,
}

fn version_one() -> u32 {
    1
}

fn default_snooze() -> u32 {
    10
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Reminder {
    pub id: String,
    pub title: String,
    /// Unix seconds.
    pub when: i64,
    #[serde(default)]
    pub body: String,
}

#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct ReminderFile {
    #[serde(default)]
    pub reminders: Vec<Reminder>,
}

/// A wall-clock minute: day of the week (0 = Sunday), hour and minute.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Minute {
    pub weekday: u32,
    pub hour: u32,
    pub minute: u32,
}

pub fn parse_alarms(text: &str) -> Option<AlarmFile> {
    serde_json::from_str(text).ok()
}

pub fn parse_reminders(text: &str) -> Option<ReminderFile> {
    serde_json::from_str(text).ok()
}

/// Is `alarm` set for this minute? A repeating alarm rings on its days, a
/// one-time alarm (no days) on any day.
pub fn is_alarm_due(alarm: &Alarm, now: Minute) -> bool {
    alarm.enabled
        && alarm.hour == now.hour
        && alarm.minute == now.minute
        && (alarm.days.is_empty() || alarm.days.contains(&now.weekday))
}

/// The alarms that ring at `now`.
pub fn find_due_alarms(file: &AlarmFile, now: Minute) -> Vec<Alarm> {
    file.alarms.iter().filter(|a| is_alarm_due(a, now)).cloned().collect()
}

/// The file after the alarms in `rung` went off: one-time alarms turn off,
/// repeating ones stay on.
pub fn apply_rung(file: &AlarmFile, rung: &[Alarm]) -> AlarmFile {
    let mut out = file.clone();
    for alarm in out.alarms.iter_mut() {
        let is_one_time_that_rang = alarm.days.is_empty() && rung.iter().any(|r| r.id == alarm.id);
        if is_one_time_that_rang {
            alarm.enabled = false;
        }
    }
    out
}

/// Reminders whose time fell in (since, now]: each shows once even when the
/// shell checks only every few seconds.
pub fn find_due_reminders(file: &ReminderFile, since: i64, now: i64) -> Vec<Reminder> {
    file.reminders.iter().filter(|r| r.when > since && r.when <= now).cloned().collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn alarm(id: &str, hour: u32, minute: u32, days: &[u32]) -> Alarm {
        Alarm {
            id: id.into(),
            hour,
            minute,
            days: days.to_vec(),
            label: String::new(),
            enabled: true,
            sound: String::new(),
            extra: Default::default(),
        }
    }

    fn file(alarms: Vec<Alarm>) -> AlarmFile {
        AlarmFile { version: 1, snooze_minutes: 10, alarms, extra: Default::default() }
    }

    fn at(weekday: u32, hour: u32, minute: u32) -> Minute {
        Minute { weekday, hour, minute }
    }

    #[test]
    fn parse_alarms_reads_the_contract_and_fills_defaults() {
        let file = parse_alarms(
            r#"{"version":1,"alarms":[{"id":"a","hour":6,"minute":30,"days":[1,2,3,4,5],"label":"trabalho"}]}"#,
        )
        .unwrap();
        assert_eq!(file.snooze_minutes, 10);
        assert_eq!(file.alarms.len(), 1);
        assert!(file.alarms[0].enabled);
        assert_eq!(file.alarms[0].days, vec![1, 2, 3, 4, 5]);
    }

    #[test]
    fn parse_alarms_rejects_garbage() {
        assert_eq!(parse_alarms("not json"), None);
    }

    #[test]
    fn repeating_alarm_rings_only_on_its_days() {
        let weekdays = alarm("a", 6, 30, &[1, 2, 3, 4, 5]);
        assert!(is_alarm_due(&weekdays, at(1, 6, 30)));
        assert!(!is_alarm_due(&weekdays, at(0, 6, 30)));
        assert!(!is_alarm_due(&weekdays, at(6, 6, 30)));
    }

    #[test]
    fn alarm_rings_only_on_its_minute() {
        let a = alarm("a", 6, 30, &[]);
        assert!(is_alarm_due(&a, at(3, 6, 30)));
        assert!(!is_alarm_due(&a, at(3, 6, 31)));
        assert!(!is_alarm_due(&a, at(3, 7, 30)));
    }

    #[test]
    fn disabled_alarm_never_rings() {
        let mut a = alarm("a", 6, 30, &[]);
        a.enabled = false;
        assert!(!is_alarm_due(&a, at(3, 6, 30)));
    }

    #[test]
    fn find_due_alarms_picks_the_ones_for_now() {
        let file = file(vec![alarm("a", 7, 0, &[]), alarm("b", 7, 0, &[2]), alarm("c", 8, 0, &[])]);
        let due: Vec<String> = find_due_alarms(&file, at(2, 7, 0)).into_iter().map(|a| a.id).collect();
        assert_eq!(due, vec!["a", "b"]);
    }

    #[test]
    fn apply_rung_turns_off_one_time_alarms_only() {
        let file = file(vec![alarm("once", 7, 0, &[]), alarm("daily", 7, 0, &[0, 1, 2, 3, 4, 5, 6])]);
        let rung = find_due_alarms(&file, at(2, 7, 0));
        let after = apply_rung(&file, &rung);
        assert!(!after.alarms[0].enabled);
        assert!(after.alarms[1].enabled);
    }

    #[test]
    fn writing_back_keeps_the_keys_the_app_added() {
        let text = r#"{"version":1,"snooze_minutes":5,"theme":"x","alarms":[
            {"id":"once","hour":7,"minute":0,"days":[],"label":"","enabled":true,"sound":"","volume":80}]}"#;
        let file = parse_alarms(text).unwrap();
        let after = apply_rung(&file, &find_due_alarms(&file, at(2, 7, 0)));
        let json: serde_json::Value = serde_json::to_value(&after).unwrap();
        assert_eq!(json["theme"], "x");
        assert_eq!(json["alarms"][0]["volume"], 80);
        assert_eq!(json["alarms"][0]["enabled"], false);
    }

    #[test]
    fn find_due_reminders_shows_each_once() {
        let file = parse_reminders(
            r#"{"version":1,"reminders":[
                {"id":"1","title":"dentista","when":1000},
                {"id":"2","title":"reunião","when":1010,"body":"sala 3"},
                {"id":"3","title":"aniversário","when":2000}]}"#,
        )
        .unwrap();
        let ids = |v: Vec<Reminder>| v.into_iter().map(|r| r.id).collect::<Vec<_>>();
        assert_eq!(ids(find_due_reminders(&file, 990, 1010)), vec!["1", "2"]);
        assert_eq!(ids(find_due_reminders(&file, 1010, 1500)), Vec::<String>::new());
        assert_eq!(ids(find_due_reminders(&file, 1500, 2000)), vec!["3"]);
    }
}
