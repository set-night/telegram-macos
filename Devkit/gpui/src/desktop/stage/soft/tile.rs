use super::super::{Shape, Stage, corners, rect, stage};
use super::{Capture, Group, Part, begin_layer};
use crate::desktop::{
    blend::{Blend, Pattern},
    glass::loom_glass_supported,
};
use gpui::{Bounds, EffectContents, EffectFormat, EffectImage, EffectTexture, Pixels};
use safer_ffi::prelude::*;
use std::{collections::HashMap, rc::Rc};

const MAX_SIDE: f32 = 4096.;
const MAX_AREA: f32 = 8_388_608.;
const MAX_COLUMNS: u32 = 256;

struct Held {
    picture: Rc<EffectImage>,
    painted: bool,
}

#[derive(Default)]
pub(super) struct Tiles(HashMap<Vec<u32>, Held>);

impl Tiles {
    pub(super) fn sweep(&mut self) {
        self.0.retain(|_, held| std::mem::take(&mut held.painted));
    }
}

fn picture(s: &mut Stage, start: usize, tile: Bounds<Pixels>) -> Option<Rc<EffectImage>> {
    let mut group = Group::gather(s.frame.items.get(start..)?, start, &s.frame.stops, &s.layers.drawn)?;
    if group.parts.is_empty() || !group.parts.iter().all(|(_, part)| matches!(part, Part::Quad(..) | Part::Path(..))) {
        return None;
    }
    let sides = [tile.size.width, tile.size.height].map(f32::from);
    let resolution = s.scale.min(MAX_SIDE / sides[0].max(sides[1])).min((MAX_AREA / (sides[0] * sides[1])).sqrt());
    let [width, height] = sides.map(|side| ((side * resolution).round().max(1.) - 0.01) / resolution);
    group.bounds = rect(0., 0., width, height);
    let key = group.key(resolution, 0., &s.layers.drawn);
    if let Some(held) = s.layers.tiles.0.get_mut(&key) {
        held.painted = true;
        return Some(Rc::clone(&held.picture));
    }
    let map = group.draw(resolution, &s.layers.drawn, &mut s.layers.sources)?;
    let texture = EffectTexture { size: [map.width(), map.height()], format: EffectFormat::Rgba8Unorm, mip_levels: 1 };
    let picture = Rc::new(EffectImage { texture, contents: EffectContents::Pixels(map.take()) });
    s.layers.tiles.0.insert(key, Held { picture: Rc::clone(&picture), painted: true });
    Some(picture)
}

#[ffi_export]
pub fn loom_tile_begin(w: f32, h: f32) -> bool {
    let tile = rect(0., 0., w, h);
    if tile.is_empty() || !loom_glass_supported() {
        return false;
    }
    begin_layer(true);
    stage(|s| s.clips.push(tile));
    true
}

#[ffi_export]
pub fn loom_tile_end(
    mode: u32,
    linear: bool,
    x: f32,
    y: f32,
    w: f32,
    h: f32,
    tx: f32,
    ty: f32,
    tw: f32,
    th: f32,
    columns: u32,
    a: f32,
    b: f32,
    c: f32,
    d: f32,
    opacity: f32,
) -> bool {
    stage(|s| {
        if !matches!(s.layers.open.last(), Some(Capture { outer: Some(_), .. })) {
            return false;
        }
        let Some(Capture { start, outer: Some(outer) }) = s.layers.open.pop() else { return false };
        let drawn = std::mem::replace(&mut s.clips, outer).first().copied();
        let picture = drawn.and_then(|tile| picture(s, start, tile));
        s.frame.items.truncate(start);
        s.layers.drawn.retain(|drawn| drawn.item < start);
        let (Some(picture), Some(blend), true) = (picture, Blend::new(mode, linear), tw > 0. && th > 0.) else { return false };
        let bounds = rect(x, y, w, h);
        let pattern = Pattern {
            blend,
            bounds,
            radii: corners(a, b, c, d),
            tile: rect(tx, ty, tw, th),
            columns: columns.clamp(1, MAX_COLUMNS),
            opacity: if opacity.is_finite() { opacity.clamp(0., 1.) } else { 0. },
            picture,
        };
        s.push(Some(bounds), Shape::Pattern(Box::new(pattern)));
        true
    })
}

#[cfg(test)]
mod tests {
    use super::super::super::{STAGE, begin, loom_blend, loom_clip_push, loom_path_begin, loom_path_close, loom_path_fill, loom_path_line, loom_path_move, loom_quad, reset};
    use super::*;
    use crate::desktop::media::tests::exclusive;

    fn start(scale: f32) {
        begin(rect(0., 0., 400., 400.), scale);
    }

    fn shape([l, t, r, b]: [f32; 4], color: u32) {
        loom_path_begin();
        loom_path_move(l, t);
        for (x, y) in [(r, t), (r, b), (l, b)] {
            loom_path_line(x, y);
        }
        loom_path_close();
        loom_path_fill(color, false);
    }

    fn end() -> bool {
        loom_tile_end(8, false, 10., 20., 100., 50., -5., -7., 30., 60., 3, 1., 2., 3., 4., 0.5)
    }

    fn patterns() -> Vec<Rc<EffectImage>> {
        STAGE.with_borrow(|s| s.frame.items.iter().filter_map(|item| if let Shape::Pattern(pattern) = &item.shape { Some(Rc::clone(&pattern.picture)) } else { None }).collect())
    }

    fn count() -> usize {
        STAGE.with_borrow(|s| s.frame.items.len())
    }

    fn held() -> usize {
        STAGE.with_borrow(|s| s.layers.tiles.0.len())
    }

    fn pixel(picture: &EffectImage, x: u32, y: u32) -> [u8; 4] {
        let EffectContents::Pixels(pixels) = &picture.contents else { panic!() };
        pixels.as_chunks::<4>().0[(y * picture.texture.size[0] + x) as usize]
    }

    #[test]
    fn a_drawing_becomes_one_flat_tile_wherever_the_view_is() {
        let _guard = exclusive();
        reset();
        start(2.);
        loom_quad(0., 0., 4., 4., 0., 0., 0., 0., 0xffffffff, 0., 0);
        loom_clip_push(10., 20., 100., 50.);
        assert!(loom_tile_begin(20., 10.));
        shape([0., 0., 20., 10.], 0xff0000ff);
        shape([10., 0., 40., 5.], 0x00ff0080);
        assert!(end());
        assert_eq!(count(), 2);
        let picture = patterns().pop().unwrap();
        assert_eq!(picture.texture.size, [40, 20]);
        assert_eq!([(2, 2), (2, 18), (30, 18)].map(|(x, y)| pixel(&picture, x, y)), [[255, 0, 0, 255]; 3]);
        let [r, g, b, a] = pixel(&picture, 30, 2);
        assert!(r.abs_diff(127) < 3 && g.abs_diff(128) < 3 && b == 0 && a == 255, "{r} {g} {b} {a}");
        STAGE.with_borrow(|s| {
            let item = s.frame.items.last().unwrap();
            let Shape::Pattern(pattern) = &item.shape else { panic!() };
            assert_eq!(item.clip, rect(10., 20., 100., 50.));
            assert_eq!((pattern.bounds, pattern.tile), (rect(10., 20., 100., 50.), rect(-5., -7., 30., 60.)));
            assert_eq!((pattern.radii, pattern.columns, pattern.opacity), (corners(1., 2., 3., 4.), 3, 0.5));
        });
        reset();
    }

    #[test]
    fn an_equal_drawing_is_not_drawn_again_until_a_frame_without_it() {
        let _guard = exclusive();
        reset();
        let frame = |scale: f32, color: u32| {
            start(scale);
            assert!(loom_tile_begin(20., 10.));
            shape([0., 0., 5., 5.], color);
            assert!(end());
            patterns().pop().unwrap()
        };
        let sweep = || stage(|s| s.layers.sweep(|_| {}));
        let first = frame(1., 0x000000ff);
        sweep();
        assert!(Rc::ptr_eq(&first, &frame(1., 0x000000ff)));
        assert!(!Rc::ptr_eq(&first, &frame(2., 0x000000ff)));
        assert!(!Rc::ptr_eq(&first, &frame(1., 0x202020ff)));
        assert_eq!(held(), 3);
        sweep();
        frame(1., 0x202020ff);
        sweep();
        assert_eq!(held(), 1);
        start(1.);
        sweep();
        assert_eq!(held(), 0);
        reset();
    }

    #[test]
    fn a_tile_has_whole_pixels_and_a_largest_size() {
        let _guard = exclusive();
        reset();
        let size = |scale: f32, w: f32, h: f32| {
            start(scale);
            assert!(loom_tile_begin(w, h));
            shape([0., 0., w, h], 0x000000ff);
            assert!(end());
            patterns().pop().unwrap().texture.size
        };
        assert_eq!(size(1.25, 313.6, 500.), [392, 625]);
        assert_eq!(size(2., 0.1, 7.), [1, 14]);
        assert_eq!(size(2., 8192., 8.), [4096, 4]);
        let [w, h] = size(2., 3000., 3000.);
        assert!(w == h && w * h <= 8_388_608 && w > 2890, "{w} {h}");
        reset();
    }

    #[test]
    fn what_cannot_be_a_tile_leaves_nothing_behind() {
        let _guard = exclusive();
        reset();
        start(1.);
        for (w, h) in [(0., 5.), (5., -1.), (f32::NAN, 5.)] {
            assert!(!loom_tile_begin(w, h));
        }
        assert!(!end());
        assert!(loom_tile_begin(20., 10.));
        assert!(!end());
        assert!(loom_tile_begin(20., 10.));
        shape([30., 0., 40., 5.], 0x000000ff);
        loom_blend(1, false);
        loom_quad(0., 0., 5., 5., 0., 0., 0., 0., 0x000000ff, 0., 0);
        assert!(!end());
        assert!(loom_tile_begin(20., 10.));
        shape([0., 0., 5., 5.], 0x000000ff);
        assert!(!loom_tile_end(0, false, 0., 0., 9., 9., 0., 0., 9., 9., 1, 0., 0., 0., 0., 1.));
        assert_eq!(count(), 0);
        STAGE.with_borrow(|s| assert_eq!((s.clips.len(), s.layers.open.len(), s.layers.drawn.len()), (1, 0, 0)));
        reset();
    }

    #[cfg(feature = "capture")]
    #[test]
    fn a_vector_tile_is_mixed_like_a_picture_and_like_a_color() {
        use crate::desktop::blend::capture::{near, quad, shot};
        let shot = shot("tile", 64., || {
            quad(0., 0., 64., 0x3366ccff);
            loom_quad(0., 32., 64., 32., 0., 0., 0., 0., 0xe0a040ff, 0., 0);
            assert!(loom_tile_begin(8., 8.));
            shape([0., 0., 4., 8.], 0xff0000ff);
            shape([0., 0., 4., 8.], 0x2060c0ff);
            assert!(loom_tile_end(8, false, 0., 0., 64., 64., 8., 16., 16., 40., 2, 0., 0., 0., 0., 1.));
        });
        let all = [
            (11., 40., 0xcc9158),
            (27., 40., 0xcc9158),
            (20., 40., 0xe0a040),
            (43., 40., 0xe0a040),
            (4., 40., 0xe0a040),
            (11., 60., 0xe0a040),
            (11., 8., 0x3366cc),
        ]
        .map(|(x, y, color)| near(&shot, x, y, color, 3));
        assert_eq!(all, [const { Ok(()) }; 7]);
    }
}
