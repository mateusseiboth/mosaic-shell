//! Polkit authentication agent: when an app asks for admin rights, polkitd
//! calls BeginAuthentication here; the shell shows a password dialog and
//! polkit's own setuid helper checks the password and answers polkitd.

use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::process::{Command, Stdio};
use std::sync::{Arc, Mutex};

use futures_channel::oneshot;
use zbus::{OwnedVariant, Variant};

pub const PATH: &str = "/org/mosaic/PolicyKit1/AuthenticationAgent";
const HELPER: &str = "/usr/lib/polkit-1/polkit-agent-helper-1";

/// What the agent tells the UI.
pub enum Event {
    /// Show the dialog: cookie, message, user name.
    Ask { cookie: String, message: String, user: String },
    /// polkitd cancelled it.
    Cancelled(String),
}

type Pending = Arc<Mutex<HashMap<String, (String, oneshot::Sender<bool>)>>>;

pub struct Agent {
    pending: Pending,
    sink: Box<dyn Fn(Event) + Send + Sync>,
}

fn user_name(uid: u32) -> String {
    std::fs::read_to_string("/etc/passwd")
        .ok()
        .and_then(|t| {
            t.lines().map(|l| l.split(':').collect::<Vec<_>>()).find(|f| f.len() > 2 && f[2] == uid.to_string()).map(|f| f[0].to_string())
        })
        .unwrap_or_default()
}

#[zbus::interface(name = "org.freedesktop.PolicyKit1.AuthenticationAgent")]
impl Agent {
    async fn begin_authentication(
        &self,
        _action_id: String,
        message: String,
        _icon_name: String,
        _details: HashMap<String, String>,
        cookie: String,
        identities: Vec<(String, HashMap<String, OwnedVariant>)>,
    ) -> zbus::fdo::Result<()> {
        // Prefer our own user among the identities polkit accepts.
        let me = std::env::var("USER").unwrap_or_default();
        let users: Vec<String> = identities
            .iter()
            .filter(|(kind, _)| kind == "unix-user")
            .filter_map(|(_, d)| d.get("uid").and_then(|v| u32::try_from(v.clone()).ok()))
            .map(user_name)
            .filter(|u| !u.is_empty())
            .collect();
        let user = users.iter().find(|u| **u == me).or(users.first()).cloned().unwrap_or(me);

        let (tx, rx) = oneshot::channel();
        self.pending.lock().unwrap().insert(cookie.clone(), (user.clone(), tx));
        (self.sink)(Event::Ask { cookie: cookie.clone(), message, user });
        match rx.await {
            Ok(true) => Ok(()),
            _ => Err(zbus::fdo::Error::Failed("cancelada".into())),
        }
    }

    async fn cancel_authentication(&self, cookie: String) {
        if let Some((_, tx)) = self.pending.lock().unwrap().remove(&cookie) {
            let _ = tx.send(false);
        }
        (self.sink)(Event::Cancelled(cookie));
    }
}

/// The UI side: answer or cancel a request.
#[derive(Clone)]
pub struct Handle {
    pending: Pending,
}

impl Handle {
    /// Check `password` with polkit's helper. Ok(true) = authenticated (the
    /// request is finished), Ok(false) = wrong password (ask again).
    pub fn answer(&self, cookie: &str, password: &str) -> bool {
        let Some(user) = self.pending.lock().unwrap().get(cookie).map(|(u, _)| u.clone()) else { return false };
        let ok = run_helper(&user, cookie, password);
        if ok && let Some((_, tx)) = self.pending.lock().unwrap().remove(cookie) {
            let _ = tx.send(true);
        }
        ok
    }

    pub fn cancel(&self, cookie: &str) {
        if let Some((_, tx)) = self.pending.lock().unwrap().remove(cookie) {
            let _ = tx.send(false);
        }
    }
}

/// The PAM conversation with the helper: answer password prompts, then
/// SUCCESS or FAILURE. The helper reports to polkitd by itself.
fn converse(input: impl std::io::BufRead, mut output: impl Write, password: &str) -> bool {
    for line in input.lines().map_while(Result::ok) {
        if line.starts_with("PAM_PROMPT_ECHO_OFF") || line.starts_with("PAM_PROMPT_ECHO_ON") {
            let _ = writeln!(output, "{password}");
        } else if line.starts_with("SUCCESS") {
            return true;
        } else if line.starts_with("FAILURE") {
            return false;
        }
    }
    false
}

/// polkit ≥ 125 runs the helper from a systemd socket (no setuid binary):
/// connect, send the user name and the cookie, then converse as usual.
const HELPER_SOCKET: &str = "/run/polkit/agent-helper.socket";

fn run_helper(user: &str, cookie: &str, password: &str) -> bool {
    if std::path::Path::new(HELPER_SOCKET).exists() {
        match std::os::unix::net::UnixStream::connect(HELPER_SOCKET) {
            Ok(stream) => {
                let Ok(mut out) = stream.try_clone() else { return false };
                let _ = writeln!(out, "{user}");
                let _ = writeln!(out, "{cookie}");
                return converse(BufReader::new(stream), out, password);
            }
            Err(e) => eprintln!("mosaic-shell: {HELPER_SOCKET}: {e}; trying the setuid helper"),
        }
    }
    run_setuid_helper(user, cookie, password)
}

/// Older polkit: polkit-agent-helper-1 USER (setuid); cookie on stdin.
fn run_setuid_helper(user: &str, cookie: &str, password: &str) -> bool {
    let Ok(mut child) = Command::new(HELPER).arg(user).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn()
    else {
        eprintln!("mosaic-shell: can't run {HELPER}");
        return false;
    };
    let (Some(mut stdin), Some(stdout)) = (child.stdin.take(), child.stdout.take()) else { return false };
    let _ = writeln!(stdin, "{cookie}");
    let ok = converse(BufReader::new(stdout), &mut stdin, password);
    drop(stdin);
    let _ = child.wait();
    ok
}

/// Serve the agent on the system bus and register it for our session.
pub fn start(sink: Box<dyn Fn(Event) + Send + Sync>) -> zbus::Result<Handle> {
    let pending: Pending = Arc::new(Mutex::new(HashMap::new()));
    let handle = Handle { pending: pending.clone() };
    let session = std::env::var("XDG_SESSION_ID").map_err(|_| zbus::Error::Failure("no XDG_SESSION_ID".into()))?;
    let conn = zbus::block_on(zbus::connection::Builder::system().serve_at(PATH, Agent { pending, sink }).build())?;
    let mut subject_details: HashMap<&str, Variant> = HashMap::new();
    subject_details.insert("session-id", Variant::from(session.as_str()));
    let locale = std::env::var("LANG").unwrap_or_else(|_| "pt_BR.UTF-8".into());
    zbus::block_on(conn.call_method(
        Some("org.freedesktop.PolicyKit1"),
        "/org/freedesktop/PolicyKit1/Authority",
        Some("org.freedesktop.PolicyKit1.Authority"),
        "RegisterAuthenticationAgent",
        &(("unix-session", subject_details), locale.as_str(), PATH),
    ))?;
    // Keep the connection alive for the life of the shell.
    std::mem::forget(conn);
    Ok(handle)
}
