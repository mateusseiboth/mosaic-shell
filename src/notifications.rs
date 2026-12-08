//! `org.freedesktop.Notifications` server: apps send notifications here,
//! the shell shows them as toasts and in the Action Center.

use std::collections::HashMap;
use std::sync::mpsc::Receiver;

use serde::{Deserialize, Serialize};
use zbus::object_server::SignalEmitter;
use zbus::{Connection, OwnedVariant};

pub const PATH: &str = "/org/freedesktop/Notifications";
pub const IFACE: &str = "org.freedesktop.Notifications";

/// A button on a notification (any action but "default", which is the tap).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Action {
    pub key: String,
    pub label: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Notification {
    pub id: u32,
    pub app: String,
    /// Icon URL for QML (`file://…`), may be empty.
    pub icon: String,
    pub summary: String,
    pub body: String,
    /// Desktop file id from the `desktop-entry` hint, used to group and to open the app.
    pub desktop_entry: String,
    /// Unix seconds.
    pub time: i64,
    pub has_default_action: bool,
    /// Buttons under the text, in the app's order.
    #[serde(default)]
    pub actions: Vec<Action>,
    /// A picture the app sent (`image-data`, e.g. the sender's photo), as a
    /// file URL; "" when none.
    #[serde(default)]
    pub image: String,
    /// `suppress-sound`: no sound for this one.
    #[serde(default)]
    pub silent: bool,
    /// `transient`: shown once, not kept in the Action Center.
    #[serde(default)]
    pub transient: bool,
    /// `urgency` 2 (critical): shows even when the phone is quiet.
    #[serde(default)]
    pub urgent: bool,
}

/// The hints of the notification spec that the shell uses.
#[derive(Debug, Default)]
pub struct Hints {
    pub desktop_entry: String,
    pub silent: bool,
    pub transient: bool,
    pub urgent: bool,
    /// `image-data` (or the older `image_data`/`icon_data`) as PNG bytes.
    pub image: Option<Vec<u8>>,
}

type ImageData = (i32, i32, i32, bool, i32, i32, Vec<u8>);

impl Hints {
    pub fn read(hints: &HashMap<String, OwnedVariant>) -> Self {
        let flag = |key: &str| hints.get(key).and_then(|v| bool::try_from(v.clone()).ok()).unwrap_or(false);
        let image = ["image-data", "image_data", "icon_data"]
            .iter()
            .find_map(|key| hints.get(*key).and_then(|v| ImageData::try_from(v.clone()).ok()))
            .and_then(|(width, height, rowstride, has_alpha, _bits, _channels, data)| {
                crate::png::encode(&crate::png::RawImage {
                    width: u32::try_from(width).ok()?,
                    height: u32::try_from(height).ok()?,
                    rowstride: usize::try_from(rowstride).ok()?,
                    has_alpha,
                    data: &data,
                })
            });
        Self {
            desktop_entry: hints
                .get("desktop-entry")
                .and_then(|v| String::try_from(v.clone()).ok())
                .unwrap_or_default(),
            silent: flag("suppress-sound"),
            transient: flag("transient"),
            urgent: hints.get("urgency").and_then(|v| u8::try_from(v.clone()).ok()) == Some(2),
            image,
        }
    }
}

/// Where a notification's picture is written: ~/.cache/mosaic/notifications/<id>.png.
fn image_path(id: u32) -> std::path::PathBuf {
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| std::path::PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".cache"));
    cache.join("mosaic/notifications").join(format!("{id}.png"))
}

/// Writes the picture and returns its file URL ("" if it could not be written).
fn save_image(id: u32, png: &[u8]) -> String {
    let path = image_path(id);
    let written = path.parent().map(std::fs::create_dir_all).transpose().and_then(|_| std::fs::write(&path, png));
    written.map(|_| format!("file://{}", path.display())).unwrap_or_default()
}

/// What the server tells the UI.
pub enum Event {
    Added(Notification),
    Removed(u32),
}

/// What the UI tells the server (to signal back to the app).
pub enum Reply {
    Closed { id: u32, reason: u32 },
    Activated(u32),
    /// A button other than the default one.
    Action { id: u32, key: String },
}

pub struct Server {
    next_id: u32,
    sink: Box<dyn Fn(Event) + Send + Sync>,
}

#[zbus::interface(name = "org.freedesktop.Notifications")]
impl Server {
    fn get_capabilities(&self) -> Vec<String> {
        ["body", "actions", "persistence", "icon-static"].map(String::from).to_vec()
    }

    #[allow(clippy::too_many_arguments)]
    fn notify(
        &mut self,
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        hints: HashMap<String, OwnedVariant>,
        _expire_timeout: i32,
    ) -> u32 {
        let id = if replaces_id != 0 {
            replaces_id
        } else {
            self.next_id += 1;
            self.next_id
        };
        let hints = Hints::read(&hints);
        let desktop_entry = hints.desktop_entry.clone();
        let icon_name = if !app_icon.is_empty() { app_icon } else { desktop_entry.clone() };
        let icon = if icon_name.is_empty() { String::new() } else { crate::apps::icon_url(&icon_name) };
        let time = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);

        if replaces_id != 0 {
            (self.sink)(Event::Removed(id));
        }
        // Turned off in Configurações: accepted (the app gets its id) but not shown.
        if is_blocked(&read_settings(), &desktop_entry) {
            return id;
        }
        (self.sink)(Event::Added(Notification {
            id,
            app: app_name,
            icon,
            summary,
            body: strip_markup(&body),
            desktop_entry,
            time,
            has_default_action: has_default_action(&actions),
            actions: parse_actions(&actions),
            image: hints.image.as_deref().map(|png| save_image(id, png)).unwrap_or_default(),
            silent: hints.silent,
            transient: hints.transient,
            urgent: hints.urgent,
        }));
        id
    }

    fn close_notification(&self, id: u32) {
        (self.sink)(Event::Removed(id));
    }

    fn get_server_information(&self) -> (String, String, String, String) {
        ("Mosaic".into(), "Mosaic".into(), env!("CARGO_PKG_VERSION").into(), "1.2".into())
    }

    #[zbus(signal)]
    async fn notification_closed(emitter: &SignalEmitter<'_>, id: u32, reason: u32) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn action_invoked(emitter: &SignalEmitter<'_>, id: u32, action_key: &str) -> zbus::Result<()>;
}

/// `actions` as sent over D-Bus: key, label, key, label… "default" is the
/// tap on the notification itself, not a button.
pub fn parse_actions(actions: &[String]) -> Vec<Action> {
    actions
        .chunks_exact(2)
        .filter(|pair| pair[0] != "default")
        .map(|pair| Action { key: pair[0].clone(), label: pair[1].clone() })
        .collect()
}

pub fn has_default_action(actions: &[String]) -> bool {
    actions.chunks_exact(2).any(|pair| pair[0] == "default")
}

/// Configurações > Notificações: notifications.ini, section [apps],
/// `<desktop id>=false` turns an app's notifications off (no key = on).
pub fn is_blocked(ini: &str, desktop_entry: &str) -> bool {
    if desktop_entry.is_empty() {
        return false;
    }
    let mut in_apps = false;
    for line in ini.lines().map(str::trim) {
        if line.starts_with('[') {
            in_apps = line == "[apps]";
            continue;
        }
        let Some((key, value)) = line.split_once('=') else { continue };
        if in_apps && key.trim() == desktop_entry {
            return value.trim() == "false";
        }
    }
    false
}

fn config_dir() -> std::path::PathBuf {
    std::env::var("XDG_CONFIG_HOME").map(std::path::PathBuf::from).unwrap_or_else(|_| {
        std::path::PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".config")
    })
}

fn read_settings() -> String {
    std::fs::read_to_string(config_dir().join("mosaic/notifications.ini")).unwrap_or_default()
}

/// Where the Action Center's list is kept across restarts.
pub fn saved_path() -> std::path::PathBuf {
    let data = std::env::var("XDG_DATA_HOME").map(std::path::PathBuf::from).unwrap_or_else(|_| {
        std::path::PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".local/share")
    });
    data.join("mosaic/notifications.json")
}

/// Notifications saved before the shell restarted. Their apps no longer
/// listen for our replies, so they come back without buttons or tap action.
pub fn restore(text: &str) -> Vec<Notification> {
    let list: Vec<Notification> = serde_json::from_str(text).unwrap_or_default();
    list.into_iter().map(|n| Notification { actions: Vec::new(), has_default_action: false, ..n }).collect()
}

/// The Action Center's order: notifications of one app together, the app
/// with the newest notification first, newest first inside each app.
/// `list` comes newest first.
pub fn group_by_app(list: &[Notification]) -> Vec<Notification> {
    let mut apps: Vec<&str> = Vec::new();
    for n in list {
        if !apps.contains(&n.app.as_str()) {
            apps.push(&n.app);
        }
    }
    apps.iter().flat_map(|app| list.iter().filter(move |n| n.app == *app).cloned()).collect()
}

/// Bodies may carry a little HTML (`<b>`, `<i>`, `<a>`): show plain text.
fn strip_markup(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut in_tag = false;
    for ch in s.chars() {
        match ch {
            '<' => in_tag = true,
            '>' => in_tag = false,
            _ if !in_tag => out.push(ch),
            _ => {}
        }
    }
    out.replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"")
}

/// Own the bus name and serve until the UI side goes away. Returns an
/// error when another notification server already owns the name (for
/// example when running nested inside a desktop session).
pub fn run(sink: Box<dyn Fn(Event) + Send + Sync>, replies: Receiver<Reply>) -> zbus::Result<()> {
    // Once block_on returns, zbus's helper thread keeps serving the connection,
    // so this thread is free to wait on the UI's replies.
    let conn = zbus::block_on(
        zbus::connection::Builder::session()
            .name("org.freedesktop.Notifications")
            .serve_at(PATH, Server { next_id: 0, sink })
            .build(),
    )?;
    while let Ok(r) = replies.recv() {
        zbus::block_on(emit(&conn, r));
    }
    Ok(())
}

async fn emit(conn: &Connection, r: Reply) {
    let result = match r {
        Reply::Closed { id, reason } => {
            conn.emit_signal(None::<&str>, PATH, IFACE, "NotificationClosed", &(id, reason)).await
        }
        Reply::Activated(id) => {
            conn.emit_signal(None::<&str>, PATH, IFACE, "ActionInvoked", &(id, "default")).await
        }
        Reply::Action { id, key } => {
            conn.emit_signal(None::<&str>, PATH, IFACE, "ActionInvoked", &(id, key.as_str())).await
        }
    };
    if let Err(e) = result {
        eprintln!("mosaic-shell: notification signal failed: {e}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn note(id: u32, app: &str) -> Notification {
        Notification {
            id,
            app: app.into(),
            icon: String::new(),
            summary: String::new(),
            body: String::new(),
            desktop_entry: String::new(),
            time: 0,
            has_default_action: false,
            actions: Vec::new(),
            image: String::new(),
            silent: false,
            transient: false,
            urgent: false,
        }
    }

    fn variant<T: Into<zbus::Variant<'static>>>(v: T) -> OwnedVariant {
        OwnedVariant::try_from(v.into()).unwrap()
    }

    #[test]
    fn hints_read_the_spec_keys() {
        let hints = HashMap::from([
            ("desktop-entry".to_string(), variant("waydroid.com.whatsapp")),
            ("suppress-sound".to_string(), variant(true)),
            ("transient".to_string(), variant(true)),
            ("urgency".to_string(), variant(2u8)),
        ]);
        let h = Hints::read(&hints);
        assert_eq!(h.desktop_entry, "waydroid.com.whatsapp");
        assert!(h.silent && h.transient && h.urgent);
        assert!(h.image.is_none());
    }

    #[test]
    fn hints_default_to_a_normal_notification() {
        let h = Hints::read(&HashMap::new());
        assert_eq!(h.desktop_entry, "");
        assert!(!h.silent && !h.transient && !h.urgent);
    }

    #[test]
    fn image_data_becomes_a_png() {
        let pixels: Vec<u8> = vec![10, 20, 30, 255, 40, 50, 60, 255];
        let hints = HashMap::from([("image-data".to_string(), variant((2i32, 1i32, 8i32, true, 8i32, 4i32, pixels)))]);
        let png = Hints::read(&hints).image.unwrap();
        assert_eq!(&png[1..4], b"PNG");
    }

    fn ids(list: &[Notification]) -> Vec<u32> {
        list.iter().map(|n| n.id).collect()
    }

    #[test]
    fn group_by_app_keeps_each_app_together() {
        // Newest first, two apps interleaved.
        let list = [note(4, "Mensagens"), note(3, "Telefone"), note(2, "Mensagens"), note(1, "Telefone")];
        assert_eq!(ids(&group_by_app(&list)), vec![4, 2, 3, 1]);
    }

    #[test]
    fn group_by_app_orders_groups_by_their_newest_notification() {
        let list = [note(5, "Email"), note(4, "Mensagens"), note(3, "Email"), note(2, "Telefone")];
        assert_eq!(ids(&group_by_app(&list)), vec![5, 3, 4, 2]);
    }

    #[test]
    fn group_by_app_leaves_an_empty_list_empty() {
        assert!(group_by_app(&[]).is_empty());
    }

    fn strings(list: &[&str]) -> Vec<String> {
        list.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn parse_actions_pairs_keys_with_labels_and_leaves_default_out() {
        let parsed = parse_actions(&strings(&["default", "Abrir", "reply", "Responder", "mark", "Marcar como lida"]));
        assert_eq!(
            parsed,
            vec![
                Action { key: "reply".into(), label: "Responder".into() },
                Action { key: "mark".into(), label: "Marcar como lida".into() },
            ]
        );
    }

    #[test]
    fn parse_actions_ignores_a_key_without_a_label() {
        assert_eq!(parse_actions(&strings(&["reply", "Responder", "dangling"])).len(), 1);
    }

    #[test]
    fn has_default_action_looks_at_keys_only() {
        assert!(has_default_action(&strings(&["default", "Abrir"])));
        assert!(!has_default_action(&strings(&["reply", "default"])));
    }

    #[test]
    fn apps_turned_off_in_settings_are_blocked() {
        let ini = "[apps]\norg.mosaic.Mail=false\nfirefox=true\n\n[other]\norg.mosaic.Phone=false\n";
        assert!(is_blocked(ini, "org.mosaic.Mail"));
        assert!(!is_blocked(ini, "firefox"));
        assert!(!is_blocked(ini, "org.mosaic.Phone")); // another section
        assert!(!is_blocked(ini, "org.gnome.Nautilus")); // no key = allowed
        assert!(!is_blocked(ini, "")); // no desktop entry
    }

    #[test]
    fn saved_notifications_come_back_without_their_buttons() {
        let mut n = note(7, "Email");
        n.actions = vec![Action { key: "reply".into(), label: "Responder".into() }];
        n.has_default_action = true;
        let text = serde_json::to_string(&vec![n]).unwrap();
        let back = restore(&text);
        assert_eq!(back.len(), 1);
        assert_eq!(back[0].id, 7);
        assert!(back[0].actions.is_empty());
        assert!(!back[0].has_default_action);
    }

    #[test]
    fn restore_of_garbage_is_empty() {
        assert!(restore("not json").is_empty());
    }

    #[test]
    fn strip_markup_keeps_the_text_only() {
        assert_eq!(strip_markup("<b>Ana</b> &amp; Rui"), "Ana & Rui");
    }
}
