//! Unlocking (PAM) and powering off (logind) for the lock screen and the
//! "slide down to power off" curtain.

use pam_client2::conv_mock::Conversation;
use pam_client2::{Context, Flag};

/// PAM service: $MOSAIC_PAM_SERVICE, our own /etc/pam.d/mosaic when it is
/// installed, else the system's "login" stack.
fn pam_service() -> String {
    if let Ok(s) = std::env::var("MOSAIC_PAM_SERVICE") {
        return s;
    }
    if std::path::Path::new("/etc/pam.d/mosaic").exists() {
        "mosaic".into()
    } else {
        "login".into()
    }
}

pub fn current_user() -> String {
    std::env::var("USER").unwrap_or_default()
}

/// The user's display name (GECOS), or the login name.
pub fn display_name() -> String {
    let user = current_user();
    std::fs::read_to_string("/etc/passwd")
        .ok()
        .and_then(|t| {
            t.lines()
                .map(|l| l.split(':').collect::<Vec<_>>())
                .find(|f| f.len() >= 5 && f[0] == user)
                .map(|f| f[4].split(',').next().unwrap_or("").trim().to_string())
        })
        .filter(|s| !s.is_empty())
        .unwrap_or(user)
}

/// Check the current user's password (the PIN) with PAM. Blocking: call
/// it from a worker thread.
pub fn check(secret: &str) -> bool {
    let user = current_user();
    let conv = Conversation::with_credentials(user.as_str(), secret);
    let Ok(mut ctx) = Context::new(&pam_service(), Some(&user), conv) else {
        eprintln!("mosaic-shell: PAM service '{}' unavailable", pam_service());
        return false;
    };
    // Only the password: the account stack (pam_unix account) can't run from
    // an unprivileged process, and the session is already logged in.
    ctx.authenticate(Flag::NONE).is_ok()
}

/// Real power actions only on the device (eglfs) or when explicitly
/// allowed, so a nested test run never turns the desktop off.
pub fn power_allowed() -> bool {
    std::env::var("MOSAIC_ALLOW_POWER").as_deref() == Ok("1")
        || std::env::var("QT_QPA_PLATFORM").as_deref() == Ok("eglfs")
}

pub fn power_off() {
    logind("PowerOff");
}

pub fn reboot() {
    logind("Reboot");
}

/// ~/Pictures/Screenshots/Captura de tela_<date>_<time>.png (XDG pictures dir when set).
pub fn screenshot_path() -> String {
    let home = std::env::var("HOME").unwrap_or_default();
    let pictures = std::fs::read_to_string(format!("{home}/.config/user-dirs.dirs"))
        .ok()
        .and_then(|t| {
            t.lines()
                .find_map(|l| l.strip_prefix("XDG_PICTURES_DIR="))
                .map(|v| v.trim_matches('"').replace("$HOME", &home))
        })
        .unwrap_or_else(|| format!("{home}/Pictures"));
    let dir = format!("{pictures}/Screenshots");
    let _ = std::fs::create_dir_all(&dir);
    let now = std::process::Command::new("date").arg("+%Y-%m-%d_%H-%M-%S").output()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string()).unwrap_or_default();
    format!("{dir}/Captura de tela_{now}.png")
}

fn logind(method: &str) {
    if !power_allowed() {
        eprintln!("mosaic-shell: {method} requested (not allowed here; set MOSAIC_ALLOW_POWER=1)");
        return;
    }
    let result: zbus::Result<()> = zbus::block_on(async {
        let conn = zbus::Connection::system().await?;
        conn.call_method(
            Some("org.freedesktop.login1"),
            "/org/freedesktop/login1",
            Some("org.freedesktop.login1.Manager"),
            method,
            &(true,),
        )
        .await?;
        Ok(())
    });
    if let Err(e) = result {
        eprintln!("mosaic-shell: {method} failed: {e}");
    }
}
