import importlib.machinery, importlib.util, json, os, pathlib, subprocess, sys, time
loader = importlib.machinery.SourceFileLoader("arena", ".github/arena")
os.environ["ARENA_HOME"] = os.path.abspath(".github")
arena = importlib.util.module_from_spec(importlib.util.spec_from_loader("arena", loader))
loader.exec_module(arena)
root = os.path.abspath("programs")
shard, shards = int(os.environ["SHARD"]), int(os.environ["SHARDS"])
scenes = os.environ["SCENES"].split()[shard::shards]
end = time.time() + 60 * float(os.environ.get("MINUTES", 70))
runs = int(os.environ.get("RUNS", 5))
sides = os.environ.get("SIDES", "main branch").split()
os.makedirs("result", exist_ok=True)
for side in sides: os.chmod(f"{root}/{side}/LoomDesktop", 0o755)
print(open("/proc/cpuinfo").read().split("model name")[1].split("\n")[0], os.cpu_count(), "cores", flush=True)

def once(side, scene):
    folder, out = f"{root}/{side}", pathlib.Path("/tmp/r.json")
    out.unlink(missing_ok=True)
    env = dict(os.environ, LD_LIBRARY_PATH=folder, VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json")
    done = subprocess.run([f"{folder}/LoomDesktop", "--bench", scene, "--json", str(out)], env=env, capture_output=True, text=True, timeout=300)
    if not out.exists(): raise RuntimeError(f"{side} {scene}: {done.stderr[-300:]}")
    return json.loads(out.read_text())

def batch(side, scene):
    reports = [once(side, scene) for _ in range(runs)]
    return {"time": arena.track([round(r["processMs"] / r["frames"], 4) for r in reports], [round(arena.percentile(r["frameMs"], 0.95), 4) for r in reports]),
            "memory": arena.track([round(r["peakMegabytes"], 1) for r in reports])}

longest = 0
for scene in scenes:
    began = time.time()
    if began + longest > end:
        print("SKIPPED", scene, "no time left for 20 full runs", flush=True)
        continue
    try:
        sets = {side: {"time": {"batches": [], "p95": []}, "memory": {"batches": []}} for side in sides}
        order = sides + sides[::-1]
        for side in order:
            for name, data in batch(side, scene).items():
                for key, value in data.items(): sets[side][name][key] += value
        json.dump(sets, open(f"result/{scene}.json", "w"))
        base = sets[sides[0]]
        for side in sides[1:]:
            for name in ("time", "memory"):
                row = arena.compare_track(name, base[name], sets[side][name])
                print(f"RESULT {scene} {side} {name} {row['before']['median']} -> {row['after']['median']} gain {100 * row['gain']:+.1f}% noise {100 * row['noise']:.1f}% p95 {row['before']['p95']} -> {row['after']['p95']} {row['result']}", flush=True)
    except (RuntimeError, subprocess.TimeoutExpired) as error:
        print("FAILED", scene, error, flush=True)
    longest = max(longest, time.time() - began)
