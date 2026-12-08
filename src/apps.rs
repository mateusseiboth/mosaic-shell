//! Installed applications (`.desktop` files), icon lookup and launching.

use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

#[derive(Debug, Clone)]
pub struct App {
    pub id: String,
    pub name: String,
    pub exec: String,
    /// `file://` URL, or empty when no icon was found.
    pub icon: String,
    /// Monochrome `-symbolic` icon (tinted white on tiles), or empty.
    pub glyph: String,
    /// When the .desktop file was last changed (install time, roughly).
    pub installed: Option<std::time::SystemTime>,
}

fn data_dirs() -> Vec<PathBuf> {
    let mut v = Vec::new();
    let home = std::env::var("HOME").ok().map(PathBuf::from);
    match std::env::var("XDG_DATA_HOME") {
        Ok(d) => v.push(PathBuf::from(d)),
        Err(_) => v.extend(home.map(|h| h.join(".local/share"))),
    }
    let sys = std::env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
    v.extend(sys.split(':').filter(|s| !s.is_empty()).map(PathBuf::from));
    v
}

pub fn discover() -> Vec<App> {
    let lang = std::env::var("LANG").unwrap_or_default();
    let lang = lang.split('.').next().unwrap_or("").to_string(); // pt_BR
    let short = lang.split('_').next().unwrap_or("").to_string(); // pt

    let dirs = data_dirs();
    let mut seen = HashSet::new();
    let mut apps = Vec::new();
    for dir in &dirs {
        let Ok(entries) = fs::read_dir(dir.join("applications")) else { continue };
        for path in entries.flatten().map(|e| e.path()) {
            if path.extension().is_none_or(|e| e != "desktop") {
                continue;
            }
            let id = path.file_stem().unwrap_or_default().to_string_lossy().into_owned();
            // The first directory wins (user overrides system).
            if !seen.insert(id.clone()) {
                continue;
            }
            if let Some(app) = parse(&path, id, &lang, &short, &dirs) {
                apps.push(app);
            }
        }
    }
    apps.sort_by_key(|a| a.name.to_lowercase());
    apps
}

fn parse(path: &Path, id: String, lang: &str, short: &str, dirs: &[PathBuf]) -> Option<App> {
    let text = fs::read_to_string(path).ok()?;
    let mut in_entry = false;
    let (mut name, mut name_lang, mut name_short) = (None, None, None);
    let (mut exec, mut icon) = (None, None);
    let mut is_app = false;

    for line in text.lines().map(str::trim) {
        if line.starts_with('[') {
            in_entry = line == "[Desktop Entry]";
            continue;
        }
        if !in_entry {
            continue;
        }
        let Some((k, v)) = line.split_once('=') else { continue };
        let (k, v) = (k.trim(), v.trim());
        match k {
            "Type" => is_app = v == "Application",
            "Name" => name = Some(v.to_string()),
            "Exec" => exec = Some(v.to_string()),
            "Icon" => icon = Some(v.to_string()),
            "NoDisplay" | "Hidden" | "Terminal" if v == "true" => return None,
            "OnlyShowIn" if !v.split(';').any(|d| d == "Mosaic") => return None,
            "NotShowIn" if v.split(';').any(|d| d == "Mosaic") => return None,
            _ if k == format!("Name[{lang}]") => name_lang = Some(v.to_string()),
            _ if k == format!("Name[{short}]") => name_short = Some(v.to_string()),
            _ => {}
        }
    }
    if !is_app {
        return None;
    }
    Some(App {
        id,
        name: name_lang.or(name_short).or(name)?,
        exec: strip_field_codes(&exec?),
        glyph: icon.as_deref().map(|i| find_glyph(i, dirs)).unwrap_or_default(),
        icon: icon.map(|i| find_icon(&i, dirs)).unwrap_or_default(),
        installed: fs::metadata(path).and_then(|m| m.modified()).ok(),
    })
}

fn strip_field_codes(exec: &str) -> String {
    exec.split_whitespace()
        .filter(|t| !(t.len() == 2 && t.starts_with('%')))
        .collect::<Vec<_>>()
        .join(" ")
}

impl App {
    /// Executable basename, e.g. "mosaic-settings" — Qt apps without a
    /// desktop file name use it as their Wayland app id.
    pub fn exec_name(&self) -> String {
        let first = self.exec.split_whitespace().find(|t| !t.contains('=') && *t != "env").unwrap_or("");
        first.rsplit('/').next().unwrap_or("").to_string()
    }
}

/// Ids of up to `max` apps installed within the last `days` days, newest first.
pub fn recent(list: &[App], max: usize, days: u64) -> Vec<String> {
    let cutoff = std::time::SystemTime::now() - std::time::Duration::from_secs(days * 86400);
    let mut v: Vec<&App> = list.iter().filter(|a| a.installed.is_some_and(|t| t >= cutoff)).collect();
    v.sort_by(|a, b| b.installed.cmp(&a.installed));
    v.into_iter().take(max).map(|a| a.id.clone()).collect()
}

/// Icon name or path → `file://` URL (empty if not found).
pub fn icon_url(name: &str) -> String {
    find_icon(name, &data_dirs())
}

/// Minimal icon lookup: hicolor and a couple of common themes, largest first.
fn find_icon(name: &str, dirs: &[PathBuf]) -> String {
    let url = |p: &Path| format!("file://{}", p.display());
    let p = Path::new(name);
    if p.is_absolute() {
        return if p.exists() { url(p) } else { String::new() };
    }
    const THEMES: &[&str] = &["hicolor", "Adwaita", "breeze"];
    const SIZES: &[&str] = &["scalable", "512x512", "256x256", "192x192", "128x128", "96x96", "64x64", "48x48"];
    for dir in dirs {
        for theme in THEMES {
            for size in SIZES {
                for ext in ["svg", "png"] {
                    let f = dir.join(format!("icons/{theme}/{size}/apps/{name}.{ext}"));
                    if f.exists() {
                        return url(&f);
                    }
                }
            }
        }
        for ext in ["svg", "png"] {
            let f = dir.join(format!("pixmaps/{name}.{ext}"));
            if f.exists() {
                return url(&f);
            }
        }
    }
    String::new()
}

/// `<name>-symbolic.svg`: single-colour line art, the closest thing to WP tile glyphs.
fn find_glyph(name: &str, dirs: &[PathBuf]) -> String {
    if Path::new(name).is_absolute() {
        return String::new();
    }
    let file = format!("{name}-symbolic.svg");
    for dir in dirs {
        for sub in ["hicolor/symbolic/apps", "hicolor/scalable/apps", "Adwaita/symbolic/apps", "Adwaita/scalable/apps"] {
            let f = dir.join("icons").join(sub).join(&file);
            if f.exists() {
                return white_copy(&f, name).unwrap_or_default();
            }
        }
    }
    String::new()
}

/// Symbolic icons are drawn in a dark grey; tiles need them white. Write a
/// recoloured copy to the cache (no shader needed, works on any renderer).
fn white_copy(src: &Path, name: &str) -> Option<String> {
    let cache = std::env::var("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .or_else(|_| std::env::var("HOME").map(|h| PathBuf::from(h).join(".cache")))
        .ok()?
        .join("mosaic-shell/glyphs");
    let dst = cache.join(format!("{name}.svg"));
    let fresh = |d: &Path| {
        let (Ok(a), Ok(b)) = (fs::metadata(src), fs::metadata(d)) else { return false };
        matches!((a.modified(), b.modified()), (Ok(x), Ok(y)) if y >= x)
    };
    if !fresh(&dst) {
        let svg = fs::read_to_string(src).ok()?;
        // Qt SVG ignores masks and filters: such icons would become solid squares.
        if svg.contains("<mask") || svg.contains("<filter") {
            return None;
        }
        let svg = recolor_white(&svg);
        fs::create_dir_all(&cache).ok()?;
        fs::write(&dst, svg).ok()?;
    }
    Some(format!("file://{}", dst.display()))
}

/// Every `#rgb`/`#rrggbb` colour becomes white, and the root gets a white
/// fill so paths without an explicit colour (default black) turn white too.
fn recolor_white(svg: &str) -> String {
    let b = svg.as_bytes();
    let mut out = String::with_capacity(svg.len() + 16);
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'#' && i > 0 && matches!(b[i - 1], b'"' | b'\'' | b':' | b' ') {
            let n = b[i + 1..].iter().take_while(|c| c.is_ascii_hexdigit()).count();
            if n == 3 || n == 6 {
                out.push_str("#ffffff");
                i += 1 + n;
                continue;
            }
        }
        let ch = svg[i..].chars().next().unwrap();
        out.push(ch);
        i += ch.len_utf8();
    }
    // Some icons (e.g. GNOME Calculator) use `rgb(…)` instead of hex.
    while let Some(start) = out.find("rgb(") {
        let Some(len) = out[start..].find(')') else { break };
        out.replace_range(start..start + len + 1, "#ffffff");
    }
    out.replacen("<svg", "<svg fill=\"#ffffff\"", 1)
}

/// Start `app` as a client of our compositor (`socket` = its WAYLAND_DISPLAY).
/// `on_early_exit` runs if it dies within a few seconds with an error (not
/// installed, crashed at start), so the shell can leave the splash.
/// The X11 display apps should see: xwayland-satellite's, started by
/// mosaic-session (MOSAIC_XWAYLAND_DISPLAY). Without it apps get none, which
/// also keeps them off the host's X server when the shell runs nested.
pub fn x11_display(mosaic_xwayland: Option<&str>) -> Option<String> {
    mosaic_xwayland.map(str::trim).filter(|d| d.starts_with(':')).map(String::from)
}

/// Variables of the shell's own environment that its apps must not see.
const CLIENT_ENV_REMOVED: [&str; 9] = [
    // The shell's own scaling and eglfs settings are not for its clients:
    // they scale by the output's scale factor instead.
    "QT_SCALE_FACTOR",
    "QT_QPA_EGLFS_INTEGRATION",
    "QT_QPA_EGLFS_ALWAYSSET_MODE",
    "QT_QPA_EGLFS_KMS_CONFIG",
    // Server-side setting (the same variable name exists on the client side,
    // where "linux-dmabuf-v1" is not a valid choice).
    "QT_WAYLAND_CLIENT_BUFFER_INTEGRATION",
    // Apps type with the shell's keyboard through text-input, not with an
    // input method of their own or the desktop session's (ibus).
    "QT_IM_MODULE",
    "QT_IM_MODULES",
    "GTK_IM_MODULE",
    "XMODIFIERS",
];

/// Runs a command with no window (the nightly backup, Orca) on a thread
/// that waits for it, so it never lingers as a zombie; the handle is that
/// thread.
pub fn run_in_background(command: &str) -> std::io::Result<std::thread::JoinHandle<()>> {
    let mut sh = Command::new("/bin/sh");
    for var in CLIENT_ENV_REMOVED {
        sh.env_remove(var);
    }
    let mut child = sh.arg("-c").arg(command).stdin(Stdio::null()).process_group(0).spawn()?;
    Ok(std::thread::spawn(move || {
        let _ = child.wait();
    }))
}

pub fn launch(app: &App, socket: &str, on_early_exit: Box<dyn FnOnce() + Send>) -> std::io::Result<()> {
    let mut command = Command::new("/bin/sh");
    match x11_display(std::env::var("MOSAIC_XWAYLAND_DISPLAY").ok().as_deref()) {
        Some(display) => command.env("DISPLAY", display),
        None => command.env_remove("DISPLAY"),
    };
    for var in CLIENT_ENV_REMOVED {
        command.env_remove(var);
    }
    let mut child = command
        .arg("-c")
        .arg(format!("exec {}", app.exec))
        .env("WAYLAND_DISPLAY", socket)
        .env("QT_QPA_PLATFORM", "wayland")
        .env("GDK_BACKEND", "wayland")
        .env("SDL_VIDEODRIVER", "wayland")
        .env("MOZ_ENABLE_WAYLAND", "1")
        .stdin(Stdio::null())
        .process_group(0)
        .spawn()?;
    // Reap it when it exits so it doesn't linger as a zombie.
    let started = std::time::Instant::now();
    std::thread::spawn(move || {
        let status = child.wait();
        let failed = status.map(|s| !s.success()).unwrap_or(true);
        if failed && started.elapsed() < std::time::Duration::from_secs(5) {
            on_early_exit();
        }
    });
    Ok(())
}

use std::os::unix::process::CommandExt;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn apps_get_the_satellite_display_when_there_is_one() {
        assert_eq!(x11_display(Some(":12")), Some(":12".into()));
        assert_eq!(x11_display(Some(" :12 ")), Some(":12".into()));
    }

    #[test]
    fn no_satellite_means_no_x11_display() {
        assert_eq!(x11_display(None), None);
        assert_eq!(x11_display(Some("")), None);
        assert_eq!(x11_display(Some("wayland-0")), None);
    }

    #[test]
    fn background_commands_run_and_are_reaped() {
        let dir = std::env::temp_dir().join(format!("mosaic-bg-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let mark = dir.join("ran");
        let child = run_in_background(&format!("echo ok > '{}'", mark.display())).unwrap();
        child.join().unwrap();
        assert_eq!(std::fs::read_to_string(&mark).unwrap().trim(), "ok");
    }

    #[test]
    fn apps_type_with_the_shell_keyboard_not_the_sessions_input_method() {
        for var in ["QT_IM_MODULE", "QT_IM_MODULES", "GTK_IM_MODULE", "XMODIFIERS"] {
            assert!(CLIENT_ENV_REMOVED.contains(&var), "{var}");
        }
    }

    #[test]
    fn apps_do_not_inherit_the_shells_own_qt_settings() {
        for var in ["QT_SCALE_FACTOR", "QT_WAYLAND_CLIENT_BUFFER_INTEGRATION", "QT_QPA_EGLFS_INTEGRATION"] {
            assert!(CLIENT_ENV_REMOVED.contains(&var), "{var}");
        }
    }
}
