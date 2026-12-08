//! Driving mode (Modo de condução): on while the phone is connected to the
//! car's Bluetooth device chosen in Configurações. The shell then keeps
//! quiet, and can answer texts and calls with an automatic SMS (once per
//! sender every so often, never to short codes) and read texts aloud.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use zbus::proxy::{Builder, CacheProperties};

use zbus::{Connection, OwnedObjectPath, OwnedVariant, Proxy, Variant};

/// The same sender gets the automatic reply again only after this long.
pub const REPLY_GAP_SECS: i64 = 20 * 60;

/// Does the `driving_reply` choice ("none", "texts", "calls", "both") cover
/// a message of this `kind` ("text" or "call")?
pub fn wants_reply(choice: &str, kind: &str) -> bool {
    matches!((choice, kind), ("both", _) | ("texts", "text") | ("calls", "call"))
}

/// A number worth answering: a real phone number, not a short code or a
/// hidden caller.
pub fn is_replyable(number: &str) -> bool {
    digits(number).len() >= 8
}

fn digits(number: &str) -> String {
    number.chars().filter(char::is_ascii_digit).collect()
}

/// The same person whatever the format ("+55 11 9…" and "119…"): the last
/// nine digits.
pub fn sender_key(number: &str) -> String {
    let d = digits(number);
    d[d.len().saturating_sub(9)..].to_string()
}

/// Who got an automatic reply, and when.
#[derive(Debug, Default)]
pub struct Replies {
    last: HashMap<String, i64>,
}

impl Replies {
    /// Should `number` get the reply now? Records it when it should.
    pub fn take(&mut self, number: &str, now: i64) -> bool {
        if !is_replyable(number) {
            return false;
        }
        let key = sender_key(number);
        let due = self.last.get(&key).is_none_or(|at| now - at >= REPLY_GAP_SECS);
        if due {
            self.last.insert(key, now);
        }
        due
    }

    /// A new drive starts with no one answered.
    pub fn clear(&mut self) {
        self.last.clear();
    }
}

/// What is read aloud for a text: who sent it, then the text.
pub fn spoken_text(sender: &str, text: &str) -> String {
    format!("Mensagem de {sender}. {text}")
}

// ---------------------------------------------------------------------------
// BlueZ and ModemManager

async fn proxy<'a>(c: &Connection, dest: &'a str, path: &'a str, iface: &'a str) -> zbus::Result<Proxy<'a>> {
    Builder::<Proxy>::new(c)
        .destination(dest)
        .path(path)
        .interface(iface)
        .cache_properties(CacheProperties::No)
        .build()
        .await
}

async fn is_connected(c: &Connection, device: &str) -> bool {
    let Ok(p) = proxy(c, "org.bluez", device, "org.bluez.Device1").await else { return false };
    p.get_property::<bool>("Connected").await.unwrap_or(false)
}

/// Watches whether the car (`device`, a BlueZ object path that may change)
/// is connected; `sink` hears every change.
pub fn watch(device: Arc<Mutex<String>>, sink: Box<dyn Fn(bool) + Send + Sync>) {
    std::thread::spawn(move || {
        let Ok(conn) = zbus::block_on(Connection::system()) else { return };
        let mut last = false;
        loop {
            let path = device.lock().map(|d| d.clone()).unwrap_or_default();
            let now = !path.is_empty() && zbus::block_on(is_connected(&conn, &path));
            if now != last {
                last = now;
                sink(now);
            }
            std::thread::sleep(Duration::from_secs(5));
        }
    });
}

async fn send_sms_async(number: &str, text: &str) -> zbus::Result<()> {
    let c = Connection::system().await?;
    let om = proxy(&c, "org.freedesktop.ModemManager1", "/org/freedesktop/ModemManager1", "org.freedesktop.DBus.ObjectManager").await?;
    let objs: HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedVariant>>> =
        om.call("GetManagedObjects", &()).await?;
    let modem = objs.into_keys().next().ok_or_else(|| zbus::Error::Failure("no modem".into()))?;
    let messaging = proxy(&c, "org.freedesktop.ModemManager1", modem.as_str(), "org.freedesktop.ModemManager1.Modem.Messaging").await?;
    let props: HashMap<&str, Variant> = HashMap::from([("number", Variant::from(number)), ("text", Variant::from(text))]);
    let sms: OwnedObjectPath = messaging.call("Create", &(props,)).await?;
    let sms = proxy(&c, "org.freedesktop.ModemManager1", sms.as_str(), "org.freedesktop.ModemManager1.Sms").await?;
    sms.call::<_, _, ()>("Send", &()).await
}

/// Sends an SMS on a thread of its own (nothing happens without a modem).
pub fn send_sms(number: String, text: String) {
    std::thread::spawn(move || {
        if let Err(e) = zbus::block_on(send_sms_async(&number, &text)) {
            eprintln!("mosaic-shell: automatic reply not sent: {e}");
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reply_choice_covers_texts_calls_or_both() {
        assert!(wants_reply("texts", "text"));
        assert!(!wants_reply("texts", "call"));
        assert!(wants_reply("calls", "call"));
        assert!(wants_reply("both", "text"));
        assert!(wants_reply("both", "call"));
        assert!(!wants_reply("none", "text"));
        assert!(!wants_reply("", "call"));
    }

    #[test]
    fn short_codes_and_hidden_numbers_get_no_reply() {
        assert!(is_replyable("+55 11 91234-5678"));
        assert!(!is_replyable("28282"));
        assert!(!is_replyable(""));
        assert!(!is_replyable("Operadora"));
    }

    #[test]
    fn the_same_person_in_any_format() {
        assert_eq!(sender_key("+55 11 91234-5678"), sender_key("(11) 91234-5678"));
        assert_eq!(sender_key("912345678"), "912345678");
    }

    #[test]
    fn one_reply_per_person_every_twenty_minutes() {
        let mut replies = Replies::default();
        assert!(replies.take("+55 11 91234-5678", 1000));
        assert!(!replies.take("11 91234-5678", 1000 + 60));
        assert!(replies.take("+55 21 98888-7777", 1000 + 60));
        assert!(replies.take("11912345678", 1000 + REPLY_GAP_SECS));
        assert!(!replies.take("28282", 5000));
    }

    #[test]
    fn a_new_drive_answers_again() {
        let mut replies = Replies::default();
        assert!(replies.take("11912345678", 10));
        replies.clear();
        assert!(replies.take("11912345678", 20));
    }

    #[test]
    fn texts_are_read_with_the_sender_first() {
        assert_eq!(spoken_text("Ana", "Chego às 8"), "Mensagem de Ana. Chego às 8");
    }
}
