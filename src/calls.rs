//! Incoming calls while the Phone app is closed: the shell wakes the
//! screen, brings Telefone up over the lock screen and plays the ringtone
//! until the call stops ringing. Polls ModemManager's Voice interface; does
//! nothing without a modem.

use std::collections::{BTreeSet, HashMap};
use std::time::Duration;

use zbus::proxy::{Builder, CacheProperties};
use zbus::{Connection, OwnedObjectPath, OwnedVariant, Proxy};

const MM: &str = "org.freedesktop.ModemManager1";

/// MMCallState values that mean "this phone is ringing".
const STATE_RINGING_IN: u32 = 3;
const STATE_WAITING: u32 = 6;
/// MMCallDirection: incoming.
const DIRECTION_INCOMING: u32 = 1;

/// What the shell hears about.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CallEvent {
    /// A call started ringing (number, possibly empty for a private number).
    Ringing(String),
    /// Nothing rings any more (answered, rejected or missed).
    Silent,
}

/// Is a call in this state ringing on this phone?
pub fn is_ringing(state: u32, direction: u32) -> bool {
    direction == DIRECTION_INCOMING && (state == STATE_RINGING_IN || state == STATE_WAITING)
}

/// Events from one poll to the next: each newly ringing call once, then
/// `Silent` when the last ringing call stops.
pub fn diff_ringing(before: &BTreeSet<String>, now: &[(String, String)]) -> Vec<CallEvent> {
    let started = now.iter().filter(|(path, _)| !before.contains(path)).map(|(_, n)| CallEvent::Ringing(n.clone()));
    let mut events: Vec<CallEvent> = started.collect();
    if now.is_empty() && !before.is_empty() {
        events.push(CallEvent::Silent);
    }
    events
}

async fn proxy<'a>(c: &Connection, path: &'a str, iface: &'a str) -> zbus::Result<Proxy<'a>> {
    Builder::<Proxy>::new(c)
        .destination(MM)
        .path(path)
        .interface(iface)
        .cache_properties(CacheProperties::No)
        .build()
        .await
}

/// Ringing calls of the first modem as (path, number), or None without a modem.
async fn find_ringing(c: &Connection) -> Option<Vec<(String, String)>> {
    let om = proxy(c, "/org/freedesktop/ModemManager1", "org.freedesktop.DBus.ObjectManager").await.ok()?;
    let objs: HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedVariant>>> =
        om.call("GetManagedObjects", &()).await.ok()?;
    let modem = objs.into_keys().next()?;
    let voice = proxy(c, modem.as_str(), "org.freedesktop.ModemManager1.Modem.Voice").await.ok()?;
    let calls: Vec<OwnedObjectPath> = voice.call("ListCalls", &()).await.ok()?;
    let mut ringing = Vec::new();
    for path in calls {
        let Ok(call) = proxy(c, path.as_str(), "org.freedesktop.ModemManager1.Call").await else { continue };
        let state: i32 = call.get_property("State").await.unwrap_or(0);
        let direction: i32 = call.get_property("Direction").await.unwrap_or(0);
        if is_ringing(state as u32, direction as u32) {
            let number: String = call.get_property("Number").await.unwrap_or_default();
            ringing.push((path.to_string(), number));
        }
    }
    Some(ringing)
}

/// Start watching on a thread of its own.
pub fn watch(sink: Box<dyn Fn(CallEvent) + Send + Sync>) {
    std::thread::spawn(move || {
        let Ok(conn) = zbus::block_on(Connection::system()) else { return };
        let mut before: BTreeSet<String> = BTreeSet::new();
        loop {
            let Some(now) = zbus::block_on(find_ringing(&conn)) else {
                // No modem (a desktop, or not up yet).
                std::thread::sleep(Duration::from_secs(15));
                continue;
            };
            for event in diff_ringing(&before, &now) {
                sink(event);
            }
            before = now.into_iter().map(|(path, _)| path).collect();
            std::thread::sleep(Duration::from_millis(800));
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    fn set(paths: &[&str]) -> BTreeSet<String> {
        paths.iter().map(|p| p.to_string()).collect()
    }

    fn ringing(list: &[(&str, &str)]) -> Vec<(String, String)> {
        list.iter().map(|(p, n)| (p.to_string(), n.to_string())).collect()
    }

    #[test]
    fn only_incoming_ringing_or_waiting_calls_ring() {
        assert!(is_ringing(3, 1));
        assert!(is_ringing(6, 1));
        assert!(!is_ringing(4, 1)); // active
        assert!(!is_ringing(2, 2)); // ringing out, our own call
        assert!(!is_ringing(3, 2));
    }

    #[test]
    fn a_new_ringing_call_is_announced_once() {
        let first = diff_ringing(&set(&[]), &ringing(&[("/c/1", "+5567999")]));
        assert_eq!(first, vec![CallEvent::Ringing("+5567999".into())]);
        let again = diff_ringing(&set(&["/c/1"]), &ringing(&[("/c/1", "+5567999")]));
        assert!(again.is_empty());
    }

    #[test]
    fn silence_comes_when_the_last_call_stops_ringing() {
        assert_eq!(diff_ringing(&set(&["/c/1"]), &[]), vec![CallEvent::Silent]);
        assert!(diff_ringing(&set(&[]), &[]).is_empty());
    }

    #[test]
    fn a_waiting_call_during_another_is_announced() {
        let events = diff_ringing(&set(&["/c/1"]), &ringing(&[("/c/1", "a"), ("/c/2", "b")]));
        assert_eq!(events, vec![CallEvent::Ringing("b".into())]);
    }
}
