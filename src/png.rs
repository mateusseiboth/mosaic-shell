//! A tiny PNG writer (uncompressed deflate) for the pictures apps send with
//! notifications as raw pixels (the `image-data` hint), so QML can show
//! them from a file.

const SIGNATURE: [u8; 8] = [0x89, b'P', b'N', b'G', b'\r', b'\n', 0x1a, b'\n'];

pub fn crc32(bytes: &[u8]) -> u32 {
    let mut crc = 0xffff_ffffu32;
    for &b in bytes {
        crc ^= b as u32;
        for _ in 0..8 {
            crc = if crc & 1 != 0 { (crc >> 1) ^ 0xedb8_8320 } else { crc >> 1 };
        }
    }
    !crc
}

pub fn adler32(bytes: &[u8]) -> u32 {
    let (mut a, mut b) = (1u32, 0u32);
    for &x in bytes {
        a = (a + x as u32) % 65_521;
        b = (b + a) % 65_521;
    }
    (b << 16) | a
}

/// zlib stream made of stored (uncompressed) deflate blocks.
fn zlib_stored(data: &[u8]) -> Vec<u8> {
    let mut out = vec![0x78, 0x01];
    let chunks: Vec<&[u8]> = if data.is_empty() { vec![&[]] } else { data.chunks(65_535).collect() };
    for (i, chunk) in chunks.iter().enumerate() {
        out.push(u8::from(i + 1 == chunks.len()));
        let len = chunk.len() as u16;
        out.extend_from_slice(&len.to_le_bytes());
        out.extend_from_slice(&(!len).to_le_bytes());
        out.extend_from_slice(chunk);
    }
    out.extend_from_slice(&adler32(data).to_be_bytes());
    out
}

fn chunk(out: &mut Vec<u8>, kind: &[u8; 4], data: &[u8]) {
    out.extend_from_slice(&(data.len() as u32).to_be_bytes());
    let mut body = kind.to_vec();
    body.extend_from_slice(data);
    out.extend_from_slice(&body);
    out.extend_from_slice(&crc32(&body).to_be_bytes());
}

/// Raw pixels as the notification spec sends them: rows of `rowstride`
/// bytes, 3 (RGB) or 4 (RGBA) bytes a pixel.
pub struct RawImage<'a> {
    pub width: u32,
    pub height: u32,
    pub rowstride: usize,
    pub has_alpha: bool,
    pub data: &'a [u8],
}

/// PNG bytes (RGBA), or None when the pixels don't add up.
pub fn encode(image: &RawImage) -> Option<Vec<u8>> {
    let channels = if image.has_alpha { 4 } else { 3 };
    let row = image.width as usize * channels;
    let needed = image.rowstride.checked_mul(image.height.saturating_sub(1) as usize)? + row;
    if image.width == 0 || image.height == 0 || image.rowstride < row || image.data.len() < needed {
        return None;
    }
    let mut raw = Vec::with_capacity((image.width as usize * 4 + 1) * image.height as usize);
    for y in 0..image.height as usize {
        raw.push(0); // filter: none
        let line = &image.data[y * image.rowstride..y * image.rowstride + row];
        for px in line.chunks_exact(channels) {
            raw.extend_from_slice(&px[..3]);
            raw.push(if image.has_alpha { px[3] } else { 255 });
        }
    }
    let mut header = Vec::new();
    header.extend_from_slice(&image.width.to_be_bytes());
    header.extend_from_slice(&image.height.to_be_bytes());
    header.extend_from_slice(&[8, 6, 0, 0, 0]); // 8 bits, RGBA
    let mut out = SIGNATURE.to_vec();
    chunk(&mut out, b"IHDR", &header);
    chunk(&mut out, b"IDAT", &zlib_stored(&raw));
    chunk(&mut out, b"IEND", &[]);
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn checksums_match_the_reference_values() {
        assert_eq!(crc32(b"IEND"), 0xae42_6082);
        assert_eq!(adler32(b"Wikipedia"), 0x11e6_0398);
    }

    /// Undoes zlib_stored: the bytes back from the stored blocks.
    fn inflate_stored(z: &[u8]) -> Vec<u8> {
        let mut out = Vec::new();
        let mut i = 2;
        loop {
            let last = z[i] & 1;
            let len = u16::from_le_bytes([z[i + 1], z[i + 2]]) as usize;
            out.extend_from_slice(&z[i + 5..i + 5 + len]);
            i += 5 + len;
            if last == 1 {
                break;
            }
        }
        assert_eq!(u32::from_be_bytes(z[i..i + 4].try_into().unwrap()), adler32(&out));
        out
    }

    #[test]
    fn big_data_spans_several_blocks() {
        let data: Vec<u8> = (0..200_000u32).map(|i| (i % 251) as u8).collect();
        assert_eq!(inflate_stored(&zlib_stored(&data)), data);
    }

    #[test]
    fn rgb_pixels_become_an_rgba_png() {
        // 2x1 RGB, rows padded to 8 bytes.
        let data = [255, 0, 0, 0, 255, 0, 9, 9];
        let png = encode(&RawImage { width: 2, height: 1, rowstride: 8, has_alpha: false, data: &data }).unwrap();
        assert_eq!(&png[..8], &SIGNATURE);
        assert_eq!(&png[12..16], b"IHDR");
        assert_eq!(u32::from_be_bytes(png[16..20].try_into().unwrap()), 2);
        assert_eq!(png[25], 6);
        let idat_len = u32::from_be_bytes(png[33..37].try_into().unwrap()) as usize;
        assert_eq!(&png[37..41], b"IDAT");
        let pixels = inflate_stored(&png[41..41 + idat_len]);
        assert_eq!(pixels, vec![0, 255, 0, 0, 255, 0, 255, 0, 255]);
        assert_eq!(&png[png.len() - 8..png.len() - 4], b"IEND");
    }

    #[test]
    fn pixels_that_dont_add_up_are_refused() {
        let data = [0u8; 10];
        assert!(encode(&RawImage { width: 4, height: 4, rowstride: 16, has_alpha: true, data: &data }).is_none());
        assert!(encode(&RawImage { width: 0, height: 1, rowstride: 0, has_alpha: true, data: &data }).is_none());
    }
}
