import json, os, statistics, subprocess, sys
root = os.path.abspath("programs")
scenes = ["chat-stream-burst", "chat-fling-live", "search-typing", "media-grid-fling", "sticker-grid-fling", "media-grid-zoom"]
frames, rounds = 240, 6
print(open("/proc/cpuinfo").read().split("model name")[1].split("\n")[0], os.cpu_count(), "cores", flush=True)

def run(side, scene, window):
    folder = f"{root}/{side}"
    env = dict(os.environ, LD_LIBRARY_PATH=folder, VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json", SWIFT_DETERMINISTIC_HASHING="1")
    args = [f"{folder}/LoomDesktop", "--bench", scene, "--frames", str(frames), "--json", "/tmp/r.json"]
    if not window:
        args += ["--shot", "/tmp/r.png"] + ["--wait", "0"] * (frames + 60)
    subprocess.run(args, env=env, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600)
    r = json.load(open("/tmp/r.json"))
    ordered = sorted(r["frameMs"])
    return r["processMs"] / frames, r["peakMegabytes"], ordered[int(len(ordered) * 0.95)]

for f in os.listdir(root):
    os.chmod(f"{root}/{f}/LoomDesktop", 0o755)
for window in (False, True):
    print("window" if window else "no window", flush=True)
    for scene in scenes:
        results = {"main": [], "branch": []}
        for r in range(rounds):
            for side in (("main", "branch"), ("branch", "main"))[r % 2]:
                results[side].append(run(side, scene, window))
        def column(side, i): return [x[i] for x in results[side]]
        a, b = (statistics.median(column(s, 0)) for s in ("main", "branch"))
        spread = max((max(column(s, 0)) - min(column(s, 0))) / statistics.median(column(s, 0)) for s in ("main", "branch"))
        pa, pb = (statistics.median(column(s, 2)) for s in ("main", "branch"))
        ma, mb = (statistics.median(column(s, 1)) for s in ("main", "branch"))
        print(f"RESULT {scene} cpu {a:.3f} -> {b:.3f} ms/frame {100 * (b - a) / a:+.1f}% spread {100 * spread:.1f}% | layout+paint p95 {pa:.3f} -> {pb:.3f} | peak {ma:.1f} -> {mb:.1f} MB", flush=True)
