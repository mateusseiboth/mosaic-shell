//! Where the shell finds its QML pieces: a checkout next to this crate while
//! developing, the installed copy under /usr/share/mosaic otherwise.

use std::path::{Path, PathBuf};

/// The first directory in `candidates` that holds `marker` (a file or
/// directory relative to it).
pub fn find_with(candidates: &[PathBuf], marker: &str) -> Option<PathBuf> {
    candidates.iter().find(|dir| dir.join(marker).exists()).cloned()
}

/// Development directory first, then the installed one; the installed one
/// even when neither exists, so the error names a real install path.
pub fn resolve(dev: &Path, installed: &Path, marker: &str) -> PathBuf {
    let candidates = [dev.to_path_buf(), installed.to_path_buf()];
    find_with(&candidates, marker).unwrap_or_else(|| installed.to_path_buf())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("mosaic-paths-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn find_with_returns_the_first_candidate_holding_the_marker() {
        let base = scratch("first");
        let a = base.join("a");
        let b = base.join("b");
        std::fs::create_dir_all(a.join("pt_BR")).unwrap();
        std::fs::create_dir_all(b.join("pt_BR")).unwrap();
        assert_eq!(find_with(&[a.clone(), b], "pt_BR"), Some(a));
    }

    #[test]
    fn find_with_skips_candidates_without_the_marker() {
        let base = scratch("skip");
        let a = base.join("a");
        let b = base.join("b");
        std::fs::create_dir_all(&a).unwrap();
        std::fs::create_dir_all(b.join("fallback")).unwrap();
        std::fs::write(b.join("fallback/main.qml"), "").unwrap();
        assert_eq!(find_with(&[a, b.clone()], "fallback/main.qml"), Some(b));
    }

    #[test]
    fn find_with_is_none_when_nothing_matches() {
        let base = scratch("none");
        assert_eq!(find_with(&[base.join("x"), base.join("y")], "qmldir"), None);
    }

    #[test]
    fn resolve_prefers_the_development_checkout() {
        let base = scratch("dev");
        let dev = base.join("dev");
        std::fs::create_dir_all(dev.join("fallback")).unwrap();
        assert_eq!(resolve(&dev, &base.join("usr"), "fallback"), dev);
    }

    #[test]
    fn resolve_falls_back_to_the_installed_path() {
        let base = scratch("installed");
        let installed = base.join("usr/share/mosaic/keyboard/layouts");
        assert_eq!(resolve(&base.join("dev"), &installed, "fallback"), installed);
    }
}
