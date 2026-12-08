//! Live tiles and pinned ("secondary") tiles, both file based so any app can
//! use them without linking anything:
//!
//! - `~/.cache/mosaic/tiles/<desktop id>.json` = `{"count": 3, "back": ["line", …]}`
//!   updates that app's tile: the count beside its glyph, and the lines on
//!   the back it turns over to (both optional). Older per-app files are read
//!   too: `weather-tile.json` (Clima) and `notes-tile.json` (Notas).
//! - `~/.cache/mosaic/pins/<name>.json` = `{"title", "icon", "exec", "back"?}`
//!   asks to pin a tile (a contact, a settings page, a note…). The shell adds
//!   it to Start, keeps it in start.json and removes the request.

use std::collections::BTreeMap;
use std::path::Path;

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct Live {
    #[serde(default)]
    pub count: u32,
    #[serde(default)]
    pub back: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Pin {
    pub title: String,
    #[serde(default)]
    pub icon: String,
    pub exec: String,
    #[serde(default)]
    pub back: Vec<String>,
}

pub fn parse_live(text: &str) -> Option<Live> {
    serde_json::from_str(text).ok()
}

/// Clima's weather-tile.json: {"city","temp","condition",…}.
pub fn parse_weather(text: &str) -> Option<Live> {
    let v: serde_json::Value = serde_json::from_str(text).ok()?;
    let temp = v.get("temp")?.as_f64()?;
    let lines = [format!("{}°", temp.round() as i64), text_of(&v, "condition"), text_of(&v, "city")];
    Some(Live { count: 0, back: lines.into_iter().filter(|l| !l.is_empty()).collect() })
}

/// Notas' notes-tile.json: {"title","snippet",…}.
pub fn parse_notes(text: &str) -> Option<Live> {
    let v: serde_json::Value = serde_json::from_str(text).ok()?;
    let lines = [text_of(&v, "title"), text_of(&v, "snippet")];
    let back: Vec<String> = lines.into_iter().filter(|l| !l.is_empty()).collect();
    (!back.is_empty()).then_some(Live { count: 0, back })
}

fn text_of(v: &serde_json::Value, key: &str) -> String {
    v.get(key).and_then(|x| x.as_str()).unwrap_or_default().trim().to_string()
}

/// A pin request is usable when it has a title and something to run.
pub fn parse_pin(text: &str) -> Option<Pin> {
    let pin: Pin = serde_json::from_str(text).ok()?;
    let usable = !pin.title.trim().is_empty() && !pin.exec.trim().is_empty();
    usable.then_some(pin)
}

/// Reads one app's own tile file into live tile data.
type ParseLive = fn(&str) -> Option<Live>;

/// Every live tile found under `cache` (…/.cache/mosaic), by desktop id.
pub fn load_live(cache: &Path) -> BTreeMap<String, Live> {
    let mut out = BTreeMap::new();
    let legacy: [(&str, &str, ParseLive); 2] = [
        ("weather-tile.json", "org.mosaic.Weather", parse_weather),
        ("notes-tile.json", "org.mosaic.Notes", parse_notes),
    ];
    for (file, id, parse) in legacy {
        if let Some(live) = std::fs::read_to_string(cache.join(file)).ok().and_then(|t| parse(&t)) {
            out.insert(id.to_string(), live);
        }
    }
    for (id, text) in read_json_files(&cache.join("tiles")) {
        if let Some(live) = parse_live(&text) {
            out.insert(id, live);
        }
    }
    out
}

/// Pin requests waiting under `cache`, by request name. Each *.json read is
/// removed (a broken one too, so it isn't retried forever); anything else,
/// such as a request still being written to a temporary file, stays.
pub fn take_pins(cache: &Path) -> Vec<(String, Pin)> {
    let dir = cache.join("pins");
    let files = read_json_files(&dir);
    for (name, _) in &files {
        let _ = std::fs::remove_file(dir.join(format!("{name}.json")));
    }
    files.into_iter().filter_map(|(name, text)| parse_pin(&text).map(|p| (name, p))).collect()
}

/// (file stem, contents) of the *.json files in `dir`, sorted by name.
fn read_json_files(dir: &Path) -> Vec<(String, String)> {
    let Ok(entries) = std::fs::read_dir(dir) else { return Vec::new() };
    let mut files: Vec<(String, String)> = entries
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|x| x == "json"))
        .filter_map(|p| Some((p.file_stem()?.to_string_lossy().into_owned(), std::fs::read_to_string(&p).ok()?)))
        .collect();
    files.sort();
    files
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> std::path::PathBuf {
        let dir = std::env::temp_dir().join(format!("mosaic-tiles-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn live_tile_has_a_count_and_back_lines() {
        let live = parse_live(r#"{"count": 3, "back": ["Ana", "Chego em 10 minutos"]}"#).unwrap();
        assert_eq!(live, Live { count: 3, back: vec!["Ana".into(), "Chego em 10 minutos".into()] });
    }

    #[test]
    fn live_tile_fields_are_optional() {
        assert_eq!(parse_live("{}"), Some(Live::default()));
        assert_eq!(parse_live("not json"), None);
    }

    #[test]
    fn weather_file_turns_into_back_lines() {
        let live = parse_weather(r#"{"city":"Campo Grande","temp":27.4,"condition":"parcialmente nublado"}"#).unwrap();
        assert_eq!(live.back, vec!["27°", "parcialmente nublado", "Campo Grande"]);
        assert_eq!(parse_weather(r#"{"city":"x"}"#), None);
    }

    #[test]
    fn notes_file_shows_title_and_snippet() {
        let live = parse_notes(r#"{"title":"Mercado","snippet":"pão, leite"}"#).unwrap();
        assert_eq!(live.back, vec!["Mercado", "pão, leite"]);
        assert_eq!(parse_notes(r#"{"title":""}"#), None);
    }

    #[test]
    fn a_pin_needs_a_title_and_a_command() {
        assert!(parse_pin(r#"{"title":"Ana","exec":"mosaic-people --contact 1"}"#).is_some());
        assert!(parse_pin(r#"{"title":"","exec":"x"}"#).is_none());
        assert!(parse_pin(r#"{"title":"Ana","exec":"  "}"#).is_none());
        assert!(parse_pin(r#"{"title":"Ana"}"#).is_none());
    }

    #[test]
    fn load_live_reads_the_tiles_folder_and_the_older_files() {
        let cache = scratch("load");
        std::fs::create_dir_all(cache.join("tiles")).unwrap();
        std::fs::write(cache.join("tiles/org.mosaic.Mail.json"), r#"{"count":2}"#).unwrap();
        std::fs::write(cache.join("tiles/broken.json"), "{").unwrap();
        std::fs::write(cache.join("weather-tile.json"), r#"{"city":"Rio","temp":30}"#).unwrap();
        let all = load_live(&cache);
        assert_eq!(all["org.mosaic.Mail"].count, 2);
        assert_eq!(all["org.mosaic.Weather"].back, vec!["30°", "Rio"]);
        assert!(!all.contains_key("broken"));
    }

    #[test]
    fn take_pins_leaves_a_request_still_being_written() {
        let cache = scratch("writing");
        std::fs::create_dir_all(cache.join("pins")).unwrap();
        std::fs::write(cache.join("pins/ana.json.tmp"), r#"{"title":"Ana""#).unwrap();
        assert!(take_pins(&cache).is_empty());
        assert!(cache.join("pins/ana.json.tmp").exists());
    }

    #[test]
    fn take_pins_reads_and_removes_the_requests() {
        let cache = scratch("pins");
        std::fs::create_dir_all(cache.join("pins")).unwrap();
        std::fs::write(cache.join("pins/ana.json"), r#"{"title":"Ana","exec":"mosaic-people --contact 1"}"#).unwrap();
        std::fs::write(cache.join("pins/bad.json"), "{").unwrap();
        let pins = take_pins(&cache);
        assert_eq!(pins.len(), 1);
        assert_eq!(pins[0].0, "ana");
        assert_eq!(pins[0].1.title, "Ana");
        assert!(std::fs::read_dir(cache.join("pins")).unwrap().next().is_none());
    }
}
