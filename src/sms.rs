//! New SMS → notification, even when Messaging isn't running. Polls
//! ModemManager's Messaging interface; does nothing without a modem.

use std::collections::{HashMap, HashSet};
use std::time::Duration;

use zbus::proxy::{Builder, CacheProperties};
use zbus::{Connection, OwnedObjectPath, OwnedVariant, Proxy};

use crate::notifications::{Event, Notification};

const MM: &str = "org.freedesktop.ModemManager1";
/// Notification ids for SMS, well clear of the D-Bus server's own (from 1).
const FIRST_ID: u32 = 1_000_000;

async fn proxy<'a>(c: &Connection, path: &'a str, iface: &'a str) -> zbus::Result<Proxy<'a>> {
    Builder::<Proxy>::new(c)
        .destination(MM)
        .path(path)
        .interface(iface)
        .cache_properties(CacheProperties::No)
        .build()
        .await
}

/// SMS object paths of the first modem, or None when there is no modem.
async fn list(c: &Connection) -> Option<Vec<OwnedObjectPath>> {
    let om = proxy(c, "/org/freedesktop/ModemManager1", "org.freedesktop.DBus.ObjectManager").await.ok()?;
    let objs: HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedVariant>>> =
        om.call("GetManagedObjects", &()).await.ok()?;
    let modem = objs.into_keys().next()?;
    let msg = proxy(c, modem.as_str(), "org.freedesktop.ModemManager1.Modem.Messaging").await.ok()?;
    msg.call("List", &()).await.ok()
}

struct Sms {
    received: bool,
    complete: bool,
    number: String,
    text: String,
}

async fn read(c: &Connection, path: &str) -> Option<Sms> {
    let p = proxy(c, path, "org.freedesktop.ModemManager1.Sms").await.ok()?;
    // MMSmsPduType 1 = deliver (received); MMSmsState 3 = received (2 = still arriving).
    let pdu: u32 = p.get_property("PduType").await.unwrap_or(0);
    let state: u32 = p.get_property("State").await.unwrap_or(0);
    Some(Sms {
        received: pdu == 1,
        complete: pdu != 1 || state == 3,
        number: p.get_property("Number").await.unwrap_or_default(),
        text: p.get_property("Text").await.unwrap_or_default(),
    })
}

/// Start watching on a thread of its own; `sink` gets one Event::Added per new SMS.
pub fn watch(sink: Box<dyn Fn(Event) + Send + Sync>) {
    std::thread::spawn(move || {
        // After block_on returns, zbus's helper thread keeps the connection running.
        let Ok(conn) = zbus::block_on(Connection::system()) else { return };
        let mut seen: HashSet<String> = HashSet::new();
        let mut seeded = false;
        let mut next_id = FIRST_ID;
        loop {
            if let Some(paths) = zbus::block_on(list(&conn)) {
                for path in paths {
                    let key = path.to_string();
                    if seen.contains(&key) {
                        continue;
                    }
                    if !seeded {
                        // Messages already on the modem at startup: don't notify.
                        seen.insert(key);
                        continue;
                    }
                    let Some(sms) = zbus::block_on(read(&conn, &key)) else { continue };
                    if !sms.complete {
                        continue; // multipart still arriving: look again next round
                    }
                    seen.insert(key);
                    if !sms.received {
                        continue; // one we sent
                    }
                    next_id += 1;
                    sink(Event::Added(Notification {
                        id: next_id,
                        app: "Mensagens".into(),
                        icon: String::new(),
                        summary: sms.number,
                        body: sms.text,
                        desktop_entry: "org.mosaic.Messaging".into(),
                        time: std::time::SystemTime::now()
                            .duration_since(std::time::UNIX_EPOCH)
                            .map(|d| d.as_secs() as i64)
                            .unwrap_or(0),
                        has_default_action: false,
                        actions: Vec::new(),
                        image: String::new(),
                        silent: false,
                        transient: false,
                        urgent: false,
                    }));
                }
                seeded = true;
                std::thread::sleep(Duration::from_secs(4));
            } else {
                // No modem (a desktop, or not up yet): check now and then. The
                // first list that works seeds `seen`.
                std::thread::sleep(Duration::from_secs(15));
            }
        }
    });
}
