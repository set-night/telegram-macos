set -u
cat > /tmp/story-rings.loom <<'LOOMDOC'
component ChatListStoryRing(total, unseen, close = false, live = false, forum = false, loading = false, active = false, size = 50) {
    let pi = 3.141592653589793
    let lw = unseen > 0 ? 2 : 1
    let lit = live ? ["#FF3777", "#FF2D55"] : (close ? ["#7CD636", "#26B470"] : ["storyUnreadStart", "storyUnreadEnd"])
    let dim = "storyRead"
    let c = size / 2
    let r = (size - lw) / 2
    let k = r * 0.5522847498
    let top = fixed(c, 4) + " " + fixed(c - r, 4)
    let circle = "M" + top
        + " C" + fixed(c + k, 4) + " " + fixed(c - r, 4) + " " + fixed(c + r, 4) + " " + fixed(c - k, 4) + " " + fixed(c + r, 4) + " " + fixed(c, 4)
        + " C" + fixed(c + r, 4) + " " + fixed(c + k, 4) + " " + fixed(c + k, 4) + " " + fixed(c + r, 4) + " " + fixed(c, 4) + " " + fixed(c + r, 4)
        + " C" + fixed(c - k, 4) + " " + fixed(c + r, 4) + " " + fixed(c - r, 4) + " " + fixed(c + k, 4) + " " + fixed(c - r, 4) + " " + fixed(c, 4)
        + " C" + fixed(c - r, 4) + " " + fixed(c - k, 4) + " " + fixed(c - k, 4) + " " + fixed(c - r, 4) + " " + top
    let length = 2 * pi * r
    let gap = 3 / length
    let piece = (length - 3 * total) / total / length
    let segmented = !live && !forum && total > 1 && total < 50 && piece * length >= 1
    let seen = total - unseen
    ZStack(alignment: .topLeading) {
        ZStack(alignment: .topLeading) {
            if forum {
                Rect().gradient(colors: unseen > 0 || live ? lit : [dim, dim], angle: 90).frame(width: size, height: size)
                    .mask { Rect().border("#FFFFFFFF", lw).cornerRadius(min(floor(size * 0.33), r) + lw / 2).frame(width: size, height: size) }
            } else if segmented {
                if seen > 0 {
                    Rect().gradient(colors: [dim, dim], angle: 90).frame(width: size, height: size)
                        .mask {
                            ZStack(alignment: .topLeading) {
                                for i in range(seen) key i {
                                    Path(circle).border("#FFFFFFFF", lw).lineCap("round").stroke(start: i * (gap + piece) + gap / 2, end: i * (gap + piece) + gap / 2 + piece)
                                        .frame(width: 2 * r, height: 2 * r).margin(leading: c - r, top: c - r)
                                }
                            }.frame(width: size, height: size)
                        }
                }
                if unseen > 0 {
                    Rect().gradient(colors: lit, angle: 90).frame(width: size, height: size)
                        .mask {
                            ZStack(alignment: .topLeading) {
                                for i in range(seen, total) key i {
                                    Path(circle).border("#FFFFFFFF", lw).lineCap("round").stroke(start: i * (gap + piece) + gap / 2, end: i * (gap + piece) + gap / 2 + piece)
                                        .frame(width: 2 * r, height: 2 * r).margin(leading: c - r, top: c - r)
                                }
                            }.frame(width: size, height: size)
                        }
                }
            } else {
                Rect().gradient(colors: unseen > 0 || live ? lit : [dim, dim], angle: 90).frame(width: size, height: size)
                    .mask { Path(circle).border("#FFFFFFFF", lw).lineCap("round").frame(width: 2 * r, height: 2 * r).margin(leading: c - r, top: c - r) }
            }
        }
            .frame(width: size, height: size)
            .opacity(loading ? 0 : 1)
            .animation(duration: 0.2, curve: "easeOut")
        if loading {
            Rect().gradient(colors: unseen > 0 || live ? lit : [dim, dim], angle: 90).frame(width: size, height: size)
                .mask {
                    ZStack(alignment: .topLeading) {
                        Path(circle).border("#FFFFFFFF", lw).lineCap("round").lineJoin("round").stroke(start: 0, end: 0.0333)
                            .frame(width: 2 * r, height: 2 * r).margin(leading: c - r, top: c - r)
                            .keyframes(strokeStart: [0, 0.0333, 0.0333, 0], times: [0, 0.45, 0.55, 1], duration: 2.5, repeat: true, curve: "linear")
                    }
                        .frame(width: size, height: size)
                        .replicate(count: 30, rotation: 12, delay: 0.025)
                        .keyframes(rotation: [0, 360], duration: 4, repeat: true, curve: "linear")
                }
                .transition(.fade)
                .animation(duration: 0.2, curve: "easeOut")
        }
    }
        .frame(width: size, height: size)
        .accessibility(role: "none")
}
component ChatHeaderStoryRing(r, loading) {
    ZStack(alignment: .topLeading) {
        ZStack(alignment: .topLeading) {
            for p in r.passes key p.k {
                HeaderStoryRingChatTitleStoryStroke(r: r, p: p).id("avatar.ring." + p.k)
            }
        }
            .frame(width: r.size, height: r.size)
            .opacity(loading ? 0 : 1)
            .animation(duration: 0.2, curve: "easeOut")
            .id("avatar.ring.passes")
        if loading {
            Rect()
                .gradient(colors: r.dash.colors, angle: 90)
                .frame(width: r.size, height: r.size)
                .mask {
                    ZStack(alignment: .topLeading) {
                        Path(r.dash.path)
                            .border("#FFFFFFFF", r.dash.lw)
                            .lineCap("round")
                            .lineJoin("round")
                            .stroke(start: 0, end: r.dashEnd)
                            .frame(width: r.dash.w, height: r.dash.h)
                            .margin(leading: r.dash.x, top: r.dash.y)
                            .keyframes(strokeStart: [0, r.dashEnd, r.dashEnd, 0], times: [0, 0.45, 0.55, 1], duration: 2.5, repeat: true, curve: "linear")
                    }
                        .frame(width: r.size, height: r.size)
                        .replicate(count: r.count, rotation: r.step, delay: 0.025)
                        .keyframes(rotation: [-90, 270], duration: 4, repeat: true, curve: "linear")
                }
                .transition(.fade)
                .animation(duration: 0.2, curve: "easeOut")
                .id("avatar.ring.loading")
        }
    }
        .frame(width: r.size, height: r.size)
}
component HeaderStoryRingChatTitleStoryStroke(r, p) {
    Rect().gradient(colors: p.colors, angle: 90).frame(width: r.size, height: r.size)
        .mask { Path(p.path).border("#FFFFFFFF", p.lw).lineCap("round").frame(width: p.w, height: p.h).margin(leading: p.x, top: p.y) }
}
component Sample(name) {
    VStack(spacing: 10, alignment: .center) {
        ZStack { Circle().fill("#8e8e9340").frame(width: 42, height: 42); content }.frame(width: 54, height: 54)
        Text(name).font(size: 11).color(.secondary)
    }.frame(width: 92)
}
let header = ["size": 50, "passes": [["k": "all", "colors": ["#34C76F", "#3DA1FD"], "lw": 2, "path": "M23 0 C35.7025 0 46 10.2975 46 23 C46 35.7025 35.7025 46 23 46 C10.2975 46 0 35.7025 0 23 C0 10.2975 10.2975 0 23 0", "w": 46, "h": 46, "x": 2, "y": 2]], "dashEnd": 0.0333, "count": 30, "step": 11.988,
    "dash": ["colors": ["#34C76F", "#3DA1FD"], "path": "M23 0 C35.7025 0 46 10.2975 46 23 C46 35.7025 35.7025 46 23 46 C10.2975 46 0 35.7025 0 23 C0 10.2975 10.2975 0 23 0", "lw": 2, "w": 46, "h": 46, "x": 2, "y": 2]]
VStack(spacing: 14) {
    HStack(spacing: 0) {
        Sample(name: "list, new") { ChatListStoryRing(total: 5, unseen: 3) }
        Sample(name: "list, live") { ChatListStoryRing(total: 1, unseen: 1, live: true) }
        Sample(name: "list, forum") { ChatListStoryRing(total: 1, unseen: 1, forum: true) }
        Sample(name: "list, loading") { ChatListStoryRing(total: 3, unseen: 3, loading: true) }
        Sample(name: "header") { ChatHeaderStoryRing(r: header, loading: false) }
        Sample(name: "header, loading") { ChatHeaderStoryRing(r: header, loading: true) }
    }
}.padding(14)
LOOMDOC
for theme in Day Night; do LoomDesktop /tmp/story-rings.loom --theme $theme --size 580,120 --scale 2 --wait 0.3 --verbose --shot "$OUT/story-rings-$theme.png"; done
cat > /tmp/address-ring.loom <<'LOOMDOC'
component ReceiveAddressRing(ring, g, moving, rect = [24, 14, 284, 316], radius = 34, speed = 18, anchor = "", width = 332, lineLimit = 0, id = "") {
    ZStack(alignment: .topLeading) {
        if ring != "" {
            Text(ring)
                .font(size: g.size, weight: "semibold")
                .monospaced()
                .color("#0052b3@0.48")
                .lineLimit(lineLimit)
                .frame(width: width, height: 344)
                .accessibility(role: "none")
                .alongPath(rect: rect, radius: radius, offset: g.offset, anchor: anchor, repeat: 2, tracking: g.tracking, inset: g.inset, speed: moving ? speed : 0)
                .id(id)
        }
    }.frame(width: 332, height: 344)
}
let ring = "· UQBX 7KQL M2VN 8RTD 5HWS Y3PC J9FA Z6GE 4NUB Q1XK V8MT L5RD "
ZStack {
    Rect().fill("#ffffff").cornerRadius(20).frame(width: 236, height: 268)
    ReceiveAddressRing(ring: ring, g: ["size": 12.8, "tracking": 1.2, "offset": 104, "inset": 0], moving: false, anchor: "center", width: 520, lineLimit: 1)
}.frame(width: 332, height: 344).background("#7fb2e8").fillWidth().fillHeight()
LOOMDOC
for theme in Day Night; do LoomDesktop /tmp/address-ring.loom --theme $theme --size 372,384 --scale 2 --wait 0.3 --verbose --shot "$OUT/address-ring-$theme.png"; done
cat > /tmp/copies-and-paths.loom <<'LOOMDOC'
component Ring(text, size = 15) {
    Text(text).font(size: size, weight: "semibold").frame(width: 150, height: 150)
        .alongPath(rect: [18, 18, 114, 114], radius: 57, offset: 0, anchor: "center")
}
VStack(spacing: 12) {
    HStack(spacing: 20) {
        ZStack { Rect().fill(.accent).cornerRadius(3).frame(width: 6, height: 18).offset(y: -44) }.frame(width: 120, height: 120).replicate(count: 12, rotation: 30, opacity: -0.075)
        ZStack { Rect().border(.accent, 2).cornerRadius(8).frame(width: 100, height: 100) }.frame(width: 120, height: 120).replicate(count: 9, rotation: 10, scale: 0.85, opacity: -0.05)
        ZStack { Circle().fill("#ff9500").frame(width: 14, height: 14).offset(x: -50) }.frame(width: 120, height: 120).replicate(count: 6, x: 20, opacity: -0.12)
        ZStack { Spinner().color(.accent).frame(width: 24, height: 24).offset(y: -40) }.frame(width: 120, height: 120).replicate(count: 6, rotation: 60, delay: 0.16)
    }
    HStack(spacing: 20) {
        Ring(text: "Text along a circle, once around it")
        Ring(text: "Emoji 👋 and 👩‍👩‍👧 stay whole here")
        Ring(text: "טקסט מימין לשמאל על מעגל שלם")
        Ring(text: "نص عربي متصل على مسار دائري")
    }
}.padding(16)
LOOMDOC
for theme in Day Night; do LoomDesktop /tmp/copies-and-paths.loom --theme $theme --size 700,330 --scale 2 --wait 0.3 --verbose --shot "$OUT/copies-and-paths-$theme.png"; done
cat > /tmp/masked-fills.loom <<'LOOMDOC'
component ChatListTopicChip(lines, width, height) {
    let a = lines[0]
    let two = count(lines) > 1
    let b = two ? lines[1] : a
    let joinTop = a[0] + a[2] - 10
    let joinBottom = b[0] + 10
    let topNarrow = two && a[1] < b[1]
    let narrow = topNarrow ? a[1] : b[1]
    let jy = topNarrow ? b[0] : a[0] + a[2]
    let k = 5 * 0.5522847498
    let fillet = topNarrow
        ? "M" + fixed(narrow, 4) + " " + fixed(jy - 5, 4) + " L" + fixed(narrow, 4) + " " + fixed(jy, 4) + " L" + fixed(narrow + 5, 4) + " " + fixed(jy, 4)
            + " C" + fixed(narrow + 5 - k, 4) + " " + fixed(jy, 4) + " " + fixed(narrow, 4) + " " + fixed(jy - 5 + k, 4) + " " + fixed(narrow, 4) + " " + fixed(jy - 5, 4) + " Z"
        : "M" + fixed(narrow, 4) + " " + fixed(jy, 4) + " L" + fixed(narrow + 5, 4) + " " + fixed(jy, 4)
            + " C" + fixed(narrow + 5 - k, 4) + " " + fixed(jy, 4) + " " + fixed(narrow, 4) + " " + fixed(jy + 5 - k, 4) + " " + fixed(narrow, 4) + " " + fixed(jy + 5, 4) + " Z"
    Rect().background("secondary@0.1").frame(width: width, height: height)
        .mask {
            ZStack(alignment: .topLeading) {
                Rect().background("#FFFFFFFF").cornerRadius(two ? 10 : a[2] / 2).frame(width: a[1], height: a[2]).margin(top: a[0])
                if two {
                    Rect().background("#FFFFFFFF").cornerRadius(10).frame(width: b[1], height: b[2]).margin(top: b[0])
                    Rect().background("#FFFFFFFF").frame(width: 10, height: max(0, joinBottom - joinTop)).margin(top: joinTop)
                    if a[1] == b[1] {
                        Rect().background("#FFFFFFFF").frame(width: 10, height: max(0, joinBottom - joinTop)).margin(leading: a[1] - 10, top: joinTop)
                    } else {
                        Rect().background("#FFFFFFFF").frame(width: 10, height: max(0, topNarrow ? b[0] + 1 - joinTop : joinBottom - jy + 1))
                            .margin(leading: narrow - 10, top: topNarrow ? joinTop : jy - 1)
                        Path(fillet).fill("#FFFFFFFF").frame(width: 5, height: 5).margin(leading: narrow, top: topNarrow ? jy - 5 : jy)
                    }
                }
            }.frame(width: width, height: height)
        }
        .accessibility(role: "none")
}
component MessageSkeletonInk(fits = true, m = nil, w, x, top, skInk, skWaveArea, skWaveAt, skScribble) {
    Rect().frame(width: w, height: 14).opacity(fits ? 1 : 0).animation(m)
        .gradient(type: "shimmer", colors: [color(skInk, 0.28), color(skInk, 0.85)], band: 180, duration: 2.0, within: skWaveArea, at: skWaveAt)
        .mask { Path(skScribble).border("white", 1.5).frame(width: w, height: 14) }
        .offset(x: x, y: top).accessibility(role: "none")
}
let scribble = "M2 7 C12 -1 16 15 26 7 C36 -1 40 15 50 7 C60 -1 64 15 74 7 C84 -1 88 15 98 7 C108 -1 112 15 122 7"
HStack(spacing: 30) {
    ChatListTopicChip(lines: [[0, 120, 20], [20, 70, 20]], width: 120, height: 40)
    ChatListTopicChip(lines: [[0, 120, 20]], width: 120, height: 20)
    ZStack(alignment: .topLeading) { MessageSkeletonInk(w: 124, x: 0, top: 0, skInk: "#3478f6", skWaveArea: [124, 14], skWaveAt: [0, 0], skScribble: scribble) }.frame(width: 124, height: 14)
}.padding(20)
LOOMDOC
for theme in Day Night; do LoomDesktop /tmp/masked-fills.loom --theme $theme --size 470,80 --scale 2 --wait 0.3 --verbose --shot "$OUT/masked-fills-$theme.png"; done

set -euo pipefail
cd ../..
f=Tests/LoomTests/MetalGlassPyramidPassesTests.swift
[ ! -f $f ] || perl -pi -e 's#\b1(\.0)? / 64\b#0.015625#g, s#\b1(\.0)? / 32\b#0.03125#g if /downsampleParameters/' $f
swift build --build-tests 2>&1 | tail -30
.build/debug/LoomPackageTests.xctest "$(.build/debug/LoomPackageTests.xctest --list-tests | grep -E '^LoomToolsPortableTests\.' | sed 's|/.*||' | sort -u | paste -sd,)" 2>&1 | tail -150
