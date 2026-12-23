use super::{Block, Line, finite};
use gpui::{
    App, Bounds, FontId, GlyphId, Hsla, Pixels, RenderGlyphParams, SharedString,
    TransformationMatrix, Window, WindowTextSystem, point, px, size,
};
use safer_ffi::prelude::*;
use std::{
    cell::RefCell,
    collections::{BTreeMap, HashMap},
    fmt::Write,
    rc::{Rc, Weak},
};

const EMOJI_MIDDLE: f32 = 0.35;
const MAX_LAID: usize = 256;
const MAX_MASKS: usize = 4096;
const DETAIL: f32 = 2.;

pub type Matrix = [f32; 6];

#[derive(PartialEq, Eq, Hash)]
struct Key {
    font: FontId,
    glyph: GlyphId,
    side: u32,
    scale: u32,
    light: bool,
}

struct Mask {
    name: SharedString,
    svg: String,
    at: [f32; 2],
    size: [f32; 2],
}

#[derive(Default)]
struct Masks {
    known: HashMap<Key, Option<Rc<Mask>>>,
    made: u64,
}

thread_local! {
    static MASKS: RefCell<Masks> = RefCell::default();
}

struct Cluster {
    start: usize,
    x: f32,
    width: f32,
    glyphs: Vec<(usize, usize, usize, f32)>,
}

type Laid = (Weak<Line>, Rc<Vec<Cluster>>);

thread_local! {
    static LAID: RefCell<HashMap<(u32, u32), Laid>> = RefCell::default();
}

#[derive_ReprC]
#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct LoomTurnedCluster {
    pub start: u32,
    pub x: f32,
    pub width: f32,
}

fn lay(line: &Line) -> Vec<Cluster> {
    let mut clusters = Vec::<Cluster>::new();
    for (si, s) in line.segments.iter().enumerate() {
        let first = clusters.len();
        match &s.layout {
            None => clusters.push(Cluster { start: s.start, x: s.x, width: 0., glyphs: vec![] }),
            Some(layout) => {
                let kern = s.styles[0].1.kern;
                let runs = layout.runs.iter().enumerate();
                let glyphs = runs.flat_map(|(ri, r)| r.glyphs.iter().enumerate().map(move |(gi, g)| (ri, gi, g)));
                for (painted, (ri, gi, glyph)) in glyphs.enumerate() {
                    let x = s.x + f32::from(glyph.position.x) + kern * painted as f32;
                    let start = s.start + glyph.index;
                    match clusters[first..].last_mut().filter(|c| c.start == start) {
                        Some(cluster) => {
                            cluster.x = cluster.x.min(x);
                            cluster.glyphs.push((si, ri, gi, x));
                        }
                        None => clusters.push(Cluster { start, x, width: 0., glyphs: vec![(si, ri, gi, x)] }),
                    }
                }
            }
        }
        let mut end = s.x + s.width;
        for cluster in clusters[first..].iter_mut().rev() {
            cluster.width = (end - cluster.x).max(0.);
            end = cluster.x;
        }
    }
    clusters
}

fn laid(id: u32, index: u32) -> Option<(Rc<Block>, Rc<Vec<Cluster>>)> {
    let block = super::block(id)?;
    let line = block.lines.get(index as usize)?;
    let known = LAID.with_borrow(|l| l.get(&(id, index)).cloned());
    if let Some((_, clusters)) = known.filter(|(of, _)| of.upgrade().is_some_and(|of| Rc::ptr_eq(&of, line))) {
        return Some((block, clusters));
    }
    let clusters = Rc::new(lay(line));
    LAID.with_borrow_mut(|l| {
        if l.len() >= MAX_LAID {
            l.retain(|_, (of, _)| of.strong_count() > 0);
        }
        l.insert((id, index), (Rc::downgrade(line), clusters.clone()));
    });
    Some((block, clusters))
}

#[ffi_export]
pub fn loom_text_turned_clusters(id: u32, line: u32) -> u32 {
    laid(id, line).map_or(0, |(_, clusters)| clusters.len() as u32)
}

#[ffi_export]
pub fn loom_text_turned_cluster(id: u32, line: u32, index: u32) -> LoomTurnedCluster {
    laid(id, line)
        .and_then(|(_, clusters)| clusters.get(index as usize).map(|c| LoomTurnedCluster { start: c.start as u32, x: c.x, width: c.width }))
        .unwrap_or_default()
}

pub fn matrix(parts: [f32; 6]) -> Matrix {
    parts.map(finite)
}

pub fn paint_cluster(id: u32, line: u32, index: u32, matrix: &Matrix, opacity: f32, ink: Option<Hsla>, window: &mut Window, cx: &App) {
    let Some((block, clusters)) = laid(id, line) else { return };
    let (Some(line), Some(cluster)) = (block.lines.get(line as usize), clusters.get(index as usize)) else { return };
    let centre = cluster.x + cluster.width / 2.;
    for &(segment, run, glyph, x) in &cluster.glyphs {
        let s = &line.segments[segment];
        let Some(run) = s.layout.as_ref().and_then(|l| l.runs.get(run)) else { continue };
        let Some(glyph) = run.glyphs.iter().nth(glyph) else { continue };
        let style = s.style(glyph.index);
        let color = ink.unwrap_or(style.color).opacity(opacity);
        let (side, at) = (px(style.size), [x - centre, f32::from(glyph.position.y)]);
        let result = if !glyph.is_emoji {
            paint(run.font_id, glyph.id, side, at, matrix, color, window, cx)
        } else if color.a > 0. {
            let half = [cluster.width / 2., -style.size * EMOJI_MIDDLE];
            let middle = apply(matrix, at[0] + half[0], at[1] + half[1]);
            let zoom = (matrix[0] * matrix[3] - matrix[1] * matrix[2]).abs().sqrt();
            let origin = point(px(middle[0] - half[0] * zoom), px(middle[1] - half[1] * zoom));
            window.paint_emoji(origin, run.font_id, glyph.id, side * zoom)
        } else {
            Ok(())
        };
        if let Err(e) = result {
            eprintln!("Loom text: {e}");
        }
    }
}

fn apply(m: &Matrix, x: f32, y: f32) -> [f32; 2] {
    [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]]
}

fn even(side: usize) -> usize {
    side + side % 2
}

fn drawing(coverage: &[u8], width: usize) -> String {
    let mut levels = BTreeMap::<u8, String>::new();
    for (y, row) in coverage.chunks_exact(width).enumerate() {
        let mut x = 0;
        for run in row.chunk_by(|a, b| a == b) {
            if run[0] > 0 {
                let length = run.len();
                let _ = write!(levels.entry(run[0]).or_default(), "M{x} {y}h{length}v1h-{length}z");
            }
            x += run.len();
        }
    }
    let height = even(coverage.len() / width);
    let mut svg = format!("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{}\" height=\"{height}\">", even(width));
    for (level, path) in levels {
        let _ = write!(svg, "<path fill-opacity=\"{:.4}\" d=\"{path}\"/>", f32::from(level) / 255.);
    }
    svg + "</svg>"
}

fn mask(system: &WindowTextSystem, font_id: FontId, glyph_id: GlyphId, side: Pixels, scale: f32, color: Hsla) -> Option<Rc<Mask>> {
    let key = Key { font: font_id, glyph: glyph_id, side: f32::from(side).to_bits(), scale: scale.to_bits(), light: color.l > 0.5 };
    if let Some(known) = MASKS.with_borrow(|m| m.known.get(&key).cloned()) {
        return known;
    }
    let params = RenderGlyphParams {
        font_id,
        glyph_id,
        font_size: side,
        subpixel_variant: point(0, 0),
        scale_factor: scale * DETAIL,
        is_emoji: false,
        subpixel_rendering: false,
        dilation: 0,
    };
    let drawn = system.glyph_coverage(&params, color).ok().and_then(|(bounds, coverage)| {
        let [width, height] = [bounds.size.width.0, bounds.size.height.0].map(|side| side.max(0) as usize);
        (width > 0 && height > 0 && coverage.len() == width * height).then(|| Mask {
            name: SharedString::default(),
            svg: drawing(&coverage, width),
            at: [bounds.origin.x.0 as f32 / DETAIL, bounds.origin.y.0 as f32 / DETAIL],
            size: [even(width) as f32 / DETAIL, even(height) as f32 / DETAIL],
        })
    });
    MASKS.with_borrow_mut(|m| {
        if m.known.len() >= MAX_MASKS {
            m.known.clear();
        }
        m.made += 1;
        let made = drawn.map(|mask| Rc::new(Mask { name: format!("loom-turned-glyph-{}", m.made).into(), ..mask }));
        m.known.insert(key, made.clone());
        made
    })
}

fn placement(m: &Matrix, zoom: f32, scale: f32, glyph: [f32; 2], at: [f32; 2], size: [f32; 2]) -> ([f32; 2], TransformationMatrix) {
    let turn = [m[0], m[1], m[2], m[3]].map(|v| v / zoom);
    let turned = |x: f32, y: f32| [turn[0] * x + turn[2] * y + m[4] * scale, turn[1] * x + turn[3] * y + m[5] * scale];
    let corner = [0, 1].map(|axis| glyph[axis] * scale * zoom + at[axis]);
    let centre = turned(corner[0] + size[0] / 2., corner[1] + size[1] / 2.);
    let origin = [0, 1].map(|axis| (centre[axis] - size[axis] / 2.).round());
    let matrix = TransformationMatrix {
        rotation_scale: [[turn[0], turn[2]], [turn[1], turn[3]]],
        translation: turned(corner[0] - origin[0], corner[1] - origin[1]),
    };
    (origin, matrix)
}

fn paint(font_id: FontId, glyph_id: GlyphId, side: Pixels, glyph: [f32; 2], m: &Matrix, color: Hsla, window: &mut Window, cx: &App) -> gpui::Result<()> {
    let zoom = (m[0] * m[3] - m[1] * m[2]).abs().sqrt();
    if color.a <= 0. || !zoom.is_finite() || zoom <= 0.001 {
        return Ok(());
    }
    let scale = window.scale_factor();
    let system = window.text_system().clone();
    let Some(mask) = mask(&system, font_id, glyph_id, side, scale * zoom, color) else { return Ok(()) };
    let (origin, matrix) = placement(m, zoom, scale, glyph, mask.at, mask.size);
    let bounds = Bounds::new(
        point(px(origin[0] / scale), px(origin[1] / scale)),
        size(px(mask.size[0] / scale), px(mask.size[1] / scale)),
    );
    window.paint_svg(bounds, mask.name.clone(), Some(mask.svg.as_bytes()), matrix, color, cx)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_drawing_keeps_the_coverage_of_every_pixel() {
        let svg = drawing(&[0, 255, 255, 51, 0, 0], 3);
        assert!(svg.contains("width=\"4\" height=\"2\""), "{svg}");
        assert!(svg.contains("<path fill-opacity=\"0.2000\" d=\"M0 1h1v1h-1z\"/>"), "{svg}");
        assert!(svg.contains("<path fill-opacity=\"1.0000\" d=\"M1 0h2v1h-2z\"/>"), "{svg}");
    }

    #[test]
    fn a_turned_glyph_lands_where_its_matrix_puts_it() {
        let quarter = [0., 1., -1., 0., 50., 20.];
        let (origin, matrix) = placement(&quarter, 1., 2., [3., 0.], [1., -10.], [6., 12.]);
        let moved = |x: f32, y: f32| {
            let [a, b] = matrix.rotation_scale;
            [a[0] * x + a[1] * y + matrix.translation[0], b[0] * x + b[1] * y + matrix.translation[1]]
        };
        assert_eq!(moved(origin[0], origin[1]), [110., 47.]);
        assert_eq!(moved(origin[0] + 6., origin[1] + 12.), [98., 53.]);
    }
}
