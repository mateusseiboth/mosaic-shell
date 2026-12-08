//! System state for the status bar and Action Center, read over D-Bus:
//! UPower (battery), NetworkManager (Wi-Fi), ModemManager (cellular),
//! BlueZ (Bluetooth) and the backlight (sysfs read, logind write).

use std::collections::HashMap;
use std::fs;

use zbus::proxy::{Builder, CacheProperties};
use zbus::{Connection, OwnedObjectPath, OwnedVariant, Proxy};

#[derive(Debug, Clone, PartialEq)]
pub struct Status {
    /// 0-100, -1 when there is no battery.
    pub battery: i32,
    pub charging: bool,
    pub wifi_enabled: bool,
    /// 0-100, -1 when not connected.
    pub wifi_strength: i32,
    pub wifi_ssid: String,
    pub wwan_enabled: bool,
    /// 0-100, -1 when there is no modem.
    pub cell_strength: i32,
    /// "4G", "5G", "H+", "3G", "E", "G" or empty.
    pub cell_tech: String,
    pub bt_available: bool,
    pub bt_enabled: bool,
    /// 0.0-1.0, -1 when there is no backlight.
    pub brightness: f64,
    /// Default PipeWire sink, 0-100; -1 when unknown.
    pub volume: i32,
    pub muted: bool,
    /// A modem is present but has no SIM card.
    pub no_sim: bool,
    /// Torch LED (/sys/class/leds/*torch*|*flash*) present / lit.
    pub torch_available: bool,
    pub torch_on: bool,
    /// power-profiles-daemon present / its power-saver profile on.
    pub saver_available: bool,
    pub battery_saver: bool,
}

impl Default for Status {
    fn default() -> Self {
        Self {
            battery: -1,
            charging: false,
            wifi_enabled: false,
            wifi_strength: -1,
            wifi_ssid: String::new(),
            wwan_enabled: false,
            cell_strength: -1,
            cell_tech: String::new(),
            bt_available: false,
            bt_enabled: false,
            brightness: -1.0,
            volume: -1,
            muted: false,
            no_sim: false,
            torch_available: false,
            torch_on: false,
            saver_available: false,
            battery_saver: false,
        }
    }
}

pub enum Command {
    Wifi(bool),
    Bluetooth(bool),
    Airplane(bool),
    Brightness(f64),
    /// Relative change in percent (e.g. +5, -5).
    VolumeStep(i32),
    /// Absolute 0.0-1.0.
    Volume(f64),
    Mute(bool),
    Torch(bool),
    /// Mobile data (NetworkManager's WWAN switch).
    MobileData(bool),
    /// Screen off (backlight 0, remembering the level) or back on.
    Screen(bool),
    /// power-profiles-daemon's power-saver profile on or off.
    BatterySaver(bool),
}

/// Backlight level before the screen went off.
static SAVED_BRIGHTNESS: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

async fn proxy<'a>(c: &Connection, dest: &'a str, path: &'a str, iface: &'a str) -> zbus::Result<Proxy<'a>> {
    Builder::<Proxy>::new(c)
        .destination(dest)
        .path(path)
        .interface(iface)
        .cache_properties(CacheProperties::No)
        .build()
        .await
}

type Managed = HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedVariant>>>;

async fn managed_objects(c: &Connection, dest: &str, path: &str) -> zbus::Result<Managed> {
    proxy(c, dest, path, "org.freedesktop.DBus.ObjectManager")
        .await?
        .call("GetManagedObjects", &())
        .await
}

pub async fn read(c: Option<&Connection>) -> Status {
    let mut s = Status {
        brightness: read_backlight().map(|(cur, max, _)| cur as f64 / max as f64).unwrap_or(-1.0),
        ..Status::default()
    };
    if let Some(t) = torch() {
        s.torch_available = true;
        s.torch_on = fs::read_to_string(t.join("brightness")).ok().and_then(|v| v.trim().parse::<u32>().ok()).unwrap_or(0) > 0;
    }
    if let Some((v, m)) = read_volume() {
        s.volume = v;
        s.muted = m;
    }
    let Some(c) = c else { return s };

    (s.saver_available, s.battery_saver) = crate::power_profile::read(c).await;

    // Battery
    if let Ok(p) = proxy(c, "org.freedesktop.UPower", "/org/freedesktop/UPower/devices/DisplayDevice",
                         "org.freedesktop.UPower.Device").await
        && p.get_property::<bool>("IsPresent").await.unwrap_or(false)
    {
        s.battery = p.get_property::<f64>("Percentage").await.map(|v| v.round() as i32).unwrap_or(-1);
        // 1 charging, 4 fully charged, 5 pending charge
        s.charging = matches!(p.get_property::<u32>("State").await, Ok(1 | 4 | 5));
    }

    // Wi-Fi
    if let Ok(nm) = proxy(c, "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
                          "org.freedesktop.NetworkManager").await
    {
        s.wifi_enabled = nm.get_property("WirelessEnabled").await.unwrap_or(false);
        s.wwan_enabled = nm.get_property("WwanEnabled").await.unwrap_or(false);
        let devices: Vec<OwnedObjectPath> = nm.get_property("Devices").await.unwrap_or_default();
        for dev in devices {
            let Ok(d) = proxy(c, "org.freedesktop.NetworkManager", dev.as_str(),
                              "org.freedesktop.NetworkManager.Device").await else { continue };
            // NM_DEVICE_TYPE_WIFI = 2
            if d.get_property::<u32>("DeviceType").await.unwrap_or(0) != 2 {
                continue;
            }
            let Ok(w) = proxy(c, "org.freedesktop.NetworkManager", dev.as_str(),
                              "org.freedesktop.NetworkManager.Device.Wireless").await else { continue };
            let Ok(ap) = w.get_property::<OwnedObjectPath>("ActiveAccessPoint").await else { continue };
            if ap.as_str() == "/" {
                continue;
            }
            if let Ok(a) = proxy(c, "org.freedesktop.NetworkManager", ap.as_str(),
                                 "org.freedesktop.NetworkManager.AccessPoint").await
            {
                s.wifi_strength = a.get_property::<u8>("Strength").await.map(i32::from).unwrap_or(-1);
                let ssid: Vec<u8> = a.get_property("Ssid").await.unwrap_or_default();
                s.wifi_ssid = String::from_utf8_lossy(&ssid).into_owned();
            }
            break;
        }
    }

    // Cellular
    if let Ok(objs) = managed_objects(c, "org.freedesktop.ModemManager1", "/org/freedesktop/ModemManager1").await
        && let Some(path) = objs.keys().next()
        && let Ok(m) = proxy(c, "org.freedesktop.ModemManager1", path.as_str(),
                             "org.freedesktop.ModemManager1.Modem").await
    {
        s.cell_strength = m.get_property::<(u32, bool)>("SignalQuality").await.map(|(q, _)| q as i32).unwrap_or(0);
        s.cell_tech = tech_label(m.get_property::<u32>("AccessTechnologies").await.unwrap_or(0)).into();
        s.no_sim = m.get_property::<OwnedObjectPath>("Sim").await.map(|p| p.as_str() == "/").unwrap_or(false);
    }

    // Bluetooth
    if let Some(adapter) = bt_adapter(c).await
        && let Ok(a) = proxy(c, "org.bluez", adapter.as_str(), "org.bluez.Adapter1").await
    {
        s.bt_available = true;
        s.bt_enabled = a.get_property("Powered").await.unwrap_or(false);
    }
    s
}

fn tech_label(bits: u32) -> &'static str {
    // MMModemAccessTechnology
    if bits & (1 << 15) != 0 {
        "5G"
    } else if bits & (1 << 14) != 0 {
        "4G"
    } else if bits & (1 << 10) != 0 {
        "H+"
    } else if bits & ((1 << 5) | (1 << 7) | (1 << 8) | (1 << 9)) != 0 {
        "3G"
    } else if bits & (1 << 4) != 0 {
        "E"
    } else if bits & ((1 << 1) | (1 << 3)) != 0 {
        "G"
    } else {
        ""
    }
}

async fn bt_adapter(c: &Connection) -> Option<OwnedObjectPath> {
    let objs = managed_objects(c, "org.bluez", "/").await.ok()?;
    objs.into_iter().find(|(_, ifaces)| ifaces.contains_key("org.bluez.Adapter1")).map(|(p, _)| p)
}

/// (current, max, device name) of the first backlight.
fn read_backlight() -> Option<(u32, u32, String)> {
    let dir = fs::read_dir("/sys/class/backlight").ok()?.flatten().next()?.path();
    let read = |f: &str| fs::read_to_string(dir.join(f)).ok()?.trim().parse::<u32>().ok();
    let max = read("max_brightness")?.max(1);
    Some((read("brightness")?, max, dir.file_name()?.to_string_lossy().into_owned()))
}

/// `wpctl get-volume` prints e.g. "Volume: 0.40 [MUTED]".
fn read_volume() -> Option<(i32, bool)> {
    let out = std::process::Command::new("wpctl")
        .args(["get-volume", "@DEFAULT_AUDIO_SINK@"])
        .output()
        .ok()?;
    let text = String::from_utf8_lossy(&out.stdout);
    let v: f64 = text.split_whitespace().nth(1)?.parse().ok()?;
    Some(((v * 100.0).round() as i32, text.contains("MUTED")))
}

fn wpctl(args: &[&str]) {
    let _ = std::process::Command::new("wpctl").args(args).status();
}

/// The torch LED's sysfs directory, if the phone has one.
fn torch() -> Option<std::path::PathBuf> {
    fs::read_dir("/sys/class/leds").ok()?.flatten().map(|e| e.path()).find(|p| {
        let n = p.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
        n.contains("torch") || n.contains("flash")
    })
}

pub async fn apply(c: Option<&Connection>, cmd: Command) {
    if let Command::Torch(on) = cmd {
        // Writable thanks to dist/udev/71-mosaic-torch.rules.
        if let Some(t) = torch() {
            let max = fs::read_to_string(t.join("max_brightness")).ok().and_then(|v| v.trim().parse::<u32>().ok()).unwrap_or(1);
            if let Err(e) = fs::write(t.join("brightness"), if on { max.to_string() } else { "0".into() }) {
                eprintln!("mosaic-shell: torch: {e} (needs the udev rule in dist/udev)");
            }
        }
        return;
    }
    // Audio goes through wpctl and needs no bus connection.
    match cmd {
        Command::VolumeStep(d) => {
            let arg = format!("{}%{}", d.abs(), if d >= 0 { "+" } else { "-" });
            return wpctl(&["set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", &arg]);
        }
        Command::Volume(v) => return wpctl(&["set-volume", "@DEFAULT_AUDIO_SINK@", &format!("{:.2}", v.clamp(0.0, 1.0))]),
        Command::Mute(m) => return wpctl(&["set-mute", "@DEFAULT_AUDIO_SINK@", if m { "1" } else { "0" }]),
        _ => {}
    }
    let Some(c) = c else { return };
    let result: zbus::Result<()> = async {
        match cmd {
            Command::Wifi(on) => set_nm(c, "WirelessEnabled", on).await,
            Command::Bluetooth(on) => set_bt(c, on).await,
            Command::Airplane(on) => {
                // Airplane mode: every radio off (or back on).
                set_nm(c, "WirelessEnabled", !on).await?;
                let _ = set_nm(c, "WwanEnabled", !on).await;
                let _ = set_bt(c, !on).await;
                Ok(())
            }
            Command::VolumeStep(_) | Command::Volume(_) | Command::Mute(_) | Command::Torch(_) => Ok(()),
            Command::MobileData(on) => set_nm(c, "WwanEnabled", on).await,
            Command::BatterySaver(on) => crate::power_profile::set_saver(c, on).await,
            Command::Screen(on) => {
                use std::sync::atomic::Ordering;
                let Some((cur, max, name)) = read_backlight() else { return Ok(()) };
                let value = if on {
                    let saved = SAVED_BRIGHTNESS.load(Ordering::Relaxed);
                    if saved > 0 { saved } else { max / 4 }
                } else {
                    if cur > 0 {
                        SAVED_BRIGHTNESS.store(cur, Ordering::Relaxed);
                    }
                    0
                };
                proxy(c, "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                      "org.freedesktop.login1.Session").await?
                    .call::<_, _, ()>("SetBrightness", &("backlight", name.as_str(), value))
                    .await
            }
            Command::Brightness(v) => {
                let Some((_, max, name)) = read_backlight() else { return Ok(()) };
                let value = ((v.clamp(0.0, 1.0) * max as f64).round() as u32).max(1);
                proxy(c, "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                      "org.freedesktop.login1.Session").await?
                    .call::<_, _, ()>("SetBrightness", &("backlight", name.as_str(), value))
                    .await
            }
        }
    }
    .await;
    if let Err(e) = result {
        eprintln!("mosaic-shell: system command failed: {e}");
    }
}

async fn set_nm(c: &Connection, prop: &str, on: bool) -> zbus::Result<()> {
    proxy(c, "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
          "org.freedesktop.NetworkManager").await?
        .set_property(prop, on)
        .await
        .map_err(Into::into)
}

async fn set_bt(c: &Connection, on: bool) -> zbus::Result<()> {
    let Some(adapter) = bt_adapter(c).await else { return Ok(()) };
    proxy(c, "org.bluez", adapter.as_str(), "org.bluez.Adapter1").await?
        .set_property("Powered", on)
        .await
        .map_err(Into::into)
}
