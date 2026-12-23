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
let circle = "M23 0 C35.7025 0 46 10.2975 46 23 C46 35.7025 35.7025 46 23 46 C10.2975 46 0 35.7025 0 23 C0 10.2975 10.2975 0 23 0"
let header = ["size": 50, "passes": [["k": "all", "colors": ["#34C76F", "#3DA1FD"], "lw": 2, "path": circle, "w": 46, "h": 46, "x": 2, "y": 2]], "dashEnd": 0.0333, "count": 30, "step": 11.988,
    "dash": ["colors": ["#34C76F", "#3DA1FD"], "path": circle, "lw": 2, "w": 46, "h": 46, "x": 2, "y": 2]]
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
    ReceiveAddressRing(ring: ring, g: ["size": 12.8, "tracking": 1.2, "offset": 104, "inset": 0], moving: false, anchor: "center", lineLimit: 1)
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
