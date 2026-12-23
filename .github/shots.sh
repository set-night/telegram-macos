export ONLY='^(settings.sessions|settings.root|peermedia|stickers.installed|alerts.lockdown|translate|wallet|stars.gift|chatlist.community|qr.studio)'
set -uo pipefail
here=$PWD
work=$RUNNER_TEMP/screens; mkdir -p "$work"
git clone -q --depth 1 -b loom --filter=blob:none https://github.com/TelegramMessenger/telegram-macos "$work/app" || git clone -q --depth 1 -b loom https://github.com/TelegramMessenger/telegram-macos "$work/app"
python3 -m pip install -q --break-system-packages pillow
sed -n '/^#PY/,$p' ../../.github/shots.sh > "$work/draw.py"
cat > "$work/text.loom" <<'LOOM'
import text

func show(value, width, limit) = join(map(text.clusters(value, 13, width, limit) ?? [], c => "[\(c.text)|\(c.index)|\(round(c.x))|\(round(c.width))]"), "")

VStack(spacing: 6, alignment: .leading) {
    Text("space " + show(" ", 1000, 1))
    Text("latin " + show("ab c", 1000, 1))
    Text("hebrew " + show("שלום.", 1000, 1))
    Text("mixed " + show("بيت hi", 1000, 1))
    Text("ligature " + show("office", 1000, 1))
    Text("cut " + show("A long line of text", 60, 1))
    Text("cut hebrew " + show("שלום עולם שלום עולם", 60, 1))
    Text("rtl " + join(map(["abc", "שלום", "a שלום", "שלום a"], v => "\(text.frames(v, 13, 1000)[0].rtl)"), " "))
    Text("empty \(text.measure("", ["name": "Menlo", "size": 12])[0])")
}.padding(12)
LOOM
cat > "$work/shimmer.loom" <<'LOOM'
VStack(spacing: 14, alignment: .leading) {
    Text("Shimmer over a line of text").font(size: 20, weight: "semibold").mask("shimmer")
    Text("Pending over a line of text").font(size: 20, weight: "semibold").mask("pending")
    Text("Thinking over a line of text").font(size: 20, weight: "semibold").mask(["value": "thinking", "period": 1.0])
    Rect().fill("#3390ec").cornerRadius(8).frame(width: 260, height: 24).mask("shimmer")
    Rect().frame(width: 260, height: 40).cornerRadius(12).gradient(type: "shimmer", colors: ["#74839133", "#74839199"], band: 120)
    Rect().frame(width: 260, height: 40).cornerRadius(20).gradient(type: "shimmer", colors: ["#3390ec", "#ffffff99", "#3390ec"], band: 120)
}.padding(20)
LOOM
cat > "$work/ribbon.loom" <<'LOOM'
HStack(spacing: 24) {
    GiftRibbon(text: "gift", colors: ["#ff0000"], glass: false)
    GiftRibbon(text: "glass", colors: ["#ff0000"], glass: true)
    GiftRibbon(text: "glass", colors: [], glass: true)
    GiftRibbon(text: "glass", colors: ["#ff8000", "#8000ff"], glass: true)
}.padding(24).background("#ffffff").gradient(colors: ["#ffcc00", "#00aaff", "#00cc66"], angle: 0)
LOOM
round() {
  swift build -c release --product LoomDesktop 2>&1 | tail -3
  export APP="$(swift build -c release --show-bin-path)/LoomDesktop"
  mkdir -p "$OUT/$1"
  python3 "$work/draw.py" "$here" "$work/app" "$work/set-$1" "$OUT/$1"
  prelude=$(find "$work/set-$1" -name prelude.loom | head -1)
  "$APP" "$work/ribbon.loom" --prelude "$prelude" --icons "$(dirname "$(dirname "$prelude")")/icons" --verbose --theme Day --size 420x120 --scale 2 --shot "$OUT/ribbon-$1.png" > "$OUT/ribbon-$1.txt" 2>&1
}
cat > "$work/conic.loom" <<'LOOM'
HStack(spacing: 20) {
    Rect().frame(width: 90, height: 90).gradient(type: "conic", colors: ["#ffa3e0", "#fff39d", "#81fce0", "#9dccff", "#ffa3e0"], center: [0.5, 0.5], startAngle: 0)
    Rect().frame(width: 90, height: 90).gradient(type: "conic", colors: ["#ffa3e0", "#fff39d", "#81fce0", "#9dccff", "#ffa3e0"], center: [0.5, 0.5], startAngle: 0).mask(path: "M45 5A40 40 0 1 1 44.9 5Z", stroke: 6)
}.padding(20)
LOOM
(cd ../.. && swift test --filter LoomToolsPortableTests) > "$OUT/tools.txt" 2>&1
round after
"$APP" "$work/conic.loom" --theme Day --size 260x130 --scale 2 --shot "$OUT/conic.png"
"$APP" "$work/text.loom" --theme Day --size 900x320 --scale 1.5 --shot "$OUT/text.png"
"$APP" "$work/shimmer.loom" --theme Day --size 340x330 --scale 2 --wait 0.8 --shot "$OUT/shimmer.png"
LOOM_GLASS=flat ONLY='stars.gift.add_message|stars.gift.preview' round after-flat
git fetch -q --depth 1 https://github.com/TelegramMessenger/Loom 317d73534a030f9deb0f9f7b70871f599160a38e
rm -r Sources && git checkout -q FETCH_HEAD -- Sources
round before
LOOM_GLASS=flat ONLY='stars.gift.add_message|stars.gift.preview' round before-flat
cd "$OUT"
for f in after/all/*.png; do b="before/all/${f##*/}"; if cmp -s "$f" "$b"; then rm "$f" "$b"; fi; done
ls after/all | wc -l
rm -r after/sheets before/sheets
exit 0
#PY
import collections, concurrent.futures as cf, importlib.util, json, os, pathlib, re, shutil, subprocess, sys, time
here, app, out, pics = map(pathlib.Path, sys.argv[1:5])
spec = importlib.util.spec_from_file_location("sync", here / "sync-fixtures.py")
sync = importlib.util.module_from_spec(spec); spec.loader.exec_module(sync)
folders = {}
for mock in sorted(app.glob("packages/*/Sources/*/Loom/*.mock.json")):
    folders[mock.parts[-5] if mock.parts[-5] != "Sources" else mock.parts[-4]] = mock.parent
def closure(root, screens):
    found = {}
    for name, folder in folders.items():
        for file in folder.rglob("*"):
            if file.is_file() and file.suffix in (".loom", ".json", ".svg") and not file.name.endswith(".test.loom"):
                found[f"{name}/{file.relative_to(folder)}"] = file.read_text(encoding="utf-8")
    return found
sync.closure = closure
sys.argv = ["sync", str(app), str(out), "all=x"]
sync.main()
if not os.environ.get("APP"): sys.exit()
jobs = []
only = re.compile(os.environ.get("ONLY") or ".")
for mock in sorted((out / "fixtures").glob("*/*.mock.json")):
    screen = mock.with_name(mock.name.replace(".mock.json", ".loom"))
    if not screen.exists() or not only.search(screen.stem): continue
    try: names = list(json.loads(mock.read_text()).get("scenarios", {}))
    except Exception as e: print("bad", mock, e); continue
    odd = [n for n in names if re.search("rtl|arab|hebrew|long", n, re.I)]
    chosen = [None] if len(json.loads(mock.read_text()).get("state", {})) or not names else []
    for n in names + odd[:1]:
        if n not in chosen and (len(chosen) < 3 or n in odd[:1]): chosen.append(n)
    for i, scenario in enumerate(chosen):
        jobs.append((screen, scenario, "Day"))
        if i == 0: jobs.append((screen, scenario, "Night"))
first = re.compile("gift|collectible|channel.inactive|chatlist.community|chat.article.preview|qr.studio")
jobs.sort(key=lambda j: not first.search(j[0].stem))
def draw(job):
    screen, scenario, theme = job
    name = f"{screen.parent.name}__{screen.stem}__{scenario or 'state'}__{theme}".replace("/", "-").replace(" ", "-")
    png = pics / "all" / f"{name}.png"
    args = [os.environ["APP"], str(screen), "--shot", str(png), "--theme", theme, "--verbose", "--scale", "1.5", "--wait", "0.7"] + (["--scenario", scenario] if scenario else [])
    began = time.time()
    try:
        run = subprocess.run(args, capture_output=True, text=True, timeout=90, errors="replace")
        log, code = run.stderr[-20000:], run.returncode
    except subprocess.TimeoutExpired as e: log, code = "timeout", -1
    return name, code, log, round(time.time() - began, 1), png.exists()
(pics / "all").mkdir(parents=True, exist_ok=True); (pics / "sheets").mkdir(exist_ok=True)
print(len(jobs), "pictures", flush=True)
results, stop = [], time.time() + 24 * 60
with cf.ThreadPoolExecutor(5) as pool:
    for done in pool.map(lambda j: draw(j) if time.time() < stop else (str(j), -2, "skipped", 0, False), jobs):
        results.append(done)
        if len(results) % 100 == 0: print(len(results), flush=True)
json.dump(results, open(pics / "results.json", "w"), ensure_ascii=False)
seen = collections.defaultdict(set)
for name, code, log, _, ok in results:
    if not ok or code: seen[f"FAILED {code} {log.strip().splitlines()[-1][:220] if log.strip() else ''}"].add(name)
    for line in log.splitlines(): seen[line[:220]].add(name.split("__")[1])
with open(pics / "log.txt", "w") as f:
    for line, names in sorted(seen.items(), key=lambda x: -len(x[1])): f.write(f"{len(names)}\t{line}\t{' '.join(sorted(names)[:6])}\n")
from PIL import Image, ImageDraw
for theme in ("Day", "Night"):
    files = [pics / "all" / f"{r[0]}.png" for r in results if r[4] and r[0].endswith("__" + theme)]
    W, H, sheet, x, y, row, n = 1960, 1900, None, 0, 0, 0, 0
    def flush():
        global sheet, n
        if sheet: sheet.save(pics / "sheets" / f"{theme}-{n:03}.jpg", quality=82); n += 1
        sheet = None
    for file in files:
        try: im = Image.open(file).convert("RGB")
        except Exception: continue
        im.thumbnail((480, 600))
        if sheet and x + im.width > W: x, y, row = 0, y + row + 24, 0
        if not sheet or y + im.height + 18 > H:
            flush(); sheet, x, y, row = Image.new("RGB", (W, H), (255, 0, 255)), 0, 0, 0
        ImageDraw.Draw(sheet).text((x + 2, y + 2), "__".join(file.stem.split("__")[1:3])[:76], fill=(255, 255, 255))
        sheet.paste(im, (x, y + 16)); x += im.width + 10; row = max(row, im.height)
    flush()
