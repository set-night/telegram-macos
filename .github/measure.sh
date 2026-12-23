set -euo pipefail
root=$PWD; out=$root/out; app=$out/app/LoomDesktop
export VK_DRIVER_FILES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
python3 .github/photos.py "$out/photos"; cp .github/photos.loom "$out/photos/"
Xvfb :99 -screen 0 1920x1440x24 -nolisten tcp & export DISPLAY=:99; sleep 2
mkdir -p "$out/shots" "$out/bench"; : > "$out/results.txt"
steps=(); for i in 1 2 3 4 5 6 7 8; do steps+=(--scroll 480,600,0,-600); done; for i in 1 2 3; do steps+=(--scroll 480,600,0,1500); done
for run in 1 2 3 4 5; do
  if (( run % 2 )); then order=(base branch); else order=(branch base); fi
  for side in "${order[@]}"; do
    export LD_LIBRARY_PATH=$out/$side
    for theme in Day Night; do
      for part in top end; do
        [[ $part == top ]] && extra=() || extra=("${steps[@]}")
        /usr/bin/time -f "photos-$part $theme $side %M %U" "$app" "$out/photos/photos.loom" --media "$out/photos/media.json" --theme $theme --size 960x1360 ${extra[@]+"${extra[@]}"} --shot "$out/shots/$part-$theme-$side-$run.png" 2>> "$out/results.txt"
      done
    done
    for scene in chat-fling-live search-typing media-grid-fling sticker-grid-fling; do
      "$app" --bench $scene --frames 240 --json "$out/bench/$scene-$side-$run.json"
    done
  done
done
unset LD_LIBRARY_PATH
python3 - "$out" <<'P'
import collections, filecmp, glob, json, statistics, sys
out = sys.argv[1]; rows = collections.defaultdict(list)
for line in open(out + "/results.txt"):
    p = line.split()
    if len(p) == 5: rows[(p[0] + " " + p[1], p[2])].append((int(p[3]) / 1024, float(p[4])))
for name in sorted({k[0] for k in rows}):
    b, n = rows[(name, "base")], rows[(name, "branch")]
    mb, mn = statistics.median(x[0] for x in b), statistics.median(x[0] for x in n)
    print(f"{name:22} peak MB {mb:7.1f} -> {mn:7.1f} ({(mn / mb - 1) * 100:+.1f}%)  runs {[round(x[0]) for x in b]} {[round(x[0]) for x in n]}  cpu s {statistics.median(x[1] for x in b):.2f} -> {statistics.median(x[1] for x in n):.2f}")
for scene in ["chat-fling-live", "search-typing", "media-grid-fling", "sticker-grid-fling"]:
    v = {s: [json.load(open(f)) for f in sorted(glob.glob(f"{out}/bench/{scene}-{s}-*.json"))] for s in ("base", "branch")}
    med = lambda s, f: statistics.median(f(r) for r in v[s])
    p95 = lambda r: sorted(r["frameMs"])[int(len(r["frameMs"]) * .95)]
    print(f"{scene:22} peak MB {med('base', lambda r: r['peakMegabytes']):.1f} -> {med('branch', lambda r: r['peakMegabytes']):.1f}  cpu ms/frame {med('base', lambda r: r['processMs'] / r['frames']):.2f} -> {med('branch', lambda r: r['processMs'] / r['frames']):.2f}  frame p95 {med('base', p95):.2f} -> {med('branch', p95):.2f}")
same = [filecmp.cmp(f, f.replace("-branch-", "-base-"), shallow=False) for f in glob.glob(out + "/shots/*-branch-*.png")]
print("identical pictures", sum(same), "of", len(same))
P
