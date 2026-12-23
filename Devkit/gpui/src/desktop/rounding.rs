use super::{
    blend::area,
    stage::{self, corners, rect},
};
use gpui::{
    BackdropEffect, Bounds, Corners, EffectBinding, EffectBlend, EffectFormat, EffectShader, EffectStep, EffectTarget, EffectTexture, Pixels, ScaledPixels, point,
};
use safer_ffi::prelude::*;
use std::rc::Rc;

const SHADER: EffectShader = EffectShader { label: "rounding", source: include_str!("rounding.wgsl"), half_source: None };
const MOST: usize = 8;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Round {
    bounds: Bounds<Pixels>,
    radii: Corners<Pixels>,
}

struct Cut {
    bounds: Bounds<ScaledPixels>,
    radii: [f32; 4],
}

impl Cut {
    fn new(round: &Round, scale: f32) -> Option<Self> {
        let Corners { top_left, top_right, bottom_right, bottom_left } = round.radii;
        Some(Self {
            bounds: area(round.bounds, scale)?,
            radii: [top_left, top_right, bottom_right, bottom_left].map(|radius| f32::from(radius) * scale),
        })
    }

    fn bent(&self, seen: &Bounds<ScaledPixels>) -> Option<Bounds<ScaledPixels>> {
        let (low, high) = (self.bounds.origin, self.bounds.bottom_right());
        let ends = [low, point(high.x, low.y), high, point(low.x, high.y)];
        let bent = ends.into_iter().zip(self.radii).filter_map(|(end, radius)| {
            let side = ScaledPixels(radius.ceil());
            let inner = point(if end.x == low.x { low.x + side } else { high.x - side }, if end.y == low.y { low.y + side } else { high.y - side });
            let corner = Bounds::from_corners(end.min(&inner), end.max(&inner)).intersect(seen);
            (!corner.is_empty()).then_some(corner)
        });
        bent.reduce(|a, b| a.union(&b))
    }
}

pub fn cut(effect: &Rc<BackdropEffect>, rounds: &[Round], scale: f32) -> Rc<BackdropEffect> {
    let cuts: Vec<Cut> = rounds.iter().filter_map(|round| Cut::new(round, scale)).collect();
    let seen = cuts.iter().fold(effect.bounds, |seen, cut| seen.intersect(&cut.bounds));
    let mut cuts: Vec<_> = cuts.into_iter().filter_map(|cut| cut.bent(&seen).map(|bent| (cut, bent))).collect();
    cuts.drain(..cuts.len().saturating_sub(MOST));
    let Some(place) = cuts.iter().map(|(_, bent)| *bent).reduce(|a, b| a.union(&b)) else { return Rc::clone(effect) };
    let mut params = vec![place.origin.x.0, place.origin.y.0, cuts.len() as f32, 0.];
    params.extend(cuts.iter().flat_map(|(Cut { bounds, .. }, _)| [bounds.origin.x, bounds.origin.y, bounds.size.width, bounds.size.height].map(|v| v.0)));
    params.resize(4 + MOST * 4, 0.);
    params.extend(cuts.iter().flat_map(|(cut, _)| cut.radii));
    params.resize(4 + MOST * 8, 0.);
    let params: Rc<[f32]> = params.into();
    let index = effect.textures.len();
    let draw = |fragment, kept: Option<EffectBinding>, target| {
        let mut bindings = vec![EffectBinding::Frame, EffectBinding::Uniform(Rc::clone(&params))];
        bindings.extend(kept);
        EffectStep::Draw {
            shader: SHADER,
            vertex: "rounding_vert",
            fragment,
            bindings,
            target,
            blend: EffectBlend::Replace,
            vertices: 0..3,
            area: (target == EffectTarget::Frame).then_some(place),
        }
    };
    let size = [place.size.width, place.size.height].map(|side| side.0 as u32);
    let mut steps = vec![draw("rounding_keep", None, EffectTarget::Texture { index, mip: 0 })];
    steps.extend(effect.steps.iter().cloned());
    steps.push(draw("rounding_cut", Some(EffectBinding::Texture(index)), EffectTarget::Frame));
    let mut textures = effect.textures.clone();
    textures.push(EffectTexture { size, format: EffectFormat::Rgba8Unorm, mip_levels: 1 });
    Rc::new(BackdropEffect { bounds: effect.bounds, textures, steps })
}

#[ffi_export]
pub fn loom_round_push(x: f32, y: f32, w: f32, h: f32, a: f32, b: f32, c: f32, d: f32) {
    stage::rounds(|rounds| rounds.push(Round { bounds: rect(x, y, w, h), radii: corners(a, b, c, d) }));
}

#[ffi_export]
pub fn loom_round_pop() {
    stage::rounds(|rounds| drop(rounds.pop()));
}

#[cfg(test)]
mod tests {
    use super::*;
    use gpui::size;

    fn round(x: f32, y: f32, w: f32, h: f32, radius: f32) -> Round {
        Round { bounds: rect(x, y, w, h), radii: corners(radius, radius, radius, radius) }
    }

    fn effect([x, y, w, h]: [f32; 4]) -> Rc<BackdropEffect> {
        let bounds = Bounds::new(point(ScaledPixels(x), ScaledPixels(y)), size(ScaledPixels(w), ScaledPixels(h)));
        Rc::new(BackdropEffect { bounds, textures: Vec::new(), steps: Vec::new() })
    }

    fn kept(glass: [f32; 4], rounds: &[Round]) -> Option<([f32; 4], usize)> {
        let effect = effect(glass);
        let cut = cut(&effect, rounds, 2.);
        if Rc::ptr_eq(&effect, &cut) {
            return None;
        }
        let [EffectStep::Draw { bindings, .. }, EffectStep::Draw { area: Some(area), .. }] = &cut.steps[..] else { panic!("two draws") };
        let EffectBinding::Uniform(params) = &bindings[1] else { panic!("parameters") };
        let size = [area.size.width.0, area.size.height.0];
        assert_eq!(cut.textures[0].size, size.map(|side| side as u32));
        assert_eq!((params.len(), [params[0], params[1]]), (68, [area.origin.x.0, area.origin.y.0]));
        Some(([area.origin.x.0, area.origin.y.0, size[0], size[1]], params[2] as usize))
    }

    #[test]
    fn glass_away_from_a_corner_keeps_its_program() {
        let card = round(10., 10., 100., 80., 20.);
        assert_eq!(kept([0., 0., 400., 400.], &[]), None);
        assert_eq!(kept([60., 60., 120., 80.], &[card]), None);
        assert_eq!(kept([20., 60., 200., 80.], &[card]), None);
        assert_eq!(kept([0., 0., 400., 400.], &[round(10., 10., 100., 80., 0.)]), None);
        assert_eq!(kept([300., 0., 40., 40.], &[card]), None);
    }

    #[test]
    fn only_the_corners_glass_reaches_are_kept() {
        let card = round(10., 10., 100., 80., 20.);
        assert_eq!(kept([0., 0., 60., 50.], &[card]), Some(([20., 20., 40., 30.], 1)));
        assert_eq!(kept([0., 0., 400., 50.], &[card]), Some(([20., 20., 200., 30.], 1)));
        assert_eq!(kept([190., 150., 100., 100.], &[card]), Some(([190., 150., 30., 30.], 1)));
        assert_eq!(kept([0., 0., 400., 400.], &[Round { radii: corners(0., 0., 7.25, 0.), ..card }]), Some(([205., 165., 15., 15.], 1)));
    }

    #[test]
    fn a_frame_starts_without_rounds() {
        loom_round_push(0., 0., 9., 9., 4., 4., 4., 4.);
        stage::rounds(|rounds| assert_eq!(rounds, &[round(0., 0., 9., 9., 4.)]));
        stage::begin(rect(0., 0., 9., 9.), 1.);
        stage::rounds(|rounds| assert!(rounds.is_empty()));
        stage::reset();
    }

    #[test]
    fn nested_corners_are_cut_together_and_the_innermost_win_a_place() {
        let (card, inner) = (round(10., 10., 100., 80., 20.), round(10., 30., 60., 60., 10.));
        assert_eq!(kept([0., 0., 400., 400.], &[card, inner]), Some(([20., 60., 120., 120.], 2)));
        let hidden = round(200., 200., 40., 40., 20.);
        assert_eq!(kept([0., 0., 100., 100.], &[card, hidden]), None);
        let many: Vec<_> = (0..12).map(|i| round(0., 0., 100. - i as f32, 100., 20.)).collect();
        assert_eq!(kept([0., 0., 20., 20.], &many), Some(([0., 0., 20., 20.], MOST)));
    }
}

#[cfg(all(test, feature = "capture"))]
mod picture_tests {
    use super::super::{
        blend::capture::{near, quad, shot},
        glass::loom_glass,
        stage::{loom_clip_pop, loom_clip_push, loom_quad},
    };
    use super::*;

    fn shifted() {
        assert!(loom_glass(crate::glass::tests::shift_program(128, 64.)[..].into()));
    }

    fn halves() {
        quad(0., 0., 64., 0xff0000ff);
        loom_quad(32., 0., 32., 64., 0., 0., 0., 0., 0x0000ffff, 0., 0);
    }

    #[test]
    fn glass_ends_at_the_corners_of_its_round_clips() {
        let plain = shot("rounding-plain", 64., halves);
        let shot = shot("rounding", 64., || {
            halves();
            loom_clip_push(0., 0., 28., 64.);
            loom_round_push(0., 0., 32., 64., 16., 0., 0., 0.);
            loom_round_push(0., 0., 28., 64., 0., 0., 8., 12.);
            shifted();
            loom_round_pop();
            loom_round_pop();
            loom_clip_pop();
        });
        for (x, y) in [(1., 1.), (3., 3.), (26.5, 62.5), (1., 62.), (2.5, 60.5), (30., 32.)] {
            near(&shot, x, y, 0xff0000, 0).unwrap();
        }
        for (x, y) in [(16., 32.), (26.5, 1.), (8., 8.), (0.5, 30.), (24., 58.), (6., 56.)] {
            near(&shot, x, y, 0x0000ff, 0).unwrap();
        }
        let edge = shot.enumerate_pixels().filter(|(_, _, p)| p.0[0] > 0 && p.0[2] > 0).count();
        assert!((80..150).contains(&edge), "{edge}");
        for (x, y, pixel) in shot.enumerate_pixels().filter(|(x, ..)| *x >= 64) {
            assert_eq!(pixel, plain.get_pixel(x, y), "{x} {y}");
        }
    }

    #[test]
    fn a_popped_clip_cuts_nothing() {
        let whole = shot("rounding-whole", 64., || {
            halves();
            shifted();
        });
        let after = shot("rounding-popped", 64., || {
            halves();
            loom_round_push(0., 0., 64., 64., 16., 16., 16., 16.);
            loom_round_pop();
            loom_round_pop();
            shifted();
        });
        assert_eq!(whole, after);
    }
}
