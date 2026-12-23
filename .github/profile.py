import collections, gzip, json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, ".github")
from cg import load
root = os.path.abspath("programs/main")
os.chmod(root + "/LoomDesktop", 0o755)
scenes = os.environ["SCENES"].split()
frames = int(os.environ.get("FRAMES", 120))
os.makedirs("result", exist_ok=True)

def profile(scene):
    out = f"/tmp/{scene}"
    env = dict(os.environ, LD_LIBRARY_PATH=root, SWIFT_DETERMINISTIC_HASHING="1", VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json")
    args = ["valgrind", "--tool=callgrind", f"--callgrind-out-file={out}.cg", "--dump-before=loom_bench_mark", root + "/LoomDesktop",
            "--bench", scene, "--frames", str(frames), "--json", out + ".json", "--shot", out + ".png", "--size", "960x1360"] + ["--wait", "0"] * (frames + 60)
    done = subprocess.run(args, env=env, capture_output=True, text=True, timeout=4000)
    path = out + ".cg.2"
    if not os.path.exists(path):
        print("FAILED", scene, done.returncode, done.stderr[-400:], flush=True)
        return
    own, edges, calls, lib = load(path)
    total = sum(own.values())
    whole = collections.Counter(own)
    for caller, callees in edges.items():
        for callee, cost in callees.items():
            if callee != caller: whole[caller] += cost
    keep = {k for k, _ in own.most_common(400)} | {k for k, _ in whole.most_common(900)}
    into = collections.defaultdict(dict)
    for caller, callees in edges.items():
        for callee, cost in callees.items():
            if callee in keep and cost > total / 2000: into[callee][caller] = cost
    data = {"scene": scene, "frames": frames, "total": total, "own": {k: own[k] for k in keep}, "whole": {k: whole[k] for k in keep},
            "calls": {k: calls[k] for k in keep}, "lib": {k: (lib.get(k) or "").split("/")[-1] for k in keep}, "from": into}
    with gzip.open(f"result/{scene}.json.gz", "wt") as f: json.dump(data, f)
    print("DONE", scene, total, flush=True)
    for f in os.listdir("/tmp"):
        if f.startswith(scene + "."): os.remove("/tmp/" + f)

with ThreadPoolExecutor(4) as pool:
    list(pool.map(profile, scenes))
