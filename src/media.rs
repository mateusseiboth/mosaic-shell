//! What is playing, from any MPRIS player on the session bus (Música,
//! Firefox, mpv…), for the volume banner and the lock screen, and the
//! play/pause, next and previous buttons.

use std::collections::HashMap;
use std::time::Duration;

use zbus::proxy::{Builder, CacheProperties};
use zbus::OwnedVariant;
use zbus::{Connection, Proxy};

const PREFIX: &str = "org.mpris.MediaPlayer2.";
const PATH: &str = "/org/mpris/MediaPlayer2";
const PLAYER: &str = "org.mpris.MediaPlayer2.Player";

#[derive(Debug, Clone, Default, PartialEq)]
pub struct NowPlaying {
    /// Bus name of the player, "" when nothing is there.
    pub player: String,
    pub playing: bool,
    pub title: String,
    pub artist: String,
    /// Cover URL (file:// or http), may be empty.
    pub art: String,
}

/// The player to show: the first one playing, else the first paused one.
/// `players` are (bus name, PlaybackStatus).
pub fn pick_player(players: &[(String, String)]) -> Option<String> {
    let by_status = |status: &str| players.iter().find(|(_, s)| s == status).map(|(name, _)| name.clone());
    by_status("Playing").or_else(|| by_status("Paused"))
}

pub fn is_player_name(name: &str) -> bool {
    name.starts_with(PREFIX)
}

/// xesam:artist is a list; show the names joined.
pub fn join_artists(artists: &[String]) -> String {
    artists.join(", ")
}

/// The fields we show, from MPRIS Metadata.
pub fn read_metadata(metadata: &HashMap<String, OwnedVariant>) -> (String, String, String) {
    let text =
        |key: &str| metadata.get(key).and_then(|v| String::try_from(v.try_clone().ok()?).ok()).unwrap_or_default();
    let artists = metadata
        .get("xesam:artist")
        .and_then(|v| Vec::<String>::try_from(v.try_clone().ok()?).ok())
        .unwrap_or_default();
    (text("xesam:title"), join_artists(&artists), text("mpris:artUrl"))
}

async fn proxy<'a>(c: &Connection, dest: &'a str, path: &'a str, iface: &'a str) -> zbus::Result<Proxy<'a>> {
    Builder::<Proxy>::new(c)
        .destination(dest)
        .path(path)
        .interface(iface)
        .cache_properties(CacheProperties::No)
        .build()
        .await
}

async fn find_now_playing(c: &Connection) -> NowPlaying {
    let Ok(bus) = proxy(c, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus").await else {
        return NowPlaying::default();
    };
    let names: Vec<String> = bus.call("ListNames", &()).await.unwrap_or_default();
    let mut players = Vec::new();
    for name in names.into_iter().filter(|n| is_player_name(n)) {
        let Ok(p) = proxy(c, &name, PATH, PLAYER).await else { continue };
        let status: String = p.get_property("PlaybackStatus").await.unwrap_or_default();
        players.push((name.clone(), status));
    }
    let Some(player) = pick_player(&players) else { return NowPlaying::default() };
    let Ok(p) = proxy(c, &player, PATH, PLAYER).await else { return NowPlaying::default() };
    let metadata: HashMap<String, OwnedVariant> = p.get_property("Metadata").await.unwrap_or_default();
    let (title, artist, art) = read_metadata(&metadata);
    let playing = players.iter().any(|(n, s)| *n == player && s == "Playing");
    NowPlaying { player, playing, title, artist, art }
}

/// A button: "PlayPause", "Next" or "Previous" on `player`.
pub async fn send(c: &Connection, player: &str, method: &str) {
    let Ok(p) = proxy(c, player, PATH, PLAYER).await else { return };
    if let Err(e) = p.call::<_, _, ()>(method, &()).await {
        eprintln!("mosaic-shell: {method} on {player}: {e}");
    }
}

/// Look every second and report each change.
pub fn watch(sink: Box<dyn Fn(NowPlaying) + Send + Sync>) {
    std::thread::spawn(move || {
        let Ok(conn) = zbus::block_on(Connection::session()) else { return };
        let mut last = NowPlaying::default();
        loop {
            let now = zbus::block_on(find_now_playing(&conn));
            if now != last {
                last = now.clone();
                sink(now);
            }
            std::thread::sleep(Duration::from_secs(1));
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use zbus::zvariant::Value;

    /// A metadata map as players send it.
    fn metadata_of(title: &str, artists: &[&str], art: &str) -> HashMap<String, OwnedVariant> {
        let mut m = HashMap::new();
        m.insert("xesam:title".to_string(), OwnedVariant::try_from(Value::from(title)).unwrap());
        let list: Vec<String> = artists.iter().map(|a| a.to_string()).collect();
        m.insert("xesam:artist".to_string(), OwnedVariant::try_from(Value::from(list)).unwrap());
        m.insert("mpris:artUrl".to_string(), OwnedVariant::try_from(Value::from(art)).unwrap());
        m
    }

    fn players(list: &[(&str, &str)]) -> Vec<(String, String)> {
        list.iter().map(|(n, s)| (n.to_string(), s.to_string())).collect()
    }

    #[test]
    fn the_playing_player_wins_over_a_paused_one() {
        let list =
            players(&[("org.mpris.MediaPlayer2.firefox", "Paused"), ("org.mpris.MediaPlayer2.mosaic", "Playing")]);
        assert_eq!(pick_player(&list), Some("org.mpris.MediaPlayer2.mosaic".into()));
    }

    #[test]
    fn a_paused_player_still_shows_and_stopped_ones_do_not() {
        assert_eq!(
            pick_player(&players(&[
                ("org.mpris.MediaPlayer2.mpv", "Stopped"),
                ("org.mpris.MediaPlayer2.vlc", "Paused")
            ])),
            Some("org.mpris.MediaPlayer2.vlc".into())
        );
        assert_eq!(pick_player(&players(&[("org.mpris.MediaPlayer2.mpv", "Stopped")])), None);
        assert_eq!(pick_player(&[]), None);
    }

    #[test]
    fn only_mpris_names_are_players() {
        assert!(is_player_name("org.mpris.MediaPlayer2.spotify"));
        assert!(!is_player_name("org.freedesktop.Notifications"));
    }

    #[test]
    fn metadata_gives_title_artists_and_cover() {
        let m = metadata_of("Garota de Ipanema", &["Tom Jobim", "Vinicius de Moraes"], "file:///tmp/capa.jpg");
        assert_eq!(
            read_metadata(&m),
            ("Garota de Ipanema".into(), "Tom Jobim, Vinicius de Moraes".into(), "file:///tmp/capa.jpg".into())
        );
    }

    #[test]
    fn missing_metadata_is_empty_text() {
        assert_eq!(read_metadata(&HashMap::new()), (String::new(), String::new(), String::new()));
    }
}
