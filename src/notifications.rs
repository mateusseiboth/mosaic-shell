//! `org.freedesktop.Notifications` server: apps send notifications here,
//! the shell shows them as toasts and in the Action Center.

use std::collections::HashMap;
use std::sync::mpsc::Receiver;

use serde::Serialize;
use zbus::object_server::SignalEmitter;
use zbus::{Connection, OwnedVariant};

pub const PATH: &str = "/org/freedesktop/Notifications";
pub const IFACE: &str = "org.freedesktop.Notifications";

#[derive(Debug, Clone, Serialize)]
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
        let desktop_entry = hints
            .get("desktop-entry")
            .and_then(|v| String::try_from(v.clone()).ok())
            .unwrap_or_default();
        let icon_name = if !app_icon.is_empty() { app_icon } else { desktop_entry.clone() };
        let icon = if icon_name.is_empty() { String::new() } else { crate::apps::icon_url(&icon_name) };
        let time = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);

        if replaces_id != 0 {
            (self.sink)(Event::Removed(id));
        }
        (self.sink)(Event::Added(Notification {
            id,
            app: app_name,
            icon,
            summary,
            body: strip_markup(&body),
            desktop_entry,
            time,
            has_default_action: actions.chunks(2).any(|a| a[0] == "default"),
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
        }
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

    #[test]
    fn strip_markup_keeps_the_text_only() {
        assert_eq!(strip_markup("<b>Ana</b> &amp; Rui"), "Ana & Rui");
    }
}
