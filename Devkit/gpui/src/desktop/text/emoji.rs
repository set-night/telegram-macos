use gpui::{
    BgraImage, Bounds, Corners, FontId, GlyphId, ImageFrame, Pixels, PlatformTextSystem, RenderGlyphParams, RenderImage, Window, point, px, size,
};
use std::{cell::RefCell, collections::HashMap, rc::Rc, sync::Arc, time::Duration};

const DETAIL: f32 = 2.;
const STEPS: f32 = 256.;
const MAX_SOURCES: usize = 256;
const MAX_SIDE: i32 = 4096;

type Turn = [f32; 4];

#[derive(Clone, PartialEq, Eq, Hash)]
struct Glyph {
    font: FontId,
    id: GlyphId,
    side: u32,
    scale: u32,
}

struct Bitmap {
    at: [f32; 2],
    size: [usize; 2],
    bgra: Vec<u8>,
}

struct Held {
    image: Option<(Arc<RenderImage>, [f32; 2], [f32; 2])>,
    painted: bool,
}

#[derive(Default)]
struct Emoji {
    system: Option<Arc<dyn PlatformTextSystem>>,
    sources: HashMap<Glyph, Option<Rc<Bitmap>>>,
    turned: HashMap<(Glyph, [i32; 4], u8), Held>,
}

thread_local! {
    static EMOJI: RefCell<Emoji> = RefCell::default();
}

pub fn install(system: Arc<dyn PlatformTextSystem>) {
    EMOJI.set(Emoji { system: Some(system), ..Emoji::default() });
}

pub fn sweep() -> Vec<Arc<RenderImage>> {
    EMOJI.with_borrow_mut(|e| e.turned.extract_if(|_, h| !std::mem::take(&mut h.painted)).filter_map(|(_, h)| Some(h.image?.0)).collect())
}

fn raster(system: &dyn PlatformTextSystem, glyph: &Glyph) -> gpui::Result<Option<Bitmap>> {
    let params = RenderGlyphParams {
        font_id: glyph.font,
        glyph_id: glyph.id,
        font_size: px(f32::from_bits(glyph.side)),
        subpixel_variant: point(0, 0),
        scale_factor: f32::from_bits(glyph.scale) * DETAIL,
        is_emoji: true,
        subpixel_rendering: false,
        dilation: 0,
    };
    let bounds = system.glyph_raster_bounds(&params)?;
    if ![bounds.size.width.0, bounds.size.height.0].iter().all(|side| (1..=MAX_SIDE).contains(side)) {
        return Ok(None);
    }
    let (size, bgra) = system.rasterize_glyph(&params, bounds)?;
    let size = [size.width.0 as usize, size.height.0 as usize];
    Ok((bgra.len() == size[0] * size[1] * 4).then(|| Bitmap { at: [bounds.origin.x.0 as f32, bounds.origin.y.0 as f32], size, bgra }))
}

fn turned(source: &Bitmap, detail: f32, [a, b, c, d]: Turn, opacity: f32) -> Option<Bitmap> {
    let area = a * d - b * c;
    if area.abs() < 0.01 {
        return None;
    }
    let far = [0, 1].map(|i| source.at[i] + source.size[i] as f32);
    let corners = [source.at, [far[0], source.at[1]], [source.at[0], far[1]], far].map(|[x, y]| [(a * x + c * y) / detail, (b * x + d * y) / detail]);
    let low = [0, 1].map(|i| corners.iter().fold(f32::INFINITY, |v, p| v.min(p[i])).floor());
    let high = [0, 1].map(|i| corners.iter().fold(f32::NEG_INFINITY, |v, p| v.max(p[i])).ceil());
    let size = [0, 1].map(|i| (high[i] - low[i]) as usize);
    let texel = |x: isize, y: isize| -> [f32; 4] {
        if x < 0 || y < 0 || x as usize >= source.size[0] || y as usize >= source.size[1] {
            return [0.; 4];
        }
        let at = (y as usize * source.size[0] + x as usize) * 4;
        let alpha = f32::from(source.bgra[at + 3]) / 255.;
        [0, 1, 2, 3].map(|i| if i == 3 { alpha * 255. } else { f32::from(source.bgra[at + i]) * alpha })
    };
    let mut bgra = Vec::with_capacity(size[0] * size[1] * 4);
    for row in 0..size[1] {
        for column in 0..size[0] {
            let [x, y] = [low[0] + column as f32 + 0.5, low[1] + row as f32 + 0.5];
            let u = (d * x - c * y) / area * detail - source.at[0] - 0.5;
            let v = (a * y - b * x) / area * detail - source.at[1] - 0.5;
            let (left, top) = (u.floor(), v.floor());
            let (s, t) = (u - left, v - top);
            let (left, top) = (left as isize, top as isize);
            let near = [texel(left, top), texel(left + 1, top), texel(left, top + 1), texel(left + 1, top + 1)];
            let weights = [(1. - s) * (1. - t), s * (1. - t), (1. - s) * t, s * t];
            bgra.extend([0, 1, 2, 3].map(|i| ((0..4).map(|n| near[n][i] * weights[n]).sum::<f32>() * opacity).round() as u8));
        }
    }
    Some(Bitmap { at: low, size, bgra })
}

pub fn paint(font: FontId, id: GlyphId, side: Pixels, pen: [f32; 2], turn: Turn, opacity: f32, window: &mut Window) -> gpui::Result<()> {
    let zoom = (turn[0] * turn[3] - turn[1] * turn[2]).abs().sqrt();
    if opacity <= 0. || !zoom.is_finite() || zoom <= 0.001 {
        return Ok(());
    }
    let scale = window.scale_factor();
    let glyph = Glyph { font, id, side: f32::from(side).to_bits(), scale: (scale * zoom).to_bits() };
    let steps = turn.map(|v| (v / zoom * STEPS).round() as i32);
    let opacity = (opacity.min(1.) * 255.).round() as u8;
    let shown = EMOJI.with_borrow_mut(|e| -> gpui::Result<_> {
        let key = (glyph, steps, opacity);
        if let Some(held) = e.turned.get_mut(&key) {
            held.painted = true;
            return Ok(held.image.clone());
        }
        let Some(system) = &e.system else { return Ok(None) };
        let source = match e.sources.get(&key.0) {
            Some(source) => source.clone(),
            None => {
                let source = raster(system.as_ref(), &key.0)?.map(Rc::new);
                if e.sources.len() >= MAX_SOURCES {
                    e.sources.clear();
                }
                e.sources.insert(key.0.clone(), source.clone());
                source
            }
        };
        let image = match source.and_then(|source| turned(&source, DETAIL, steps.map(|v| v as f32 / STEPS), f32::from(opacity) / 255.)) {
            Some(Bitmap { at, size, bgra }) => {
                let image = BgraImage::from_premultiplied_bgra(size[0] as u32, size[1] as u32, bgra)?;
                let image = Arc::new(RenderImage::from_frames([ImageFrame { image, delay: Duration::ZERO }]));
                Some((image, at, size.map(|side| side as f32)))
            }
            None => None,
        };
        e.turned.insert(key, Held { image: image.clone(), painted: true });
        Ok(image)
    })?;
    let Some((image, at, extent)) = shown else { return Ok(()) };
    let origin = [0, 1].map(|i| px(((pen[i] * scale).round() + at[i]) / scale));
    let bounds = Bounds::new(point(origin[0], origin[1]), size(px(extent[0] / scale), px(extent[1] / scale)));
    window.paint_image(bounds, bounds, Corners::default(), image, 0, false)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn two() -> Bitmap {
        Bitmap { at: [0., 0.], size: [2, 1], bgra: vec![200, 0, 0, 255, 0, 100, 0, 128] }
    }

    #[test]
    fn a_quarter_turn_moves_every_pixel() {
        let turned = turned(&two(), 1., [0., 1., -1., 0.], 1.).unwrap();
        assert_eq!((turned.at, turned.size), ([-1., 0.], [1, 2]));
        assert_eq!(turned.bgra, [200, 0, 0, 255, 0, 50, 0, 128]);
    }

    #[test]
    fn a_mirrored_and_faded_glyph_keeps_its_colors() {
        let turned = turned(&two(), 1., [-1., 0., 0., 1.], 0.5).unwrap();
        assert_eq!((turned.at, turned.size), ([-2., 0.], [2, 1]));
        assert_eq!(turned.bgra, [0, 25, 0, 64, 100, 0, 0, 128]);
    }

    #[test]
    fn a_flat_matrix_draws_nothing() {
        assert!(turned(&two(), 1., [1., 0., 0., 0.], 1.).is_none());
    }
}

#[cfg(all(test, feature = "capture"))]
mod painted_tests {
    use super::super::{loom_text_begin, loom_text_end, loom_text_free, loom_text_line, loom_text_span, turned::paint_cluster};
    use super::*;
    use gpui::{AppContext, Context, HeadlessAppContext, IntoElement, Render, Styled, canvas};

    const SIDE: usize = 80;

    struct Label([f32; 4], f32);

    impl Render for Label {
        fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
            let Label([a, b, c, d], opacity) = *self;
            let paint = move |_, _, window: &mut Window, cx: &mut gpui::App| {
                super::super::install(window.text_system().clone());
                loom_text_begin();
                loom_text_span(c"👍".into(), c".SystemUIFont".into(), 30., 400., 0, 0xff, 0., 0.);
                loom_text_line(0, u32::MAX, false, 0, 0);
                let id = loom_text_end();
                paint_cluster(id, 0, 0, &[a, b, c, d, 40., 40.], opacity, None, window, cx);
                loom_text_free(id);
            };
            canvas(|_, _, _| {}, paint).size_full()
        }
    }

    fn pixels(turn: [f32; 4], opacity: f32) -> (usize, Vec<u8>) {
        let system = gpui_platform::current_text_system();
        install(system.clone());
        let mut cx = HeadlessAppContext::with_platform(system, Arc::new(()), gpui_platform::current_headless_renderer);
        let window = cx.open_window(size(px(SIDE as f32), px(SIDE as f32)), |_, cx| cx.new(|_| Label(turn, opacity))).unwrap();
        cx.update_window(window.into(), |_, window, cx| window.draw(cx).clear(cx)).unwrap();
        let shot = cx.capture_screenshot(window.into()).unwrap();
        (shot.size().width.0 as usize, shot.into_bytes())
    }

    #[test]
    fn an_emoji_turns_with_its_path() {
        let ((side, still), (_, turned), (_, hidden)) = (pixels([1., 0., 0., 1.], 1.), pixels([0., 1., -1., 0.], 1.), pixels([1., 0., 0., 1.], 0.));
        assert_eq!(still.len(), side * side * 4);
        assert_ne!(still, hidden);
        assert_ne!(still, turned);
        for y in 0..side {
            for x in 0..side {
                let (from, to) = ((y * side + x) * 4, (x * side + side - 1 - y) * 4);
                let far = (0..4).map(|i| still[from + i].abs_diff(turned[to + i])).max();
                assert!(far <= Some(2), "{x} {y}: {:?} {:?}", &still[from..from + 4], &turned[to..to + 4]);
            }
        }
    }
}
