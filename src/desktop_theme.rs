//! Make GTK / libadwaita apps follow Mosaic's look: dark or light style
//! (theme.ini `background`) and the closest of GNOME's accent colours to the
//! phone accent.

use std::process::{Command, Stdio};

/// GNOME's accent colours (org.gnome.desktop.interface accent-color, GNOME 47+)
/// with the shade libadwaita shows for each.
const GNOME_ACCENTS: [(&str, (u8, u8, u8)); 9] = [
    ("blue", (0x35, 0x84, 0xe4)),
    ("teal", (0x21, 0x90, 0xa4)),
    ("green", (0x3a, 0x94, 0x4a)),
    ("yellow", (0xc8, 0x88, 0x00)),
    ("orange", (0xed, 0x5b, 0x00)),
    ("red", (0xe6, 0x2d, 0x42)),
    ("pink", (0xd5, 0x61, 0x99)),
    ("purple", (0x91, 0x41, 0xac)),
    ("slate", (0x6f, 0x83, 0x96)),
];

/// "#rrggbb" to its three channels.
pub fn parse_hex(hex: &str) -> Option<(u8, u8, u8)> {
    let digits = hex.strip_prefix('#')?;
    if digits.len() != 6 {
        return None;
    }
    let channel = |i: usize| u8::from_str_radix(&digits[i..i + 2], 16).ok();
    Some((channel(0)?, channel(2)?, channel(4)?))
}

/// The GNOME accent nearest to `hex` (plain RGB distance); "blue" when the
/// colour can't be read.
pub fn find_gnome_accent(hex: &str) -> &'static str {
    let Some((r, g, b)) = parse_hex(hex) else { return "blue" };
    let distance = |(cr, cg, cb): (u8, u8, u8)| {
        let d = |a: u8, c: u8| (a as i32 - c as i32).pow(2);
        d(r, cr) + d(g, cg) + d(b, cb)
    };
    GNOME_ACCENTS.iter().min_by_key(|(_, rgb)| distance(*rgb)).map(|(name, _)| *name).unwrap_or("blue")
}

/// GNOME's color-scheme for Mosaic's light or dark theme.
pub fn find_color_scheme(light: bool) -> &'static str {
    if light { "default" } else { "prefer-dark" }
}

/// Running as the Mosaic session (mosaic-session sets XDG_CURRENT_DESKTOP)?
/// Nested in another desktop or taking screenshots, the user's own desktop
/// settings must stay as they are.
pub fn is_mosaic_session(current_desktop: Option<&str>) -> bool {
    current_desktop == Some("Mosaic")
}

/// Light or dark style and the matching accent, through gsettings (ignored
/// when gsettings or the keys are missing, e.g. before GNOME 47), only in the
/// Mosaic session.
pub fn apply(accent_hex: &str, light: bool) {
    if !is_mosaic_session(std::env::var("XDG_CURRENT_DESKTOP").ok().as_deref()) {
        return;
    }
    let accent = find_gnome_accent(accent_hex);
    let settings = [("color-scheme", find_color_scheme(light)), ("accent-color", accent)];
    std::thread::spawn(move || {
        for (key, value) in settings {
            let _ = Command::new("gsettings")
                .args(["set", "org.gnome.desktop.interface", key, value])
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parse_hex_reads_rrggbb() {
        assert_eq!(parse_hex("#0050ef"), Some((0x00, 0x50, 0xef)));
        assert_eq!(parse_hex("#FA6800"), Some((0xfa, 0x68, 0x00)));
    }

    #[test]
    fn parse_hex_rejects_other_forms() {
        assert_eq!(parse_hex("0050ef"), None);
        assert_eq!(parse_hex("#05e"), None);
        assert_eq!(parse_hex("#zz50ef"), None);
    }

    #[test]
    fn phone_accents_map_to_the_nearest_gnome_accent() {
        assert_eq!(find_gnome_accent("#1ba1e2"), "blue"); // ciano
        assert_eq!(find_gnome_accent("#00aba9"), "teal"); // azul-petróleo
        assert_eq!(find_gnome_accent("#60a917"), "green"); // verde
        assert_eq!(find_gnome_accent("#fa6800"), "orange"); // laranja
        assert_eq!(find_gnome_accent("#e51400"), "red"); // vermelho
        assert_eq!(find_gnome_accent("#f472d0"), "pink"); // rosa
        assert_eq!(find_gnome_accent("#aa00ff"), "purple"); // violeta
        assert_eq!(find_gnome_accent("#647687"), "slate"); // aço
        assert_eq!(find_gnome_accent("#f0a30a"), "yellow"); // âmbar
    }

    #[test]
    fn only_the_mosaic_session_touches_the_desktop_settings() {
        assert!(is_mosaic_session(Some("Mosaic")));
        assert!(!is_mosaic_session(Some("GNOME")));
        assert!(!is_mosaic_session(Some("")));
        assert!(!is_mosaic_session(None));
    }

    #[test]
    fn light_theme_asks_for_the_default_scheme() {
        assert_eq!(find_color_scheme(true), "default");
        assert_eq!(find_color_scheme(false), "prefer-dark");
    }

    #[test]
    fn unreadable_colour_falls_back_to_blue() {
        assert_eq!(find_gnome_accent("cobalto"), "blue");
    }
}
