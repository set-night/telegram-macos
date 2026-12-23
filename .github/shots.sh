set -uo pipefail
root=$(cd ../.. && pwd); tmp=$RUNNER_TEMP/clip; mkdir -p "$tmp"
cat > "$tmp/corners.loom" <<'PAGE'
state tab = 0
component Photo() {
    ZStack(alignment: .topLeading) {
        Rect().gradient(colors: ["#34C76F", "#3DA1FD", "#AF52DE"], angle: 120).frame(width: 220, height: 150)
        Rect().fill("#FFB347").frame(width: 60, height: 60).cornerRadius(30).offset(x: 20, y: 14)
        Rect().fill("#FF5E62").frame(width: 70, height: 70).cornerRadius(12).offset(x: 130, y: 66)
    }.frame(width: 220, height: 150)
}
component Label(text) { Text(text).font(size: 12).color(.secondary).offset(x: 0, y: 158) }
ZStack(alignment: .topLeading) {
    ZStack(alignment: .topLeading) {
        ZStack(alignment: .topLeading) {
            Photo()
            ZStack {}.frame(width: 220, height: 46).glass(radius: 6)
            ZStack {}.frame(width: 220, height: 40).glass(radius: 6, style: "clear").offset(x: 0, y: 110)
        }.frame(width: 220, height: 150).cornerRadius(28).clip()
        Label(text: "one parent")
    }.offset(x: 20, y: 20)
    ZStack(alignment: .topLeading) {
        ZStack(alignment: .topLeading) {
            Photo()
            ZStack(alignment: .topLeading) {
                Rect().fill("#0A84FF").frame(width: 150, height: 90)
                ZStack {}.frame(width: 220, height: 90).glass(radius: 6)
            }.frame(width: 150, height: 90).cornerRadius(30).clip().offset(x: 0, y: 60)
        }.frame(width: 220, height: 150).cornerRadius(40).clip()
        Label(text: "nested parents")
    }.offset(x: 260, y: 20)
    ZStack(alignment: .topLeading) {
        Photo().cornerRadius(28).clip()
        ZStack(alignment: .topLeading) {
            ZStack {}.frame(width: 96, height: 90).glass(radius: 6)
            ZStack {}.frame(width: 96, height: 90).glass(radius: 6).offset(x: 100, y: 0)
        }.frame(width: 196, height: 90).glassGroup(spacing: 10).cornerRadius(30).clip().offset(x: 12, y: 30)
        Label(text: "a group")
    }.offset(x: 500, y: 20)
}.frame(width: 740, height: 200).background(.background)
PAGE
cat > "$tmp/change.patch" <<'PATCH'
diff --git a/Devkit/desktop/Sources/CLoomHost/host.c b/Devkit/desktop/Sources/CLoomHost/host.c
index bbca43cb1..cbddb9aaf 100644
--- a/Devkit/desktop/Sources/CLoomHost/host.c
+++ b/Devkit/desktop/Sources/CLoomHost/host.c
@@ -6,6 +6,8 @@ void loom_cursor(uint32_t kind) { }
 void loom_blend(uint32_t mode, bool linear) { }
 bool loom_glass_supported(void) { return 0; }
 bool loom_glass(LoomGlassProgram program) { return 0; }
+void loom_round_push(float x, float y, float w, float h, float tl, float tr, float br, float bl) { }
+void loom_round_pop(void) { }
 LoomLabelMask loom_label_mask(const char *_Nonnull text, const char *_Nonnull family, float size, float weight, float scale, float x, float y, bool light) { return (LoomLabelMask){0}; }
 bool loom_label_mask_read(LoomMaskBuffer pixels) { return 0; }
 void loom_shader_argument(float x, float y, float z, float w) { }
diff --git a/Devkit/desktop/Sources/CLoomHost/include/loom_host.h b/Devkit/desktop/Sources/CLoomHost/include/loom_host.h
index 1dca5285d..aded32ec2 100644
--- a/Devkit/desktop/Sources/CLoomHost/include/loom_host.h
+++ b/Devkit/desktop/Sources/CLoomHost/include/loom_host.h
@@ -91,6 +91,8 @@ typedef struct {
 } LoomLabelMask;
 bool loom_glass_supported(void);
 bool loom_glass(LoomGlassProgram program);
+void loom_round_push(float x, float y, float w, float h, float tl, float tr, float br, float bl);
+void loom_round_pop(void);
 LoomLabelMask loom_label_mask(const char *_Nonnull text, const char *_Nonnull family, float size, float weight, float scale, float x, float y, bool light);
 bool loom_label_mask_read(LoomMaskBuffer pixels);
 static inline bool loom_glass_paint(const uint8_t *_Nonnull data, size_t length) {
diff --git a/Devkit/desktop/Sources/LoomDesktop/Canvas.swift b/Devkit/desktop/Sources/LoomDesktop/Canvas.swift
index c50001222..6c14bcf45 100644
--- a/Devkit/desktop/Sources/LoomDesktop/Canvas.swift
+++ b/Devkit/desktop/Sources/LoomDesktop/Canvas.swift
@@ -474,7 +474,7 @@ struct Canvas {
             let round = pixels(area)
             var inner = self
             inner.clips = rounding(rect, radii)
-            return masked(round) { body(inner) }
+            return masked(round) { inner.cuttingGlass { body(inner) } }
         }
         loom_clip_push(Float(area.left), Float(area.top), Float(area.width), Float(area.height))
         body(self)
diff --git a/Devkit/desktop/Sources/LoomDesktop/Painter.swift b/Devkit/desktop/Sources/LoomDesktop/Painter.swift
index c000e43be..e3f3367c8 100644
--- a/Devkit/desktop/Sources/LoomDesktop/Painter.swift
+++ b/Devkit/desktop/Sources/LoomDesktop/Painter.swift
@@ -332,7 +332,9 @@ final class Painter {
             }
         }
         if !leaf {
-            if look.groups, glass.enabled { group(e, c) }
+            if look.groups, glass.enabled {
+                if look.clips, !radii.isZero { c.clipping(bounds, radii) { group(e, $0) } } else { group(e, c) }
+            }
             let scrolls = e.kind.isScroll
             if e.isPager, e.pagerOffset == 0 { e.pagerKeep = -1 }
             if e.kind == .hscroll {
diff --git a/Devkit/desktop/Sources/LoomDesktop/RoundedClip.swift b/Devkit/desktop/Sources/LoomDesktop/RoundedClip.swift
index 60b8285b2..d0bea06f7 100644
--- a/Devkit/desktop/Sources/LoomDesktop/RoundedClip.swift
+++ b/Devkit/desktop/Sources/LoomDesktop/RoundedClip.swift
@@ -1,3 +1,4 @@
+import CLoomHost
 import Foundation
 
 struct RoundedClip {
@@ -79,3 +80,14 @@ struct RoundedClip {
         return max(arc(top, y - r.minY), arc(bottom, r.maxY - y))
     }
 }
+
+extension Canvas {
+    func cuttingGlass(_ draw: () -> Void) {
+        guard let clip = clips.last else { return draw() }
+        func point(_ v: CGFloat) -> Float { Float(Double(v) / scale) }
+        let r = clip.rect, c = clip.radii.map { $0 / scale }
+        loom_round_push(point(r.minX), point(r.minY), point(r.width), point(r.height), Float(c.tl), Float(c.tr), Float(c.br), Float(c.bl))
+        draw()
+        loom_round_pop()
+    }
+}
diff --git a/Devkit/gpui/src/desktop/mod.rs b/Devkit/gpui/src/desktop/mod.rs
index 90de597c1..c1a415c55 100644
--- a/Devkit/gpui/src/desktop/mod.rs
+++ b/Devkit/gpui/src/desktop/mod.rs
@@ -41,6 +41,7 @@ mod notify_icon;
 mod player;
 #[cfg(target_os = "linux")]
 mod portal;
+mod rounding;
 mod scroll;
 mod shader;
 mod shield;
diff --git a/Devkit/gpui/src/desktop/rounding.rs b/Devkit/gpui/src/desktop/rounding.rs
new file mode 100644
index 000000000..78912c33b
--- /dev/null
+++ b/Devkit/gpui/src/desktop/rounding.rs
@@ -0,0 +1,219 @@
+use super::{
+    blend::area,
+    stage::{self, corners, rect},
+};
+use gpui::{
+    BackdropEffect, Bounds, Corners, EffectBinding, EffectBlend, EffectFormat, EffectShader, EffectStep, EffectTarget, EffectTexture, Pixels, ScaledPixels, point,
+};
+use safer_ffi::prelude::*;
+use std::rc::Rc;
+
+const SHADER: EffectShader = EffectShader { label: "rounding", source: include_str!("rounding.wgsl"), half_source: None };
+const MOST: usize = 8;
+
+#[derive(Clone, Copy, Debug, PartialEq)]
+pub struct Round {
+    bounds: Bounds<Pixels>,
+    radii: Corners<Pixels>,
+}
+
+struct Cut {
+    bounds: Bounds<ScaledPixels>,
+    radii: [f32; 4],
+}
+
+impl Cut {
+    fn new(round: &Round, scale: f32) -> Option<Self> {
+        let Corners { top_left, top_right, bottom_right, bottom_left } = round.radii;
+        Some(Self {
+            bounds: area(round.bounds, scale)?,
+            radii: [top_left, top_right, bottom_right, bottom_left].map(|radius| f32::from(radius) * scale),
+        })
+    }
+
+    fn bent(&self, seen: &Bounds<ScaledPixels>) -> Option<Bounds<ScaledPixels>> {
+        let (low, high) = (self.bounds.origin, self.bounds.bottom_right());
+        let ends = [low, point(high.x, low.y), high, point(low.x, high.y)];
+        let bent = ends.into_iter().zip(self.radii).filter_map(|(end, radius)| {
+            let side = ScaledPixels(radius.ceil());
+            let inner = point(if end.x == low.x { low.x + side } else { high.x - side }, if end.y == low.y { low.y + side } else { high.y - side });
+            let corner = Bounds::from_corners(end.min(&inner), end.max(&inner)).intersect(seen);
+            (!corner.is_empty()).then_some(corner)
+        });
+        bent.reduce(|a, b| a.union(&b))
+    }
+}
+
+pub fn cut(effect: &Rc<BackdropEffect>, rounds: &[Round], scale: f32) -> Rc<BackdropEffect> {
+    let cuts: Vec<Cut> = rounds.iter().filter_map(|round| Cut::new(round, scale)).collect();
+    let seen = cuts.iter().fold(effect.bounds, |seen, cut| seen.intersect(&cut.bounds));
+    let mut cuts: Vec<_> = cuts.into_iter().filter_map(|cut| cut.bent(&seen).map(|bent| (cut, bent))).collect();
+    cuts.drain(..cuts.len().saturating_sub(MOST));
+    let Some(place) = cuts.iter().map(|(_, bent)| *bent).reduce(|a, b| a.union(&b)) else { return Rc::clone(effect) };
+    let mut params = vec![place.origin.x.0, place.origin.y.0, cuts.len() as f32, 0.];
+    params.extend(cuts.iter().flat_map(|(Cut { bounds, .. }, _)| [bounds.origin.x, bounds.origin.y, bounds.size.width, bounds.size.height].map(|v| v.0)));
+    params.resize(4 + MOST * 4, 0.);
+    params.extend(cuts.iter().flat_map(|(cut, _)| cut.radii));
+    params.resize(4 + MOST * 8, 0.);
+    let params: Rc<[f32]> = params.into();
+    let index = effect.textures.len();
+    let draw = |fragment, kept: Option<EffectBinding>, target| {
+        let mut bindings = vec![EffectBinding::Frame, EffectBinding::Uniform(Rc::clone(&params))];
+        bindings.extend(kept);
+        EffectStep::Draw {
+            shader: SHADER,
+            vertex: "rounding_vert",
+            fragment,
+            bindings,
+            target,
+            blend: EffectBlend::Replace,
+            vertices: 0..3,
+            area: (target == EffectTarget::Frame).then_some(place),
+        }
+    };
+    let size = [place.size.width, place.size.height].map(|side| side.0 as u32);
+    let mut steps = vec![draw("rounding_keep", None, EffectTarget::Texture { index, mip: 0 })];
+    steps.extend(effect.steps.iter().cloned());
+    steps.push(draw("rounding_cut", Some(EffectBinding::Texture(index)), EffectTarget::Frame));
+    let mut textures = effect.textures.clone();
+    textures.push(EffectTexture { size, format: EffectFormat::Rgba8Unorm, mip_levels: 1 });
+    Rc::new(BackdropEffect { bounds: effect.bounds, textures, steps })
+}
+
+#[ffi_export]
+pub fn loom_round_push(x: f32, y: f32, w: f32, h: f32, a: f32, b: f32, c: f32, d: f32) {
+    stage::rounds(|rounds| rounds.push(Round { bounds: rect(x, y, w, h), radii: corners(a, b, c, d) }));
+}
+
+#[ffi_export]
+pub fn loom_round_pop() {
+    stage::rounds(|rounds| drop(rounds.pop()));
+}
+
+#[cfg(test)]
+mod tests {
+    use super::*;
+    use gpui::size;
+
+    fn round(x: f32, y: f32, w: f32, h: f32, radius: f32) -> Round {
+        Round { bounds: rect(x, y, w, h), radii: corners(radius, radius, radius, radius) }
+    }
+
+    fn effect([x, y, w, h]: [f32; 4]) -> Rc<BackdropEffect> {
+        let bounds = Bounds::new(point(ScaledPixels(x), ScaledPixels(y)), size(ScaledPixels(w), ScaledPixels(h)));
+        Rc::new(BackdropEffect { bounds, textures: Vec::new(), steps: Vec::new() })
+    }
+
+    fn kept(glass: [f32; 4], rounds: &[Round]) -> Option<([f32; 4], usize)> {
+        let effect = effect(glass);
+        let cut = cut(&effect, rounds, 2.);
+        if Rc::ptr_eq(&effect, &cut) {
+            return None;
+        }
+        let [EffectStep::Draw { bindings, .. }, EffectStep::Draw { area: Some(area), .. }] = &cut.steps[..] else { panic!("two draws") };
+        let EffectBinding::Uniform(params) = &bindings[1] else { panic!("parameters") };
+        let size = [area.size.width.0, area.size.height.0];
+        assert_eq!(cut.textures[0].size, size.map(|side| side as u32));
+        assert_eq!((params.len(), [params[0], params[1]]), (68, [area.origin.x.0, area.origin.y.0]));
+        Some(([area.origin.x.0, area.origin.y.0, size[0], size[1]], params[2] as usize))
+    }
+
+    #[test]
+    fn glass_away_from_a_corner_keeps_its_program() {
+        let card = round(10., 10., 100., 80., 20.);
+        assert_eq!(kept([0., 0., 400., 400.], &[]), None);
+        assert_eq!(kept([60., 60., 120., 80.], &[card]), None);
+        assert_eq!(kept([20., 60., 200., 80.], &[card]), None);
+        assert_eq!(kept([0., 0., 400., 400.], &[round(10., 10., 100., 80., 0.)]), None);
+        assert_eq!(kept([300., 0., 40., 40.], &[card]), None);
+    }
+
+    #[test]
+    fn only_the_corners_glass_reaches_are_kept() {
+        let card = round(10., 10., 100., 80., 20.);
+        assert_eq!(kept([0., 0., 60., 50.], &[card]), Some(([20., 20., 40., 30.], 1)));
+        assert_eq!(kept([0., 0., 400., 50.], &[card]), Some(([20., 20., 200., 30.], 1)));
+        assert_eq!(kept([190., 150., 100., 100.], &[card]), Some(([190., 150., 30., 30.], 1)));
+        assert_eq!(kept([0., 0., 400., 400.], &[Round { radii: corners(0., 0., 7.25, 0.), ..card }]), Some(([205., 165., 15., 15.], 1)));
+    }
+
+    #[test]
+    fn a_frame_starts_without_rounds() {
+        loom_round_push(0., 0., 9., 9., 4., 4., 4., 4.);
+        stage::rounds(|rounds| assert_eq!(rounds, &[round(0., 0., 9., 9., 4.)]));
+        stage::begin(rect(0., 0., 9., 9.), 1.);
+        stage::rounds(|rounds| assert!(rounds.is_empty()));
+        stage::reset();
+    }
+
+    #[test]
+    fn nested_corners_are_cut_together_and_the_innermost_win_a_place() {
+        let (card, inner) = (round(10., 10., 100., 80., 20.), round(10., 30., 60., 60., 10.));
+        assert_eq!(kept([0., 0., 400., 400.], &[card, inner]), Some(([20., 60., 120., 120.], 2)));
+        let hidden = round(200., 200., 40., 40., 20.);
+        assert_eq!(kept([0., 0., 100., 100.], &[card, hidden]), None);
+        let many: Vec<_> = (0..12).map(|i| round(0., 0., 100. - i as f32, 100., 20.)).collect();
+        assert_eq!(kept([0., 0., 20., 20.], &many), Some(([0., 0., 20., 20.], MOST)));
+    }
+}
+
+#[cfg(all(test, feature = "capture"))]
+mod picture_tests {
+    use super::super::{
+        blend::capture::{near, quad, shot},
+        glass::loom_glass,
+        stage::{loom_clip_pop, loom_clip_push, loom_quad},
+    };
+    use super::*;
+
+    fn shifted() {
+        assert!(loom_glass(crate::glass::tests::shift_program(128, 64.)[..].into()));
+    }
+
+    fn halves() {
+        quad(0., 0., 64., 0xff0000ff);
+        loom_quad(32., 0., 32., 64., 0., 0., 0., 0., 0x0000ffff, 0., 0);
+    }
+
+    #[test]
+    fn glass_ends_at_the_corners_of_its_round_clips() {
+        let plain = shot("rounding-plain", 64., halves);
+        let shot = shot("rounding", 64., || {
+            halves();
+            loom_clip_push(0., 0., 28., 64.);
+            loom_round_push(0., 0., 32., 64., 16., 0., 0., 0.);
+            loom_round_push(0., 0., 28., 64., 0., 0., 8., 12.);
+            shifted();
+            loom_round_pop();
+            loom_round_pop();
+            loom_clip_pop();
+        });
+        for (x, y) in [(1., 1.), (3., 3.), (26.5, 62.5), (1., 62.), (2.5, 60.5), (30., 32.)] {
+            near(&shot, x, y, 0xff0000, 0).unwrap();
+        }
+        for (x, y) in [(16., 32.), (26.5, 1.), (8., 8.), (0.5, 30.), (24., 58.), (6., 56.)] {
+            near(&shot, x, y, 0x0000ff, 0).unwrap();
+        }
+        let edge = shot.enumerate_pixels().filter(|(_, _, p)| p.0[0] > 0 && p.0[2] > 0).count();
+        assert!((80..150).contains(&edge), "{edge}");
+        for (x, y, pixel) in shot.enumerate_pixels().filter(|(x, ..)| *x >= 64) {
+            assert_eq!(pixel, plain.get_pixel(x, y), "{x} {y}");
+        }
+    }
+
+    #[test]
+    fn a_popped_clip_cuts_nothing() {
+        let whole = shot("rounding-whole", 64., || {
+            halves();
+            shifted();
+        });
+        let after = shot("rounding-popped", 64., || {
+            halves();
+            loom_round_push(0., 0., 64., 64., 16., 16., 16., 16.);
+            loom_round_pop();
+            loom_round_pop();
+            shifted();
+        });
+        assert_eq!(whole, after);
+    }
+}
diff --git a/Devkit/gpui/src/desktop/rounding.wgsl b/Devkit/gpui/src/desktop/rounding.wgsl
new file mode 100644
index 000000000..c2f81078f
--- /dev/null
+++ b/Devkit/gpui/src/desktop/rounding.wgsl
@@ -0,0 +1,36 @@
+struct Params {
+    origin: vec2f,
+    count: f32,
+    unused: f32,
+    bounds: array<vec4f, 8>,
+    radii: array<vec4f, 8>,
+}
+
+@group(0) @binding(0) var frame: texture_2d<f32>;
+@group(0) @binding(1) var<uniform> P: Params;
+@group(0) @binding(2) var kept: texture_2d<f32>;
+
+@vertex fn rounding_vert(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
+    return vec4f(f32(i & 1u) * 4.0 - 1.0, 1.0 - f32(i >> 1u) * 4.0, 0.0, 1.0);
+}
+
+@fragment fn rounding_keep(@builtin(position) pos: vec4f) -> @location(0) vec4f {
+    return textureLoad(frame, vec2i(pos.xy) + vec2i(P.origin), 0);
+}
+
+fn cover(p: vec2f, bounds: vec4f, radii: vec4f) -> f32 {
+    let half_size = bounds.zw * 0.5;
+    let q = p - bounds.xy - half_size;
+    let radius = select(select(radii.w, radii.z, q.x > 0.0), select(radii.x, radii.y, q.x > 0.0), q.y < 0.0);
+    let d = abs(q) - half_size + radius;
+    return clamp(0.5 - (length(max(d, vec2f(0.0))) + min(max(d.x, d.y), 0.0) - radius), 0.0, 1.0);
+}
+
+@fragment fn rounding_cut(@builtin(position) pos: vec4f) -> @location(0) vec4f {
+    var part = 1.0;
+    for (var i = 0u; i < u32(P.count); i++) {
+        part = min(part, cover(pos.xy, P.bounds[i], P.radii[i]));
+    }
+    let at = vec2i(pos.xy);
+    return mix(textureLoad(kept, at - vec2i(P.origin), 0), textureLoad(frame, at, 0), part);
+}
diff --git a/Devkit/gpui/src/desktop/stage.rs b/Devkit/gpui/src/desktop/stage.rs
index 4a7f5ad5c..22f7d3eda 100644
--- a/Devkit/gpui/src/desktop/stage.rs
+++ b/Devkit/gpui/src/desktop/stage.rs
@@ -5,7 +5,9 @@ use super::{
     backdrop::Backdrop,
     blend::{Blend, MAX_STOPS, Pattern},
     glass::{Glass, loom_glass_supported},
-    media, shader, text,
+    media,
+    rounding::{self, Round},
+    shader, text,
 };
 use gpui::{
     Background, BorderStyle, Bounds, BoxShadow, ContentMask, Corners, CursorStyle, Edges, FillOptions,
@@ -55,7 +57,7 @@ enum Shape {
     Path(Outline, Fill),
     Text(u32, u32, f32, f32, f32, f32, Option<Hsla>),
     Image(media::Draw),
-    Glass(Glass),
+    Glass(Glass, Vec<Round>),
     Blend(Blend, Bounds<Pixels>, Corners<Pixels>, Fill),
     Pattern(Box<Pattern>),
     Backdrop(Box<Backdrop>),
@@ -109,6 +111,7 @@ struct Stage {
     oversized_cap: usize,
     low_frames: u8,
     clips: Vec<Bounds<Pixels>>,
+    rounds: Vec<Round>,
     stops: Vec<Stop>,
     angle: f32,
     steps: Vec<Step>,
@@ -182,6 +185,7 @@ pub fn begin(viewport: Bounds<Pixels>, scale: f32) {
         }
         s.clips.clear();
         s.clips.push(viewport);
+        s.rounds.clear();
         s.stops.clear();
         s.angle = 0.;
         s.steps.clear();
@@ -588,7 +592,7 @@ impl Shape {
                 }
             }
             Shape::Image(draw) => draw.paint(window),
-            Shape::Glass(glass) => window.paint_backdrop_effect(glass.effect.clone()),
+            Shape::Glass(glass, rounds) => window.paint_backdrop_effect(rounding::cut(&glass.effect, rounds, window.scale_factor())),
             Shape::Pattern(pattern) => pattern.paint(window),
             Shape::Backdrop(backdrop) => backdrop.paint(window),
             Shape::Blend(blend, bounds, radii, fill) => {
@@ -641,7 +645,11 @@ pub fn pattern(pattern: Pattern) {
 }
 
 pub fn glass(glass: Glass) {
-    stage(|s| s.push(None, Shape::Glass(glass)));
+    stage(|s| s.push(None, Shape::Glass(glass, s.rounds.clone())));
+}
+
+pub fn rounds(f: impl FnOnce(&mut Vec<Round>)) {
+    stage(|s| f(&mut s.rounds));
 }
 
 #[ffi_export]
diff --git a/Devkit/gpui/src/desktop/stage/soft.rs b/Devkit/gpui/src/desktop/stage/soft.rs
index 33ff07041..f4ad24ff2 100644
--- a/Devkit/gpui/src/desktop/stage/soft.rs
+++ b/Devkit/gpui/src/desktop/stage/soft.rs
@@ -216,7 +216,7 @@ impl Group {
                 Shape::Image(draw) => {
                     group.add(item.clip, draw.bounds.intersect(&draw.image), Part::Picture(draw.bounds, draw.image, draw.radii, draw.data.clone()));
                 }
-                Shape::Shadow(..) | Shape::Glass(_) | Shape::Blend(..) | Shape::Pattern(_) | Shape::Backdrop(_) => return None,
+                Shape::Shadow(..) | Shape::Glass(..) | Shape::Blend(..) | Shape::Pattern(_) | Shape::Backdrop(_) => return None,
             }
             if group.parts.len() > MAX_PARTS {
                 return None;
PATCH
lib() { (cd ../gpui && cargo rustc --release --locked --lib --crate-type cdylib --features capture -- -C "link-arg=-Wl,-soname,libloom_gpui.so" > "$tmp/lib.log" 2>&1) || { tail -30 "$tmp/lib.log"; return 1; }; }
app() { swift build --product LoomDesktop > "$tmp/app.log" 2>&1 || { tail -30 "$tmp/app.log"; return 1; }; }
clip() { swift test --filter GlassClipTests > "$tmp/clip.log" 2>&1; local code=$?; grep -E "Executed [0-9]+ test" "$tmp/clip.log" | tail -1; grep -oE "Test Case '[A-Za-z.]+' failed" "$tmp/clip.log" | sort -u; return $code; }
rust() { (cd ../gpui && cargo test --release --locked --features capture --lib -- desktop::rounding > "$tmp/rust.log" 2>&1); local code=$?; grep -E "test result|\.\.\. FAILED|^error" "$tmp/rust.log" | sort -u; return $code; }
pictures() {
  mkdir -p "$tmp/$1"
  for t in Day Night; do
    LoomDesktop "$tmp/corners.loom" --size 740x200 --scale 2 --theme $t --glass gpui --shot "$tmp/$1/corners-$t.png"
    for page in glass home welcome input; do LoomDesktop demo/$page.loom --size 560x640 --scale 2 --theme $t --glass gpui --shot "$tmp/$1/$page-$t.png"; done
    LoomDesktop demo/glass.loom --size 560x640 --scale 1.5 --theme $t --glass gpui --mouse-down 494,194 --shot "$tmp/$1/press-$t.png"
    LoomDesktop demo/glass.loom --size 560x640 --scale 1 --theme $t --glass flat --shot "$tmp/$1/flat-$t.png"
  done
}
pictures after
(cd "$root" && git apply -R "$tmp/change.patch") && lib && app && echo "BASE built" || exit 1
pictures before
for f in "$tmp"/after/*.png; do n=$(basename "$f"); cmp -s "$f" "$tmp/before/$n" && echo "PICTURE $n identical" || echo "PICTURE $n differs"; done
echo "BASE sources with the new tests:"; clip && echo "BASE passes, the tests prove nothing" || echo "BASE fails as expected"
(cd "$root" && git apply "$tmp/change.patch") && lib || exit 1
mutant() { # name file old new check
  cp "$root/$2" "$tmp/kept"
  python3 - "$root/$2" "$3" "$4" <<'PY' || { echo "MUTANT $1: not applied"; return; }
import sys
p, a, b = sys.argv[1:]
t = open(p).read()
assert t.count(a) == 1, (a, t.count(a))
open(p, "w").write(t.replace(a, b))
PY
  case "$2" in Devkit/gpui/*) [ "$5" = rust ] || lib || { echo "MUTANT $1: did not build"; cp "$tmp/kept" "$root/$2"; return; } ;; esac
  $5 && echo "SURVIVED: $1" || { grep -qE "Executed [1-9]|test result" "$tmp/$5.log" && echo "CAUGHT: $1" || echo "MUTANT $1: did not run"; }
  cp "$tmp/kept" "$root/$2"
}
G=Devkit/gpui/src/desktop; S=Devkit/desktop/Sources/LoomDesktop
mutant "the group ignores its own corners" $S/Painter.swift 'if look.clips, !radii.isZero { c.clipping(bounds, radii) { group(e, $0) } } else { group(e, c) }' 'group(e, c)' clip
mutant "radii in pixels" $S/RoundedClip.swift 'c = clip.radii.map { $0 / scale }' 'c = clip.radii' clip
mutant "the clips are not sent" $S/RoundedClip.swift 'guard let clip = clips.last else { return draw() }' 'guard let clip = clips.last, clip.rect.isNull else { return draw() }' clip
mutant "only the innermost clip counts" $G/rounding.wgsl 'part = min(part, cover(' 'part = max(0.0, cover(' clip
mutant "left and right corners change places" $G/rounding.wgsl 'select(radii.x, radii.y, q.x > 0.0)' 'select(radii.y, radii.x, q.x > 0.0)' rust
mutant "a frame keeps old clips" $G/stage.rs '        s.rounds.clear();
' '' rust
mutant "clipped corners still count" $G/rounding.rs '.intersect(seen);' ';' rust
mkdir -p "$OUT"; cp "$tmp"/after/corners-*.png "$OUT"
for t in Day Night; do cp "$tmp/before/corners-$t.png" "$OUT/before-$t.png"; done
