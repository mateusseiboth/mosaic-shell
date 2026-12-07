//! Battery saver = power-profiles-daemon's "power-saver" profile (the same
//! switch as Configurações > Bateria). Absent daemon: the quick action is off.

use zbus::proxy::{Builder, CacheProperties};
use zbus::{Connection, Proxy};

const SAVER_PROFILE: &str = "power-saver";
const BALANCED_PROFILE: &str = "balanced";

/// Where the daemon answers: the current name and the older one.
const SERVICES: [(&str, &str, &str); 2] = [
    (
        "org.freedesktop.UPower.PowerProfiles",
        "/org/freedesktop/UPower/PowerProfiles",
        "org.freedesktop.UPower.PowerProfiles",
    ),
    ("net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles"),
];

pub fn is_power_saver(profile: &str) -> bool {
    profile == SAVER_PROFILE
}

pub fn profile_for(saver: bool) -> &'static str {
    if saver { SAVER_PROFILE } else { BALANCED_PROFILE }
}

async fn find_proxy(c: &Connection) -> Option<Proxy<'static>> {
    for (dest, path, iface) in SERVICES {
        let built = Builder::<Proxy>::new(c)
            .destination(dest)
            .path(path)
            .interface(iface)
            .cache_properties(CacheProperties::No);
        let Ok(p) = built.build().await else { continue };
        if p.get_property::<String>("ActiveProfile").await.is_ok() {
            return Some(p);
        }
    }
    None
}

/// (daemon present, battery saver on).
pub async fn read(c: &Connection) -> (bool, bool) {
    let Some(p) = find_proxy(c).await else { return (false, false) };
    let profile: String = p.get_property("ActiveProfile").await.unwrap_or_default();
    (true, is_power_saver(&profile))
}

pub async fn set_saver(c: &Connection, on: bool) -> zbus::Result<()> {
    let Some(p) = find_proxy(c).await else { return Ok(()) };
    p.set_property("ActiveProfile", profile_for(on)).await.map_err(Into::into)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_power_saver_profile_is_battery_saver() {
        assert!(is_power_saver("power-saver"));
        assert!(!is_power_saver("balanced"));
        assert!(!is_power_saver("performance"));
        assert!(!is_power_saver(""));
    }

    #[test]
    fn turning_saver_off_goes_back_to_balanced() {
        assert_eq!(profile_for(true), "power-saver");
        assert_eq!(profile_for(false), "balanced");
    }
}
