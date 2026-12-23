# Callgrind of the bench interval only: from loom_bench_mark (frame 0) to Bench.measured(), the same interval as processMs.
import collections, gzip, json, os, re, subprocess
from concurrent.futures import ThreadPoolExecutor
root = os.path.abspath("programs/main")
program = root + "/LoomDesktop"
os.chmod(program, 0o755)
scenes = os.environ["SCENES"].split()
frames = int(os.environ.get("FRAMES", 240))
os.makedirs("result", exist_ok=True)
symbols = [l.split()[-1] for l in subprocess.run(["nm", program], capture_output=True, text=True).stdout.splitlines()]
end = next(s for s in symbols if re.match(r"\$s11LoomDesktop5BenchC8measured.*F$", s))
print("end mark", end, flush=True)

def load(path):
    names, objs = {}, {}
    own, calls, lib = collections.Counter(), collections.Counter(), {}
    edges, times = collections.defaultdict(collections.Counter), collections.defaultdict(collections.Counter)
    instr, sites = collections.Counter(), {}
    fn = ob = pending = None
    count = 0
    def ref(table, text):
        m = re.match(r"\((\d+)\)(?: (.*))?$", text)
        if not m: return text
        if m[2] is not None: table[m[1]] = m[2]
        return table.get(m[1], "?" + m[1])
    for line in open(path, errors="replace"):
        line = line.rstrip("\n")
        if not line: continue
        if line[0] in "0123456789+-*":
            at, _, cost = line.partition(" ")
            cost = int(cost or 0)
            if pending:
                edges[pending][fn] += cost
                times[pending][fn] += count
                if ob and "LoomDesktop" in ob:
                    site = sites.setdefault(at, {}).setdefault(pending, [0, 0])
                    site[0] += count
                    site[1] += cost
                pending = None
            else:
                own[fn] += cost
                if ob and "LoomDesktop" in ob: instr[at] += cost
        elif line.startswith("fn="):
            fn = ref(names, line[3:])
            lib.setdefault(fn, ob)
        elif line.startswith("cfn="): called = ref(names, line[4:])
        elif line.startswith("calls="):
            pending, count = called, int(line[6:].split()[0])
            calls[called] += count
        elif line.startswith("ob="): ob = ref(objs, line[3:])
        elif line.startswith("cob="): ref(objs, line[4:])
    return own, edges, times, calls, lib, instr, sites

def profile(scene):
    out = f"/tmp/{scene}"
    env = dict(os.environ, LD_LIBRARY_PATH=root, SWIFT_DETERMINISTIC_HASHING="1", VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json")
    args = ["valgrind", "--tool=callgrind", f"--callgrind-out-file={out}.cg", "--dump-before=loom_bench_mark", f"--dump-before={end}",
            "--dump-instr=yes", "--dump-line=no", "--compress-pos=no", program,
            "--bench", scene, "--frames", str(frames), "--json", out + ".json", "--shot", out + ".png", "--size", "960x1360"] + ["--wait", "0"] * (frames + 60)
    try:
        done = subprocess.run(args, env=env, capture_output=True, text=True, timeout=4000)
    except subprocess.TimeoutExpired:
        print("FAILED", scene, "timeout", flush=True)
        return
    path = out + ".cg.2"
    if not os.path.exists(path):
        print("FAILED", scene, done.returncode, [f for f in os.listdir("/tmp") if f.startswith(scene + ".")], done.stderr[-600:], flush=True)
        return
    head = [l.strip() for l in open(path, errors="replace").readlines()[:14] if l.startswith(("desc: Trigger", "positions", "part"))]
    own, edges, times, calls, lib, instr, sites = load(path)
    total = sum(own.values())
    whole = collections.Counter(own)
    for callee, callers in edges.items():
        for caller, cost in callers.items():
            if callee != caller: whole[caller] += cost
    names = {k for k in whole if whole[k] > total / 200000}
    data = {"scene": scene, "frames": frames, "total": total, "own": {k: own[k] for k in names}, "whole": {k: whole[k] for k in names},
            "calls": {k: calls[k] for k in names}, "lib": {k: (lib.get(k) or "").split("/")[-1] for k in names},
            "from": {k: {c: v for c, v in edges[k].items() if v > total / 200000} for k in names if k in edges},
            "times": {k: dict(times[k]) for k in names if k in times}, "instr": instr, "sites": sites}
    with gzip.open(f"result/{scene}.json.gz", "wt") as f: json.dump(data, f)
    print("DONE", scene, total, round(total / frames / 1e6, 2), "M/frame", head, flush=True)
    for f in os.listdir("/tmp"):
        if f.startswith(scene + "."): os.remove("/tmp/" + f)

def safe(scene):
    try: profile(scene)
    except Exception as error: print("FAILED", scene, repr(error), flush=True)

with ThreadPoolExecutor(4) as pool: list(pool.map(safe, scenes))
