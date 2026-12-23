use std::f32::consts::PI;

const REACH: f32 = 3.;
const CELLS_PER_SIGMA: f32 = 4.;
const MAX_CELLS: f32 = 512.;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Shape {
    pub frame: [f32; 2],
    pub picture: [f32; 4],
    pub sigma: f32,
}

pub struct Blurred {
    pub width: u32,
    pub height: u32,
    pub reach: f32,
    pub pixels: Vec<u8>,
}

fn overlap(low: f32, high: f32, index: usize) -> f32 {
    (high.min(index as f32 + 1.) - low.max(index as f32)).max(0.)
}

fn kernel(sigma: f32) -> Vec<f32> {
    let radius = (sigma * REACH).ceil() as i32;
    let weight = |i: i32| (-((i * i) as f32) / (2. * sigma * sigma)).exp() / ((2. * PI).sqrt() * sigma);
    let weights: Vec<f32> = (-radius..=radius).map(weight).collect();
    let sum: f32 = weights.iter().sum();
    weights.iter().map(|w| w / sum).collect()
}

fn smooth(cells: &[[f32; 4]], width: usize, height: usize, kernel: &[f32], across: bool) -> Vec<[f32; 4]> {
    let radius = (kernel.len() / 2) as isize;
    let mut out = vec![[0.; 4]; cells.len()];
    for y in 0..height {
        for x in 0..width {
            let mut sum = [0.; 4];
            for (i, weight) in kernel.iter().enumerate() {
                let offset = i as isize - radius;
                let (sx, sy) = if across { (x as isize + offset, y as isize) } else { (x as isize, y as isize + offset) };
                if sx < 0 || sy < 0 || sx >= width as isize || sy >= height as isize {
                    continue;
                }
                let cell = cells[sy as usize * width + sx as usize];
                for (total, channel) in sum.iter_mut().zip(cell) {
                    *total += channel * weight;
                }
            }
            out[y * width + x] = sum;
        }
    }
    out
}

pub fn blur(source: &[[u8; 4]], size: (u32, u32), premultiplied: bool, shape: Shape) -> Option<Blurred> {
    let Shape { frame: [w, h], picture: [px, py, pw, ph], sigma } = shape;
    let (columns, rows) = (size.0 as usize, size.1 as usize);
    let values = [w, h, px, py, pw, ph, sigma];
    if !values.iter().all(|v| v.is_finite()) || w <= 0. || h <= 0. || pw <= 0. || ph <= 0. || sigma <= 0. || columns == 0 || rows == 0 || source.len() < columns * rows {
        return None;
    }
    let reach = sigma * REACH;
    let cell = (sigma / CELLS_PER_SIGMA).max((w.max(h) + 2. * reach) / MAX_CELLS);
    let (width, height) = (((w + 2. * reach) / cell).ceil() as usize, ((h + 2. * reach) / cell).ceil() as usize);
    let (step_x, step_y) = ((w + 2. * reach) / width as f32, (h + 2. * reach) / height as f32);
    let (scale_x, scale_y) = (columns as f32 / pw, rows as f32 / ph);
    let span = |index: usize, step: f32, limit: f32, start: f32, length: f32, scale: f32, count: usize| {
        let low = (index as f32 * step - reach).max(0.).max(start);
        let high = ((index as f32 + 1.) * step - reach).min(limit).min(start + length);
        (high > low).then(|| {
            let (low, high) = ((low - start) * scale, ((high - start) * scale).min(count as f32));
            (low, high, (high - low) / (step * scale))
        })
    };
    let mut cells = vec![[0.; 4]; width * height];
    for y in 0..height {
        let Some((top, bottom, part_y)) = span(y, step_y, h, py, ph, scale_y, rows) else { continue };
        for x in 0..width {
            let Some((left, right, part_x)) = span(x, step_x, w, px, pw, scale_x, columns) else { continue };
            let (mut sum, mut total) = ([0.; 4], 0.);
            for sy in top as usize..(bottom.ceil() as usize).min(rows) {
                let row = overlap(top, bottom, sy);
                for sx in left as usize..(right.ceil() as usize).min(columns) {
                    let weight = row * overlap(left, right, sx);
                    let pixel = source[sy * columns + sx].map(f32::from);
                    let alpha = if premultiplied { 1. } else { pixel[3] / 255. };
                    for i in 0..3 {
                        sum[i] += pixel[i] * alpha * weight;
                    }
                    sum[3] += pixel[3] * weight;
                    total += weight;
                }
            }
            if total > 0. {
                cells[y * width + x] = sum.map(|v| v / total * part_x * part_y);
            }
        }
    }
    let cells = smooth(&cells, width, height, &kernel(sigma / step_x), true);
    let cells = smooth(&cells, width, height, &kernel(sigma / step_y), false);
    let pixels = cells.into_iter().flat_map(|cell| {
        let alpha = cell[3].round().clamp(0., 255.);
        cell.map(|v| v.round().clamp(0., alpha) as u8)
    }).collect();
    Some(Blurred { width: width as u32, height: height as u32, reach, pixels })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(b: &Blurred, x: f32, y: f32, frame: f32) -> [u8; 4] {
        let across = |v: f32, count: u32| (((v + b.reach) / (frame + 2. * b.reach) * count as f32) as u32).min(count - 1);
        let i = (across(y, b.height) * b.width + across(x, b.width)) as usize * 4;
        [b.pixels[i], b.pixels[i + 1], b.pixels[i + 2], b.pixels[i + 3]]
    }

    #[test]
    fn a_flat_picture_keeps_its_color_and_fades_at_the_edge() {
        let source = vec![[200, 100, 50, 255]; 64];
        let shape = Shape { frame: [100., 100.], picture: [0., 0., 100., 100.], sigma: 10. };
        let b = blur(&source, (8, 8), false, shape).unwrap();
        assert_eq!(at(&b, 50., 50., 100.), [200, 100, 50, 255]);
        let edge = at(&b, 0.1, 50., 100.)[3];
        assert!((110..=145).contains(&edge), "{edge}");
        assert!(at(&b, -28., 50., 100.)[3] < 4);
        assert!(at(&b, 20., 50., 100.)[3] > 245);
    }

    #[test]
    fn two_halves_meet_softly_and_the_crop_is_kept() {
        let source: Vec<_> = (0..256).map(|i| if i % 16 < 8 { [255, 0, 0, 255] } else { [0, 0, 255, 255] }).collect();
        let whole = Shape { frame: [100., 100.], picture: [0., 0., 100., 100.], sigma: 5. };
        let b = blur(&source, (16, 16), false, whole).unwrap();
        let middle = at(&b, 50., 50., 100.);
        assert!((100..=155).contains(&middle[0]) && (100..=155).contains(&middle[2]), "{middle:?}");
        assert_eq!(at(&b, 25., 50., 100.), [255, 0, 0, 255]);
        let cropped = blur(&source, (16, 16), false, Shape { picture: [-200., -100., 300., 300.], ..whole }).unwrap();
        assert_eq!(at(&cropped, 50., 50., 100.), [0, 0, 255, 255]);
    }

    #[test]
    fn clear_pixels_do_not_darken_their_neighbors() {
        let source: Vec<_> = (0..256).map(|i| if i % 16 < 8 { [255, 255, 255, 255] } else { [0, 0, 0, 0] }).collect();
        let b = blur(&source, (16, 16), false, Shape { frame: [100., 100.], picture: [0., 0., 100., 100.], sigma: 5. }).unwrap();
        for pixel in b.pixels.as_chunks::<4>().0 {
            assert!(pixel[0].abs_diff(pixel[3]) <= 1, "{pixel:?}");
        }
    }

    #[test]
    fn the_result_stays_small_and_bad_shapes_are_refused() {
        let source = vec![[1, 2, 3, 255]; 4];
        let shape = Shape { frame: [9000., 40.], picture: [0., 0., 9000., 40.], sigma: 1. };
        let b = blur(&source, (2, 2), false, shape).unwrap();
        assert!(b.width <= 513 && b.height <= 513);
        for bad in [Shape { sigma: 0., ..shape }, Shape { sigma: f32::NAN, ..shape }, Shape { frame: [0., 5.], ..shape }] {
            assert!(blur(&source, (2, 2), false, bad).is_none());
        }
        assert!(blur(&source, (3, 2), false, shape).is_none());
    }
}
