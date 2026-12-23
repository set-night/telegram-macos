import glob, os, sys
import numpy as np
root = sys.argv[1]
def load(side, name):
    raw = open(f"{root}/{side}/{name}.rgba", "rb").read()
    width = int.from_bytes(raw[:4], "little")
    return np.frombuffer(raw[4:], np.uint8).reshape(-1, width, 4)[..., [2, 1, 0]].astype(np.float64)
def compare(a, b):
    d = np.abs(a - b).max(axis=2)
    ys, xs = np.nonzero(d)
    place = f"x {xs.min()}-{xs.max()} y {ys.min()}-{ys.max()}" if len(xs) else "-"
    return d, int(d.max()), len(xs), place
names = sorted(os.path.basename(p)[:-7] for p in glob.glob(f"{root}/main/*.glyphs"))
bad = 0
for name in names:
    lines = [list(map(float, l.split())) for l in open(f"{root}/branch/{name}.glyphs")]
    shots = {(side, kind): load(side, f"{name}.{kind}") for side in ("main", "branch") for kind in ("paint", "single", "base", "again", "swapped", "covered")}
    for kind in ("single", "base"):
        if (shots["main", kind] != shots["branch", kind]).any(): bad += 1; print("CONTROL", name, kind, "differs between the builds")
    for side in ("main", "branch"):
        if (shots[side, "paint"] != shots[side, "again"]).any(): bad += 1; print("CONTROL", name, side, "is not repeatable")
    exact = shots["branch", "base"].copy()
    steps = np.zeros(exact.shape[:2], int)
    uneven = 0
    for i, (emoji, r, g, b, _) in enumerate(lines):
        black, white = load("branch", f"{name}.black{i}"), load("branch", f"{name}.white{i}")
        alpha = 255 - (white - black)
        uneven = max(uneven, int((alpha.max(axis=2) - alpha.min(axis=2)).max()))
        alpha = np.median(alpha, axis=2, keepdims=True)
        light = black if emoji else np.array([r, g, b]) * alpha
        exact = light + exact * (1 - alpha / 255)
        steps += alpha[..., 0] > 0
    reference = shots["branch", "single"]
    print(f"LINE {name} glyphs {len(lines)} overlap up to {steps.max()} pixels with 4+ {int((steps >= 4).sum())} alpha uneven {uneven}")
    for title, a, b in (("main -> branch", shots["main", "paint"], shots["branch", "paint"]), ("one by one -> main", reference, shots["main", "paint"]), ("one by one -> branch", reference, shots["branch", "paint"]),
                        ("one by one -> two glyphs swapped", reference, shots["branch", "swapped"]), ("one by one -> background last", reference, shots["branch", "covered"])):
        d, largest, count, place = compare(a, b)
        few, many = d[steps < 4], d[steps >= 4]
        print(f"  DIFF {title}: max {largest} pixels {count} place {place} | up to 3 glyphs: max {int(few.max())} | 4+: max {int(many.max()) if many.size else 0}")
    for title, shot in (("main", shots["main", "paint"]), ("branch", shots["branch", "paint"]), ("one by one", reference)):
        error = np.abs(shot - exact).max(axis=2)
        by = " ".join(f"{n}:{error[steps == n].max():.2f}" for n in range(steps.max() + 1) if (steps == n).any())
        print(f"  EXACT {title}: max {error.max():.3f} mean {error[steps > 0].mean():.4f} above half a level per step {max(0, (error - 0.5 * steps).max()):.3f} | largest by number of glyphs {by}")
kinds = ["one-style", "one-style-emoji", "four-styles-one-colour", "four-styles", "four-styles-emoji"]
for kind in kinds:
    for side in ("day", "night"):
        totals, outside = {}, 0
        for path in sorted(glob.glob(f"{root}/main/seed?-{kind}.{side}.paint.rgba")):
            name = os.path.basename(path)[:-11]
            main, branch, single = load("main", name + ".paint"), load("branch", name + ".paint"), load("branch", name + ".single")
            if (single != load("main", name + ".single")).any(): bad += 1; print("CONTROL", name, "single differs between the builds")
            mask = (load("branch", name + ".emoji") != load("branch", name + ".nothing")).any(axis=2)
            outside += int(((np.abs(main - branch).max(axis=2) > 2) & ~mask).sum())
            for title, a, b in (("main -> branch", main, branch), ("one by one -> main", single, main), ("one by one -> branch", single, branch)):
                d, largest, count, place = compare(a, b)
                totals.setdefault(title, []).append((largest, count, int((d > 1).sum()), int((d > 2).sum())))
        for title, rows in totals.items():
            print(f"SEEDS {kind} {side} {title}: pages {len(rows)} max {max(r[0] for r in rows)} pixels {sum(r[1] for r in rows)} above 1: {sum(r[2] for r in rows)} above 2: {sum(r[3] for r in rows)}")
        print(f"SEEDS {kind} {side} main -> branch above 2 and not under an emoji: {outside}")
print("CONTROLS", "failed" if bad else "ok", bad)
