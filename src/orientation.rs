//! Which way the phone is held, from iio-sensor-proxy's accelerometer
//! (net.hadess.SensorProxy on the system bus). Nothing happens without the
//! service or a sensor (a desktop).

use std::time::Duration;

use zbus::proxy::{Builder, CacheProperties};
use zbus::{Connection, Proxy};

/// How far (clockwise, degrees) to turn the app area so it stands upright,
/// for an iio-sensor-proxy orientation. None: keep the current one (upside
/// down, as on the phone, and "undefined" while the phone lies flat).
pub fn angle_for(orientation: &str) -> Option<i32> {
    match orientation {
        "normal" => Some(0),
        // Turned clockwise: the left edge points up, so the picture turns back
        // counter-clockwise.
        "left-up" => Some(270),
        "right-up" => Some(90),
        _ => None,
    }
}

/// Is the picture lying on its side (width and height swapped)?
pub fn is_sideways(angle: i32) -> bool {
    angle.rem_euclid(180) == 90
}

async fn sensor(c: &Connection) -> zbus::Result<Proxy<'static>> {
    Builder::<Proxy>::new(c)
        .destination("net.hadess.SensorProxy")
        .path("/net/hadess/SensorProxy")
        .interface("net.hadess.SensorProxy")
        .cache_properties(CacheProperties::No)
        .build()
        .await
}

/// Start watching on a thread of its own; `sink` gets the angle each time it changes.
pub fn watch(sink: Box<dyn Fn(i32) + Send + Sync>) {
    std::thread::spawn(move || {
        let Ok(conn) = zbus::block_on(Connection::system()) else { return };
        let Ok(proxy) = zbus::block_on(sensor(&conn)) else { return };
        if !zbus::block_on(proxy.get_property::<bool>("HasAccelerometer")).unwrap_or(false) {
            return;
        }
        // The claim lasts as long as this connection.
        if zbus::block_on(proxy.call::<_, _, ()>("ClaimAccelerometer", &())).is_err() {
            return;
        }
        let mut last = 0;
        loop {
            let orientation: String =
                zbus::block_on(proxy.get_property("AccelerometerOrientation")).unwrap_or_default();
            if let Some(angle) = angle_for(&orientation).filter(|a| *a != last) {
                last = angle;
                sink(angle);
            }
            std::thread::sleep(Duration::from_millis(400));
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn portrait_is_upright() {
        assert_eq!(angle_for("normal"), Some(0));
    }

    #[test]
    fn landscape_turns_against_the_phone() {
        assert_eq!(angle_for("left-up"), Some(270));
        assert_eq!(angle_for("right-up"), Some(90));
    }

    #[test]
    fn upside_down_and_flat_keep_the_current_angle() {
        assert_eq!(angle_for("bottom-up"), None);
        assert_eq!(angle_for("undefined"), None);
        assert_eq!(angle_for(""), None);
    }

    #[test]
    fn sideways_means_a_quarter_turn() {
        assert!(!is_sideways(0));
        assert!(is_sideways(90));
        assert!(!is_sideways(180));
        assert!(is_sideways(270));
        assert!(is_sideways(-90));
    }
}
