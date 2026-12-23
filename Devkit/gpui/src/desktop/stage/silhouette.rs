use super::{
    rect,
    soft::{bitmap, edges, grid},
};
use crate::desktop::blur::{REACH, kernel};
use gpui::{Bounds, Pixels, RenderImage, px};
use safer_ffi::prelude::*;
use std::sync::Arc;
use tiny_skia::{FillRule, Mask, Path, PathBuilder, Pixmap, Rect, Transform};

const MAX_AREA: f32 = 1024. * 1024.;
const MAX_SIDE: f32 = 8192.;
const PIXELS_PER_SIGMA: f32 = 24.;

#[derive_ReprC]
#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct LoomSilhouette {
    pub radius: f32,
    pub blur: f32,
    pub gain: f32,
    pub bias: f32,
    pub tint_gain: f32,
    pub tint_bias: f32,
    pub tint: u32,
    pub a: f32,
    pub b: f32,
    pub c: f32,
    pub d: f32,
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

impl LoomSilhouette {
    fn ramp(&self) -> [f32; 6] {
        [self.radius, self.blur, self.gain, self.bias, self.tint_gain, self.tint_bias]
    }

    fn turn(&self) -> [f32; 4] {
        [self.a, self.b, self.c, self.d]
    }

    pub(super) fn valid(&self) -> bool {
        let place = [self.x, self.y, self.width, self.height];
        self.blur >= 0. && self.ramp().iter().chain(&self.turn()).chain(&place).all(|v| v.is_finite())
    }

    fn frame(&self) -> Option<Path> {
        let magnitude = (self.a * self.d - self.b * self.c).abs().sqrt();
        let grown = self.grown() / magnitude;
        let area = Rect::from_ltrb(-grown, -grown, self.width + grown, self.height + grown)?;
        PathBuilder::from_rect(area).transform(Transform::from_row(self.a, self.b, self.c, self.d, self.x, self.y))
    }

    fn grown(&self) -> f32 {
        self.radius.max(0.) + REACH * self.blur
    }

    pub(super) fn extent(&self, content: Option<Bounds<Pixels>>, clip: &Bounds<Pixels>, scale: f32) -> Option<(Bounds<Pixels>, f32)> {
        let mut area = content.map(|content| content.dilate(px(self.grown())));
        if self.tint_bias != 0. {
            let frame = self.frame()?.bounds();
            let frame = rect(frame.left(), frame.top(), frame.width(), frame.height());
            area = Some(area.map_or(frame, |area| area.union(&frame)));
        }
        let area = area?.intersect(&clip.dilate(px(self.radius.abs() + REACH * self.blur)));
        if clip.is_empty() || area.is_empty() || !(scale > 0. && scale.is_finite()) {
            return None;
        }
        let [l, t, r, b] = edges(&area);
        let [l, t] = [l, t].map(|v| (v * scale).floor() / scale);
        let [r, b] = [r, b].map(|v| (v * scale).ceil() / scale);
        let (w, h) = (r - l, b - t);
        let limits = [(MAX_AREA / (w * h)).sqrt(), MAX_SIDE / w.max(h), PIXELS_PER_SIGMA / self.blur];
        Some((rect(l, t, w, h), limits.into_iter().fold(scale, f32::min)))
    }

    pub(super) fn sign(&self, bounds: &Bounds<Pixels>, key: &mut Vec<u32>) {
        key.extend(self.ramp().map(f32::to_bits));
        key.push(self.tint);
        if self.tint_bias != 0. {
            let [left, top, ..] = edges(bounds);
            key.extend(self.turn().map(f32::to_bits));
            key.extend([self.x - left, self.y - top, self.width, self.height].map(grid));
        }
    }

    pub(super) fn draw(&self, map: &Pixmap, bounds: &Bounds<Pixels>, resolution: f32) -> Option<Arc<RenderImage>> {
        let (width, height) = (map.width() as usize, map.height() as usize);
        let mut cover: Vec<f32> = map.pixels().iter().map(|pixel| f32::from(pixel.alpha()) / 255.).collect();
        if self.radius > 0. {
            cover = dilated(&cover, width, self.radius * resolution, 0.);
        } else if self.radius < 0. {
            cover.iter_mut().for_each(|v| *v = 1. - *v);
            cover = dilated(&cover, width, -self.radius * resolution, 1.);
            cover.iter_mut().for_each(|v| *v = 1. - *v);
        }
        if self.blur > 0. {
            let kernel = kernel(self.blur * resolution);
            cover = smooth(&smooth(&cover, width, &kernel), height, &kernel);
        }
        let mut inside = None;
        if self.tint_bias != 0. {
            let [left, top, ..] = edges(bounds);
            let mut mask = Mask::new(map.width(), map.height())?;
            let view = Transform::from_row(resolution, 0., 0., resolution, -left * resolution, -top * resolution);
            mask.fill_path(&self.frame()?, FillRule::Winding, true, view);
            inside = Some(mask);
        }
        let [red, green, blue, _] = self.tint.to_be_bytes().map(f32::from);
        let mut pixels = Vec::with_capacity(cover.len() * 4);
        for (index, value) in cover.into_iter().enumerate() {
            let value = (value * self.gain + self.bias).clamp(0., 1.);
            let inside = inside.as_ref().map_or(0., |mask| f32::from(mask.data()[index]) / 255.);
            let alpha = (value * self.tint_gain + inside * self.tint_bias).clamp(0., 1.);
            pixels.extend([red, green, blue, 255.].map(|channel| (channel * alpha).round() as u8));
        }
        bitmap(map.width(), map.height(), pixels)
    }
}

fn dilated(cells: &[f32], width: usize, radius: f32, outside: f32) -> Vec<f32> {
    let radius = (radius * 64.).round() / 64.;
    let near = disk(cells, width, radius as usize, outside);
    let part = radius.fract();
    if part == 0. {
        return near;
    }
    let far = disk(cells, width, radius as usize + 1, outside);
    near.into_iter().zip(far).map(|(near, far)| near + (far - near) * part).collect()
}

fn disk(cells: &[f32], width: usize, radius: usize, outside: f32) -> Vec<f32> {
    let height = cells.len() / width;
    let mut out = cells.to_vec();
    let mut known = None;
    let mut across = Vec::new();
    for rise in 0..=radius {
        let half = (radius * radius - rise * rise).isqrt();
        if known != Some(half) {
            across = widest(cells, width, half, outside);
            known = Some(half);
        }
        for (row, line) in out.chunks_exact_mut(width).enumerate() {
            for from in [row.checked_sub(rise), Some(row + rise).filter(|row| *row < height)] {
                match from {
                    Some(from) => line.iter_mut().zip(&across[from * width..]).for_each(|(v, other)| *v = v.max(*other)),
                    None => line.iter_mut().for_each(|v| *v = v.max(outside)),
                }
            }
        }
    }
    out
}

fn widest(cells: &[f32], width: usize, half: usize, outside: f32) -> Vec<f32> {
    let size = 2 * half + 1;
    let mut out = Vec::with_capacity(cells.len());
    let mut line = vec![outside; width + 2 * half];
    for row in cells.chunks_exact(width) {
        line.fill(outside);
        line[half..half + width].copy_from_slice(row);
        let mut span = 1;
        while span * 2 <= size {
            for index in 0..line.len() - span {
                line[index] = line[index].max(line[index + span]);
            }
            span *= 2;
        }
        out.extend((0..width).map(|index| line[index].max(line[index + size - span])));
    }
    out
}

fn smooth(cells: &[f32], width: usize, kernel: &[f32]) -> Vec<f32> {
    let (height, reach) = (cells.len() / width, kernel.len() / 2);
    let mut out = vec![0.; cells.len()];
    for (y, row) in cells.chunks_exact(width).enumerate() {
        for x in 0..width {
            let first = x.saturating_sub(reach);
            let part = &row[first..(x + reach + 1).min(width)];
            out[x * height + y] = part.iter().zip(&kernel[first + reach - x..]).map(|(v, weight)| v * weight).sum();
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::super::{
        STAGE, Shape, begin, loom_blend, loom_clip_pop, loom_clip_push, loom_quad, reset,
        soft::{loom_silhouette_begin, loom_silhouette_end},
    };
    use super::*;
    use crate::desktop::media::tests::exclusive;

    const WHITE: u32 = 0xffffffff;

    struct Picture {
        area: [f32; 4],
        scale: f32,
        width: usize,
        pixels: Vec<[u8; 4]>,
    }

    impl Picture {
        fn at(&self, x: usize, y: usize) -> [u8; 4] {
            let [l, t, r, b] = self.area;
            let (px, py) = ((x as f32 + 0.5) / self.scale, (y as f32 + 0.5) / self.scale);
            if px < l || py < t || px > r || py > b {
                return [0; 4];
            }
            self.pixels[((py - t) * self.scale) as usize * self.width + ((px - l) * self.scale) as usize]
        }

        fn alpha(&self, x: usize, y: usize) -> u8 {
            self.at(x, y)[3]
        }
    }

    fn look(radius: f32, blur: f32) -> LoomSilhouette {
        LoomSilhouette { radius, blur, gain: 1., tint_gain: 1., tint: WHITE, a: 1., d: 1., width: 40., height: 40., ..Default::default() }
    }

    fn cut(look: LoomSilhouette, threshold: f32, softness: f32) -> LoomSilhouette {
        LoomSilhouette { gain: 1. / softness, bias: 0.5 - threshold / softness, ..look }
    }

    fn inverted(look: LoomSilhouette) -> LoomSilhouette {
        LoomSilhouette { tint_gain: -1., tint_bias: 1., ..look }
    }

    fn square(color: u32) {
        loom_quad(14., 14., 12., 12., 0., 0., 0., 0., color, 0., 0);
    }

    fn shown() -> Option<Picture> {
        STAGE.with_borrow(|s| {
            let Shape::Image(draw) = &s.frame.items.last()?.shape else { return None };
            let data = draw.data();
            Some(Picture {
                area: edges(&draw.bounds),
                scale: s.scale,
                width: data.size(0).width.0 as usize,
                pixels: data.as_bytes(0)?.as_chunks::<4>().0.to_vec(),
            })
        })
    }

    fn drawn(scale: f32, look: LoomSilhouette, art: impl FnOnce()) -> Option<Picture> {
        reset();
        begin(rect(0., 0., 40., 40.), scale);
        loom_silhouette_begin(look.radius.abs() + REACH * look.blur);
        art();
        let picture = if loom_silhouette_end(look) { shown() } else { None };
        reset();
        picture
    }

    #[test]
    fn an_outline_matches_the_pixels_of_core_image() {
        let _guard = exclusive();
        let native: [(usize, &[(usize, i32)], usize, i32); 2] = [
            (1, &[(14, 255), (12, 218), (12, 255)], 0, 1),
            (2, &[(27, 118), (25, 118), (24, 255), (23, 118), (23, 255), (22, 118)], 80, 118),
        ];
        for (scale, rows, outliers, most) in native {
            let picture = drawn(scale as f32, cut(look(3., 1.), 0.5, 0.05), || square(0x000000ff)).unwrap();
            let side = 40 * scale;
            let (mut wrong, mut largest) = (0, 0);
            for y in 0..side {
                for x in 0..side {
                    let (row, column) = (y.min(side - 1 - y), x.min(side - 1 - x));
                    let expected = match row.checked_sub(11 * scale) {
                        None => 0,
                        Some(row) => {
                            let (edge, alpha) = rows.get(row).copied().unwrap_or((11 * scale, 255));
                            if column < edge { 0 } else if column == edge { alpha } else { 255 }
                        }
                    };
                    let delta = (i32::from(picture.alpha(x, y)) - expected).abs();
                    largest = largest.max(delta);
                    wrong += usize::from(delta > 2);
                }
            }
            assert!(wrong <= outliers && largest <= most, "{scale}: {wrong} pixels, {largest}");
        }
    }

    #[test]
    fn a_positive_radius_grows_the_shape_in_its_color() {
        let _guard = exclusive();
        for scale in [1, 2] {
            let picture = drawn(scale as f32, LoomSilhouette { tint: 0xff8040ff, ..look(2., 0.) }, || square(0x000000ff)).unwrap();
            let row = 20 * scale;
            assert_eq!(picture.at(row, row), [0x40, 0x80, 0xff, 255]);
            assert_eq!(picture.alpha(12 * scale, row), 255);
            assert_eq!(picture.alpha(12 * scale - 1, row), 0);
            assert_eq!(picture.alpha(28 * scale - 1, row), 255);
            assert_eq!(picture.alpha(28 * scale, row), 0);
            assert_eq!(picture.alpha(12 * scale, 12 * scale), 0);
            assert_eq!(picture.alpha(20 * scale, 4 * scale), 0);
        }
    }

    #[test]
    fn a_negative_radius_shrinks_the_shape() {
        let _guard = exclusive();
        for scale in [1, 2] {
            let picture = drawn(scale as f32, look(-3., 0.), || square(0x000000ff)).unwrap();
            let row = 20 * scale;
            let edges = [17 * scale - 1, 17 * scale, 23 * scale - 1, 23 * scale].map(|x| picture.alpha(x, row));
            assert_eq!(edges, [0, 255, 255, 0]);
        }
        let picture = drawn(1., look(-6.5, 0.), || square(0x000000ff)).unwrap();
        assert!((0..40).all(|x| picture.alpha(x, 20) == 0));
    }

    #[test]
    fn a_part_of_a_pixel_grows_softly() {
        let _guard = exclusive();
        let picture = drawn(1., look(1.5, 0.), || square(0x000000ff)).unwrap();
        assert_eq!([11, 12, 13].map(|x| picture.alpha(x, 20)), [0, 128, 255]);
        let picture = drawn(1., look(-1.5, 0.), || square(0x000000ff)).unwrap();
        assert_eq!([14, 15, 16].map(|x| picture.alpha(x, 20)), [0, 128, 255]);
    }

    #[test]
    fn a_blur_softens_the_edge_after_the_radius() {
        let _guard = exclusive();
        let picture = drawn(1., look(2., 2.), || square(0x000000ff)).unwrap();
        let [far, outer, inner, middle] = [5, 11, 12, 20].map(|x| i32::from(picture.alpha(x, 20)));
        assert!(far <= 1, "{far}");
        assert!((95..=110).contains(&outer) && (145..=160).contains(&inner), "{outer} {inner}");
        assert!((outer + inner - 255).abs() <= 2, "{outer} {inner}");
        assert!(middle >= 253, "{middle}");
    }

    #[test]
    fn the_threshold_is_a_ramp_as_wide_as_its_softness() {
        let _guard = exclusive();
        let alpha = |color: u32, threshold: f32, softness: f32| {
            drawn(1., cut(look(0., 0.), threshold, softness), || square(color)).unwrap().alpha(20, 20)
        };
        assert_eq!(alpha(0x00000040, 0.5, 0.05), 0);
        assert_eq!(alpha(0x000000c0, 0.5, 0.05), 255);
        assert_eq!(alpha(0x00000080, 0.5, 0.4), 129);
        assert_eq!(alpha(0x00000080, 0.75, 0.4), 0);
        assert_eq!(alpha(0x000000cc, 0.75, 0.4), 159);
        assert_eq!(alpha(0x00000040, 0.5, 1.), 64);
        let plain = drawn(1., look(0., 0.), || square(0x00000040)).unwrap();
        assert_eq!(plain.at(20, 20), [64; 4]);
    }

    #[test]
    fn an_inverted_shape_covers_its_frame_and_the_reach_around_it() {
        let _guard = exclusive();
        let small = LoomSilhouette { x: 8., y: 8., width: 24., height: 24., tint: 0x000000ff, ..look(2., 0.) };
        let picture = drawn(1., inverted(small), || square(WHITE)).unwrap();
        assert_eq!([5, 6, 11, 12, 20, 28, 33, 34].map(|x| picture.alpha(x, 20)), [0, 255, 255, 0, 0, 255, 255, 0]);
        assert_eq!(picture.at(9, 9), [0, 0, 0, 255]);
        let faint = LoomSilhouette { tint_gain: -0.5, tint_bias: 0.5, ..small };
        assert_eq!(drawn(1., faint, || square(WHITE)).unwrap().alpha(9, 20), 128);
        let empty = drawn(1., inverted(small), || ()).unwrap();
        assert!((6..34).all(|x| empty.alpha(x, 20) == 255));
        assert!(drawn(1., small, || ()).is_none());
    }

    #[test]
    fn an_inverted_shape_turns_with_its_frame() {
        let _guard = exclusive();
        let half = std::f32::consts::FRAC_1_SQRT_2;
        let turned = LoomSilhouette { a: half, b: half, c: -half, d: half, x: 20., y: 4., width: 20., height: 20., ..look(0., 0.) };
        let picture = drawn(1., inverted(turned), || ()).unwrap();
        assert_eq!([(20, 18), (20, 6), (8, 18), (32, 18)].map(|(x, y)| picture.alpha(x, y)), [255; 4]);
        assert_eq!([(8, 6), (32, 6), (8, 30), (32, 30)].map(|(x, y)| picture.alpha(x, y)), [0; 4]);
    }

    #[test]
    fn a_clip_around_the_view_is_not_an_edge_of_the_shape() {
        let _guard = exclusive();
        reset();
        begin(rect(0., 0., 40., 40.), 1.);
        loom_clip_push(0., 0., 20., 40.);
        loom_silhouette_begin(3.);
        square(WHITE);
        assert!(loom_silhouette_end(look(-3., 0.)));
        assert_eq!([16, 17, 19].map(|x| shown().unwrap().alpha(x, 20)), [0, 255, 255]);
        STAGE.with_borrow(|s| {
            assert_eq!(s.frame.items.last().unwrap().clip, rect(0., 0., 20., 40.));
            assert_eq!(s.clips.len(), 2);
        });
        loom_clip_pop();
        reset();
    }

    #[test]
    fn artwork_that_has_no_shape_is_left_out() {
        let _guard = exclusive();
        assert!(!loom_silhouette_end(look(2., 0.)));
        assert!(drawn(1., look(f32::NAN, 0.), || square(WHITE)).is_none());
        reset();
        begin(rect(0., 0., 40., 40.), 1.);
        square(WHITE);
        loom_silhouette_begin(2.);
        loom_blend(1, false);
        square(WHITE);
        assert!(!loom_silhouette_end(look(2., 0.)));
        assert_eq!(STAGE.with_borrow(|s| s.frame.items.len()), 1);
        reset();
    }

    #[test]
    fn equal_shapes_share_a_picture() {
        let _guard = exclusive();
        reset();
        begin(rect(0., 0., 40., 40.), 1.);
        let mut pictures = Vec::new();
        for (x, radius) in [(0., 2.), (20., 2.), (20., 1.)] {
            loom_silhouette_begin(radius);
            loom_quad(x + 5., 5., 10., 10., 0., 0., 0., 0., WHITE, 0., 0);
            assert!(loom_silhouette_end(look(radius, 0.)));
            STAGE.with_borrow(|s| {
                let Shape::Image(draw) = &s.frame.items.last().unwrap().shape else { panic!() };
                pictures.push(draw.data());
            });
        }
        assert!(Arc::ptr_eq(&pictures[0], &pictures[1]));
        assert!(!Arc::ptr_eq(&pictures[1], &pictures[2]));
        reset();
    }
}
