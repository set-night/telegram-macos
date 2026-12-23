import os, re, subprocess
from concurrent.futures import ThreadPoolExecutor
root = os.path.abspath("programs")
six = ["chat-stream-burst", "chat-fling-live", "search-typing", "media-grid-fling", "sticker-grid-fling", "media-grid-zoom"]
others = "search-results-fling emoji-picker-fling emoji-search-morph modal-over-list theme-switch window-resize sidebar-drag-reflow everything-window chat-history-prepend chat-selection chat-glass-chrome chat-context-menu chat-rich-text chat-albums-loading voice-playback media-viewer-morph profile-parallax stories-collapse nested-cards chatlist-animated-rows push-while-streaming player-morph-glass gift-grid-live chat-emoji-wall chatlist-live chatlist-reorder chatlist-folders chatlist-hover-sweep still-spinner".split()
for f in os.listdir(root):
    os.chmod(f"{root}/{f}/LoomDesktop", 0o755)

def count(job):
    side, scene, frames = job
    folder, out = f"{root}/{side}", f"/tmp/{side}.{scene}.{frames}"
    env = dict(os.environ, LD_LIBRARY_PATH=folder, SWIFT_DETERMINISTIC_HASHING="1", VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json")
    args = ["valgrind", "--tool=callgrind", f"--callgrind-out-file={out}.cg", "--dump-before=loom_bench_mark", f"{folder}/LoomDesktop",
            "--bench", scene, "--frames", str(frames), "--json", f"{out}.json", "--shot", f"{out}.png", "--size", "960x1360"] + ["--wait", "0"] * (frames + 60)
    done = subprocess.run(args, env=env, capture_output=True, text=True, timeout=3000)
    try:
        total = re.search(r"^totals: (\d+)", open(f"{out}.cg.2").read(), re.M).group(1)
    except (OSError, AttributeError):
        total = f"failed {done.returncode} {done.stderr[-200:]!r}"
    for f in os.listdir("/tmp"):
        if f.startswith(os.path.basename(out) + "."):
            os.remove(f"/tmp/{f}")
    print(f"COUNT {scene} {side} {frames} {total}", flush=True)

shard, shards = int(os.environ.get("SHARD", 0)), int(os.environ.get("SHARDS", 1))
jobs = [(scene, 240, ("main", "paint", "branch")) for scene in six] + [(scene, 60, ("main", "branch")) for scene in six + others]
jobs = [(side, scene, frames) for scene, frames, sides in jobs[shard::shards] for side in sides]
with ThreadPoolExecutor(4) as pool:
    list(pool.map(count, jobs))
