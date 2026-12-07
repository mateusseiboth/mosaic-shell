//! Phone buttons (power, volume) read straight from evdev, so they work
//! whatever has keyboard focus (a focused app window takes every key event
//! Qt delivers, shortcuts included).

use std::fs::File;
use std::io::Read;

pub const KEY_VOLUMEDOWN: u16 = 114;
pub const KEY_VOLUMEUP: u16 = 115;
pub const KEY_POWER: u16 = 116;

/// One button event: key code and whether it went down (true) or up.
pub type Sink = Box<dyn Fn(u16, bool) + Send + Sync>;

/// Event devices whose key bitmap has power or volume keys, from
/// /proc/bus/input/devices.
fn button_devices() -> Vec<String> {
    let text = std::fs::read_to_string("/proc/bus/input/devices").unwrap_or_default();
    let mut out = Vec::new();
    for block in text.split("\n\n") {
        let handler = block
            .lines()
            .find_map(|l| l.strip_prefix("H: Handlers="))
            .and_then(|h| h.split_whitespace().find(|w| w.starts_with("event")));
        let keys = block.lines().find_map(|l| l.strip_prefix("B: KEY="));
        if let (Some(ev), Some(bits)) = (handler, keys)
            && [KEY_POWER, KEY_VOLUMEUP, KEY_VOLUMEDOWN].iter().any(|&k| has_bit(bits, k))
            // Full keyboards also have these keys; leave those to Qt.
            && !has_bit(bits, 30 /* KEY_A */)
        {
            out.push(format!("/dev/input/{ev}"));
        }
    }
    out
}

/// The bitmap is hex words, most significant first, each `usize` wide.
fn has_bit(bits: &str, bit: u16) -> bool {
    let words: Vec<&str> = bits.split_whitespace().collect();
    let width = usize::BITS as usize;
    let index = bit as usize / width;
    let Some(word) = words.len().checked_sub(1 + index).map(|i| words[i]) else { return false };
    usize::from_str_radix(word, 16).map(|w| w >> (bit as usize % width) & 1 == 1).unwrap_or(false)
}

/// Code passed to the sink for any input on non-button devices (touch…),
/// used to keep the screen on.
pub const ACTIVITY: u16 = 0;

fn all_devices() -> Vec<String> {
    (0..32).map(|i| format!("/dev/input/event{i}")).filter(|p| std::path::Path::new(p).exists()).collect()
}

/// Read every input device on its own thread: buttons report press and
/// release, everything else reports activity. Returns how many button
/// devices were opened.
pub fn watch(sink: Sink) -> usize {
    let sink = std::sync::Arc::new(sink);
    let buttons = button_devices();
    for path in all_devices().into_iter().filter(|p| !buttons.contains(p)) {
        let Ok(mut file) = File::open(&path) else { continue };
        let sink = sink.clone();
        std::thread::spawn(move || {
            let mut buf = [0u8; 4096];
            let mut last = std::time::Instant::now() - std::time::Duration::from_secs(10);
            while let Ok(n) = file.read(&mut buf) {
                if n == 0 {
                    return;
                }
                // At most one activity report a second.
                if last.elapsed() >= std::time::Duration::from_secs(1) {
                    last = std::time::Instant::now();
                    sink(ACTIVITY, true);
                }
            }
        });
    }
    let mut opened = 0;
    for path in buttons {
        let Ok(mut file) = File::open(&path) else {
            eprintln!("mosaic-shell: can't read {path} (needs the udev rule in dist/udev)");
            continue;
        };
        opened += 1;
        let sink = sink.clone();
        std::thread::spawn(move || {
            // struct input_event: struct timeval (2 × long), u16 type, u16 code, s32 value.
            let tv = 2 * std::mem::size_of::<libc_long>();
            let size = tv + 8;
            let mut buf = vec![0u8; size * 16];
            loop {
                let Ok(n) = file.read(&mut buf) else { return };
                if n == 0 {
                    return;
                }
                for ev in buf[..n].chunks_exact(size) {
                    let kind = u16::from_ne_bytes([ev[tv], ev[tv + 1]]);
                    let code = u16::from_ne_bytes([ev[tv + 2], ev[tv + 3]]);
                    let value = i32::from_ne_bytes([ev[tv + 4], ev[tv + 5], ev[tv + 6], ev[tv + 7]]);
                    // EV_KEY, and only press (1) / release (0), not auto-repeat (2).
                    if kind == 1 && value != 2 {
                        sink(code, value == 1);
                    }
                }
            }
        });
    }
    opened
}

#[allow(non_camel_case_types)]
type libc_long = std::os::raw::c_long;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bitmap() {
        // pmic_pwrkey on the lisa: "10000000000000 0" -> bit 116.
        assert!(has_bit("10000000000000 0", KEY_POWER));
        assert!(!has_bit("10000000000000 0", KEY_VOLUMEUP));
        // gpio-keys (volume up): "8000000000000 0" -> bit 115.
        assert!(has_bit("8000000000000 0", KEY_VOLUMEUP));
        // pmic_resin (volume down): "4000000000000 0" -> bit 114.
        assert!(has_bit("4000000000000 0", KEY_VOLUMEDOWN));
    }
}
