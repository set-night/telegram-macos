set -euo pipefail
chmod +x out/app/LoomDesktop; mkdir -p control out/copy; cp out/base/libloom_gpui.so out/copy/
export VK_DRIVER_FILES=$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)
Xvfb :99 -screen 0 1920x1440x24 -nolisten tcp & export DISPLAY=:99; sleep 2
sides=(base copy branch)
for round in $(seq 0 11); do
  for scene in chat-fling-live search-typing media-grid-fling sticker-grid-fling; do
    for i in 0 1 2; do
      side=${sides[$(((round + i) % 3))]}
      LD_LIBRARY_PATH=$PWD/out/$side out/app/LoomDesktop --bench $scene --frames 240 --json control/$scene-$side-$round.json
    done
  done
done
python3 - <<'P'
import glob, json, random, statistics as st
random.seed(1)
def load(scene, side): return [json.load(open(f"control/{scene}-{side}-{r}.json")) for r in range(12)]
measures = {"cpu ms/frame": lambda r: r["processMs"] / r["frames"], "frame mean ms": lambda r: st.mean(r["frameMs"]), "frame p95 ms": lambda r: sorted(r["frameMs"])[228], "peak MB": lambda r: r["peakMegabytes"]}
for scene in ["chat-fling-live", "search-typing", "media-grid-fling", "sticker-grid-fling"]:
    runs = {s: load(scene, s) for s in ("base", "copy", "branch")}
    for name, f in measures.items():
        v = {s: [f(r) for r in runs[s]] for s in runs}
        def change(s):
            d = [(b / a - 1) * 100 for a, b in zip(v["base"], v[s])]
            boot = sorted(st.median(random.choices(d, k=12)) for _ in range(4000))
            return f"{st.median(d):+.2f}% [{boot[100]:+.2f}, {boot[3899]:+.2f}]"
        print(f"{scene:20} {name:14} base {st.median(v['base']):8.3f}  copy {change('copy'):28} branch {change('branch')}")
P
