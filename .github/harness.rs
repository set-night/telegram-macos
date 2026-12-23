
#[cfg(all(test, feature = "capture"))]
mod order_evidence {
    use super::*;
    use gpui::{AppContext, Context, HeadlessAppContext, IntoElement, Render, Styled, canvas, fill};
    use std::cell::Cell;

    type Part = (&'static str, u32, u32, u32);

    #[derive(Clone, Copy)]
    struct Case {
        name: &'static str,
        parts: &'static [Part],
        size: f32,
        kern: f32,
        opacity: f32,
    }

    const INK: (u32, u32) = (0x1f2327ff, 0xf0f0f0ff);
    const MARK: u32 = 0xffd54fff;
    const CASES: [Case; 10] = [
        Case { name: "apart", parts: &[("Plain words in one style", INK.0, INK.1, 0)], size: 15., kern: 0., opacity: 1. },
        Case { name: "apart-translucent", parts: &[("Plain words in one style", 0x1f232790, 0xf0f0f090, 0)], size: 15., kern: 0., opacity: 0.6 },
        Case { name: "two-or-three", parts: &[("WAVAWAToTyWMWAVA", INK.0, INK.1, 0)], size: 22., kern: -4., opacity: 1. },
        Case { name: "two-or-three-translucent", parts: &[("WAVAWAToTyWMWAVA", 0x1f232790, 0xf0f0f090, 0)], size: 22., kern: -4., opacity: 0.6 },
        Case { name: "piled", parts: &[("mwmwmwmwmwmwmwmw", INK.0, INK.1, 0)], size: 16., kern: -10., opacity: 1. },
        Case { name: "piled-translucent", parts: &[("mwmwmwmwmwmwmwmw", 0x1f232790, 0xf0f0f090, 0)], size: 16., kern: -10., opacity: 0.6 },
        Case { name: "piled-on-background", parts: &[("mwmwmw", INK.0, INK.1, 0), ("mwmwmwmw", INK.0, INK.1, MARK)], size: 16., kern: -10., opacity: 1. },
        Case { name: "spans-apart", parts: &[("mwmw ", 0xd02020ff, 0xff8a80ff, 0), ("WAWA", 0x2060e0ff, 0x82b1ffff, MARK)], size: 18., kern: 0., opacity: 1. },
        Case { name: "two-colours", parts: &[("mwmw", 0xd02020ff, 0xff8a80ff, 0), ("mwmw", 0x2060e0ff, 0x82b1ffff, MARK)], size: 20., kern: -8., opacity: 1. },
        Case { name: "emoji", parts: &[("m👋m🎉w🐼m", INK.0, INK.1, 0)], size: 22., kern: -9., opacity: 1. },
    ];

    #[derive(Clone, Copy, PartialEq)]
    enum Mode {
        Paint,
        Single,
        Swapped,
        BackgroundLast,
        Base,
        Glyph(usize, bool),
    }

    struct One {
        origin: gpui::Point<Pixels>,
        font: FontId,
        id: GlyphId,
        side: Pixels,
        color: Hsla,
        emoji: bool,
        style: usize,
    }

    impl One {
        fn paint(&self, window: &mut Window) {
            if self.emoji {
                window.paint_emoji(self.origin, self.font, self.id, self.side).unwrap();
            } else {
                window.paint_glyph(self.origin, self.font, self.id, self.side, self.color).unwrap();
            }
        }
    }

    fn style(size: f32, color: u32, kern: f32) -> Style {
        Style { font: font("IBM Plex Sans"), size, color: rgba(color).into(), gap: 0., underline: false, strike: false, kern, attachment: None }
    }

    fn block(system: &WindowTextSystem, text: &str, spans: &[Span]) -> Block {
        Shaper { system, text, spans }.block(&[Row { range: 0..text.len(), cut: None }], &spans[0].style, None)
    }

    fn glyphs(block: &Block, x: f32, baseline: f32, opacity: f32) -> Vec<One> {
        let mut all = vec![];
        for s in &block.lines[0].segments {
            let Some(layout) = &s.layout else { continue };
            for run in &layout.runs {
                for g in run.glyphs.iter() {
                    let of = s.style(g.index);
                    let origin = point(px(x + s.x + f32::from(g.position.x)), px(baseline + f32::from(g.position.y)));
                    let style = s.styles.iter().position(|(_, one)| std::ptr::eq(one, of)).unwrap();
                    all.push(One { origin, font: run.font_id, id: g.id, side: px(of.size), color: of.color.opacity(opacity), emoji: g.is_emoji, style });
                }
            }
        }
        all
    }

    fn cover(color: u32, window: &mut Window) {
        window.paint_quad(fill(Bounds::new(point(px(-10.), px(-10.)), size(px(2000.), px(2000.))), rgba(color)));
    }

    fn filler(window: &mut Window) {
        let system = window.text_system().clone();
        let text: String = (33u8..127).map(char::from).collect();
        for step in 0..10 {
            let spans = [Span { range: 0..text.len(), style: style(18. + step as f32 * 2., 0xff, 0.) }];
            for one in glyphs(&block(&system, &text, &spans), 0., 0., 1.) {
                One { origin: point(px(20.), px(60.)), ..one }.paint(window);
            }
        }
    }

    fn paint(case: Case, night: bool, mode: Mode, window: &mut Window) -> Vec<(bool, [f32; 4])> {
        let (x, baseline) = (12., 40.);
        let system = window.text_system().clone();
        let (mut text, mut spans, mut marks) = (String::new(), vec![], vec![]);
        for (part, day, dark, mark) in case.parts {
            let start = text.len();
            text.push_str(part);
            spans.push(Span { range: start..text.len(), style: style(case.size, if night { *dark } else { *day }, case.kern) });
            marks.push((start..text.len(), *mark));
        }
        let block = block(&system, &text, &spans);
        let all = glyphs(&block, x, baseline, case.opacity);
        let base = if night { 0x17212bff } else { 0xffffffff };
        for one in all.iter().step_by(2) {
            one.paint(window);
        }
        filler(window);
        cover(base, window);
        let behind = |window: &mut Window| {
            for (range, mark) in &marks {
                if *mark != 0 {
                    let line = &block.lines[0];
                    let (a, b) = (line.x(range.start), line.x(range.end));
                    let bounds = Bounds::new(point(px(x + a.min(b)), px(baseline - 20.)), size(px((b - a).abs()), px(28.)));
                    window.paint_quad(fill(bounds, rgba(*mark)).corner_radii(px(4.)));
                }
            }
        };
        match mode {
            Mode::Glyph(index, white) => {
                cover(if white { 0xffffffff } else { 0xff }, window);
                all[index].paint(window);
            }
            Mode::Base => behind(window),
            Mode::Paint => {
                behind(window);
                block.paint(0, x, baseline, 1., case.opacity, None, window);
            }
            Mode::Single => {
                behind(window);
                all.iter().for_each(|one| one.paint(window));
            }
            Mode::Swapped => {
                behind(window);
                let mut order: Vec<usize> = (0..all.len()).collect();
                let edge = (1..all.len()).find(|&i| all[i].style != all[i - 1].style || all[i].emoji != all[i - 1].emoji).unwrap_or(1);
                order.swap(edge - 1, edge);
                order.into_iter().for_each(|i| all[i].paint(window));
            }
            Mode::BackgroundLast => {
                all.iter().for_each(|one| one.paint(window));
                behind(window);
            }
        }
        all.iter().map(|one| { let c = one.color.to_rgb(); (one.emoji, [c.r, c.g, c.b, c.a]) }).collect()
    }

    struct Page {
        case: Case,
        night: bool,
        mode: Rc<Cell<Mode>>,
        seen: Rc<RefCell<Vec<(bool, [f32; 4])>>>,
    }

    impl Render for Page {
        fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
            let (case, night, mode, seen) = (self.case, self.night, self.mode.get(), self.seen.clone());
            let paint = move |_, _, window: &mut Window, _: &mut gpui::App| {
                *seen.borrow_mut() = paint(case, night, mode, window);
            };
            canvas(|_, _, _| {}, paint).size_full()
        }
    }

    fn context() -> HeadlessAppContext {
        let mut cx = HeadlessAppContext::with_platform(gpui_platform::current_text_system(), Arc::new(()), gpui_platform::current_headless_renderer);
        cx.update(crate::desktop::window::load_fonts);
        cx
    }

    fn save(folder: &std::path::Path, name: &str, width: u32, bytes: &[u8]) {
        let mut out = width.to_le_bytes().to_vec();
        out.extend_from_slice(bytes);
        std::fs::write(folder.join(format!("{name}.rgba")), out).unwrap();
    }

    #[test]
    fn dump_recorded_lines() {
        let Some(folder) = std::env::var_os("EVIDENCE").map(std::path::PathBuf::from) else { return };
        std::fs::create_dir_all(&folder).unwrap();
        for case in CASES {
            for night in [false, true] {
                let (mode, seen) = (Rc::new(Cell::new(Mode::Paint)), Rc::new(RefCell::new(vec![])));
                let mut cx = context();
                let page = Page { case, night, mode: mode.clone(), seen: seen.clone() };
                let window = cx.open_window(size(px(300.), px(64.)), |_, cx| cx.new(|_| page)).unwrap();
                cx.simulate_window_scale_factor_change(window.into(), 2.);
                let mut shot = |next: Mode, name: &str| {
                    mode.set(next);
                    cx.update_window(window.into(), |_, window, cx| {
                        window.refresh();
                        window.draw(cx).clear(cx);
                    })
                    .unwrap();
                    let image = cx.capture_screenshot(window.into()).unwrap();
                    let label = format!("{}.{}.{name}", case.name, if night { "night" } else { "day" });
                    save(&folder, &label, 600, &image.into_bytes());
                };
                for (next, name) in [(Mode::Paint, "paint"), (Mode::Single, "single"), (Mode::Swapped, "swapped"), (Mode::BackgroundLast, "covered"), (Mode::Base, "base"), (Mode::Paint, "again")] {
                    shot(next, name);
                }
                let count = seen.borrow().len();
                for index in 0..count {
                    shot(Mode::Glyph(index, false), &format!("black{index}"));
                    shot(Mode::Glyph(index, true), &format!("white{index}"));
                }
                let colors: Vec<String> = seen.borrow().iter().map(|(emoji, c)| format!("{} {} {} {} {}", *emoji as u8, c[0], c[1], c[2], c[3])).collect();
                std::fs::write(folder.join(format!("{}.{}.glyphs", case.name, if night { "night" } else { "day" })), colors.join("\n")).unwrap();
            }
        }
    }

    struct Random(u64);

    impl Random {
        fn below(&mut self, count: usize) -> usize {
            self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
            (self.0 >> 33) as usize % count
        }

        fn pick<T: Copy>(&mut self, from: &[T]) -> T {
            from[self.below(from.len())]
        }
    }

    const PIECES: [&str; 14] = [
        "fjord ", "AVAWAToTy", "wave", "«jgf»", "Привет ", "שלום ", "مرحبا ", "日本語", "👋", "👩‍👩‍👧", "e\u{301}", "ﬁ", "12:45 ", "_|/",
    ];

    #[derive(Clone, Copy, PartialEq)]
    enum Shown {
        Paint,
        Single,
        Emoji,
        Nothing,
    }

    #[derive(Clone, Copy)]
    struct Kind {
        name: &'static str,
        styles: usize,
        colours: bool,
        emoji: bool,
    }

    const KINDS: [Kind; 5] = [
        Kind { name: "one-style", styles: 1, colours: true, emoji: false },
        Kind { name: "one-style-emoji", styles: 1, colours: true, emoji: true },
        Kind { name: "four-styles-one-colour", styles: 4, colours: false, emoji: false },
        Kind { name: "four-styles", styles: 4, colours: true, emoji: false },
        Kind { name: "four-styles-emoji", styles: 4, colours: true, emoji: true },
    ];

    fn seeded(seed: u64, night: bool, kind: Kind, shown: Shown, window: &mut Window) {
        let mut random = Random(seed);
        let system = window.text_system().clone();
        cover(if night { 0x17212bff } else { 0xffffffff }, window);
        for row in 0..44 {
            let (mut text, mut spans) = (String::new(), vec![]);
            let (size_of, kern) = (random.pick(&[9., 13., 14.5, 22.]), random.pick(&[0., 0., 0.7, -1.3, -5.]));
            for _ in 0..kind.styles {
                let start = text.len();
                for _ in 0..1 + random.below(4) {
                    let piece = random.pick(&PIECES);
                    text.push_str(if kind.emoji || !["👋", "👩‍👩‍👧"].contains(&piece) { piece } else { "wave" });
                }
                let color = random.pick(if night { &[0xf0f0f0ff, 0xff8a80ff, 0x82b1ffff, 0xa0e0a080] } else { &[0xff, 0xd02020ff, 0x2060e0ff, 0x10a04080] });
                let color = if kind.colours || spans.is_empty() { color } else { spans.first().map(|first: &(Span, u32)| first.1).unwrap() };
                let mut of = style(size_of, color, kern);
                of.font.weight = FontWeight(random.pick(&[400., 600.]));
                of.font.style = random.pick(&[FontStyle::Normal, FontStyle::Italic]);
                of.underline = random.below(3) == 0;
                spans.push((Span { range: start..text.len(), style: of }, color));
            }
            let spans: Vec<Span> = spans.into_iter().map(|(span, _)| span).collect();
            let (x, baseline, opacity) = (4. + random.below(40) as f32 * 0.37, 24. + row as f32 * 13.3, random.pick(&[1., 1., 0.6]));
            let mark = random.pick(&[0, 0xffd54f80, 0x90e0b0ff]);
            let block = block(&system, &text, &spans);
            if mark != 0 {
                window.paint_quad(fill(Bounds::new(point(px(x + 9.5), px(baseline - 17.)), size(px(120.), px(22.))), rgba(mark)).corner_radii(px(4.)));
            }
            match shown {
                Shown::Nothing => continue,
                Shown::Emoji => {
                    glyphs(&block, x, baseline, opacity).iter().filter(|one| one.emoji).for_each(|one| one.paint(window));
                    continue;
                }
                Shown::Paint => {
                    block.paint(0, x, baseline, 1., opacity, None, window);
                    continue;
                }
                Shown::Single => {}
            }
            window.paint_layer(|window| {
                for s in &block.lines[0].segments {
                    let mut from = 0;
                    for (end, of) in &s.styles {
                        let start = std::mem::replace(&mut from, *end);
                        if of.underline {
                            let (a, b) = (s.offset(start), if *end >= s.len.max(1) { s.width } else { s.offset(*end) });
                            let line = UnderlineStyle { thickness: px((of.size / 14.).max(1.)), color: Some(of.color.opacity(opacity)), wavy: false };
                            window.paint_underline(point(px(x + s.x + a.min(b)), px(baseline + of.size * 0.12)), px((b - a).abs()), &line);
                        }
                    }
                }
            });
            glyphs(&block, x, baseline, opacity).iter().for_each(|one| one.paint(window));
        }
    }

    struct Seeded {
        seed: u64,
        night: bool,
        kind: Kind,
        shown: Shown,
    }

    impl Render for Seeded {
        fn render(&mut self, _: &mut Window, _: &mut Context<Self>) -> impl IntoElement {
            let Seeded { seed, night, kind, shown } = *self;
            let paint = move |_, _, window: &mut Window, _: &mut gpui::App| seeded(seed, night, kind, shown, window);
            canvas(|_, _, _| {}, paint).size_full()
        }
    }

    #[test]
    fn dump_seeded_pages() {
        let Some(folder) = std::env::var_os("EVIDENCE").map(std::path::PathBuf::from) else { return };
        std::fs::create_dir_all(&folder).unwrap();
        for seed in 0..8 {
            for night in [false, true] {
                for kind in KINDS {
                    for (shown, title) in [(Shown::Paint, "paint"), (Shown::Single, "single"), (Shown::Emoji, "emoji"), (Shown::Nothing, "nothing")] {
                        let mut cx = context();
                        let window = cx.open_window(size(px(420.), px(640.)), |_, cx| cx.new(|_| Seeded { seed, night, kind, shown })).unwrap();
                        cx.simulate_window_scale_factor_change(window.into(), 2.);
                        cx.update_window(window.into(), |_, window, cx| {
                            window.refresh();
                            window.draw(cx).clear(cx);
                        })
                        .unwrap();
                        let image = cx.capture_screenshot(window.into()).unwrap();
                        let name = format!("seed{seed}-{}.{}.{title}", kind.name, if night { "night" } else { "day" });
                        save(&folder, &name, 840, &image.into_bytes());
                    }
                }
            }
        }
    }
}
