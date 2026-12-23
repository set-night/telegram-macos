# perf in a window, counted only between loom_bench_mark (frame 0) and Bench.measured(): after that the program draws 600 more frames for settled memory.
import collections, glob, gzip, json, os, re, statistics, subprocess, time
root = os.path.abspath("programs/main")
program = root + "/LoomDesktop"
os.chmod(program, 0o755)
env = dict(os.environ, LD_LIBRARY_PATH=root, VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json")
shard, shards = int(os.environ["SHARD"]), int(os.environ["SHARDS"])
scenes = os.environ["SCENES"].split()
grids = [s for s in scenes if s in ("emoji-picker-fling", "sticker-grid-fling")]
scenes = grids[shard::shards] + [s for s in scenes if s not in grids][shard::shards]
stop = time.time() + 64 * 60
perf = sorted(glob.glob("/usr/lib/linux-tools*/**/perf", recursive=True))[-1]
print(open("/proc/cpuinfo").read().split("model name")[1].split("\n")[0], os.cpu_count(), "cores,", perf, flush=True)
kinds = [("kernel", r"\[kernel|\[vdso|\[guest|\.ko$"), ("driver", r"libvulkan_lvp|libgallium|libLLVM"), ("gpui", r"libloom_gpui"), ("loom", r"LoomDesktop"),
         ("shaders", r"\[JIT\]|\[unknown\]|//anon|\[anon|memfd|perf-\d+|\[heap\]|deleted"), ("system", r".")]
def kind(dso): return next(k for k, p in kinds if re.search(p, dso))

table = [l.split() for l in subprocess.run(["nm", program], capture_output=True, text=True).stdout.splitlines()]
place = {l[-1]: int(l[0], 16) for l in table if len(l) == 3}
segments = [l.split() for l in subprocess.run(["readelf", "-lW", program], capture_output=True, text=True).stdout.splitlines() if l.strip().startswith("LOAD")]
def offset(v): return next(v - int(s[2], 16) + int(s[1], 16) for s in segments if int(s[2], 16) <= v < int(s[2], 16) + int(s[4], 16))
begin = offset(place["loom_bench_mark"])
end = offset(next(v for s, v in place.items() if re.match(r"\$s11LoomDesktop5BenchC8measured.*F$", s)))
probes = False
try:
    where = next(p for p in ("/sys/kernel/tracing", "/sys/kernel/debug/tracing") if os.path.exists(p + "/uprobe_events"))
    with open(where + "/uprobe_events", "w") as f: f.write(f"p:loom/first {program}:{begin:#x}\np:loom/last {program}:{end:#x}\n")
    probes = True
except Exception as error: print("NO PROBES", repr(error), flush=True)

def report(path):
    r = json.load(open(path))
    late = sorted(r["frameMs"])
    return {"cpu": r["processMs"] / r["frames"], "p95": late[min(len(late) - 1, int(0.95 * len(late)))], "frames": r["frames"], "wall": r["wallMs"], "peak": r["peakMegabytes"]}

def plain(scene):
    if os.path.exists("/tmp/r.json"): os.remove("/tmp/r.json")
    subprocess.run([program, "--bench", scene, "--json", "/tmp/r.json"], env=env, capture_output=True, text=True, timeout=300)
    return report("/tmp/r.json")

RATE = 4999
ways = ([["-e", "loom:first", "-e", "loom:last", "-e", f"cpu-clock/freq={RATE}/"], ["-F", str(RATE), "-e", "loom:first", "-e", "loom:last", "-e", "cpu-clock"]] if probes else []) + [["-F", str(RATE), "-e", "cpu-clock"]]
way = None

def samples(scene, events):
    for p in ("/tmp/p.data", "/tmp/r.json"):
        if os.path.exists(p): os.remove(p)
    done = subprocess.run([perf, "record", "-q", "-N", "-g", "-o", "/tmp/p.data"] + events + ["--", program, "--bench", scene, "--json", "/tmp/r.json"], env=env, capture_output=True, text=True, timeout=400)
    if not os.path.exists("/tmp/p.data") or not os.path.exists("/tmp/r.json"): raise RuntimeError("perf record: " + done.stderr[-500:])
    got, marks, now, chain = [], {}, None, []
    run = subprocess.Popen([perf, "script", "-i", "/tmp/p.data", "--no-inline", "-F", "comm,tid,time,event,ip,sym,dso"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace")
    def close():
        if now and now[2].startswith("cpu-clock"): got.append((now[1], now[0], chain))
    for line in run.stdout:
        line = line.rstrip()
        if not line: continue
        if line[0] in " \t" and (m := re.match(r"\s+([0-9a-f]+) (.*) \((.*)\)$", line)):
            chain.append((re.sub(r"\+0x[0-9a-f]+$", "", m[2]), m[3]))
            continue
        m = re.match(r"\s*(.+?)\s+(\d+)\s+([\d.]+):\s+(?:\d+\s+)?(\S+):(?:\s|$)", line)
        if not m: continue
        close()
        now, chain = (m[1], float(m[3]), m[4]), []
        if now[2].startswith("loom:"): marks.setdefault(now[2], []).append(now[1])
    close()
    if not got: raise RuntimeError("perf script: " + run.stderr.read()[-500:])
    return got, marks, report("/tmp/r.json")

def measured(scene):
    global way
    for i, events in enumerate(ways if way is None else [way]):
        try: got, marks, r = samples(scene, events)
        except RuntimeError as error:
            print("WAY", i, "failed", error, flush=True)
            continue
        if "loom:first" in marks and "loom:last" in marks:
            a, b = marks["loom:first"][0], marks["loom:last"][0]
        elif i == len(ways) - 1 or events is ways[-1]:
            need, a, b = r["cpu"] * r["frames"] / 1000 * RATE, None, None
            print("NO MARKS", scene, "whole process", len(got), "needed", round(need), flush=True)
            a, b = -1, 1e18
        else:
            print("WAY", i, "gave no marks", marks, flush=True)
            continue
        inside = [g for g in got if a <= g[0] <= b]
        ratio = len(inside) / RATE * 1000 / r["frames"] / r["cpu"]
        if way is None:
            print("WAY", i, {k: len(v) for k, v in marks.items()}, f"samples cover {ratio:.2f} of processMs", flush=True)
            if not 0.6 < ratio < 1.6 and events is not ways[-1]: continue
        way = events
        return inside, len(got), r
    raise RuntimeError("no way to record")

for scene in scenes:
    if time.time() > stop:
        print("SKIPPED", scene, flush=True)
        continue
    try:
        bare = [plain(scene) for _ in range(2)]
        stacks, runs = collections.Counter(), []
        for _ in range(3 if scene in grids else 2):
            inside, everything, r = measured(scene)
            runs.append(dict(r, samples=len(inside), all=everything, sampled=len(inside) / RATE * 1000 / r["frames"]))
            for _, comm, chain in inside: stacks[(comm,) + tuple(f"{kind(d)}|{s}" for s, d in chain)] += 1
        total = sum(stacks.values())
        where, thread, top = collections.Counter(), collections.Counter(), collections.Counter()
        for stack, n in stacks.items():
            leaf = stack[1] if len(stack) > 1 else "shaders|?"
            where[leaf.split("|")[0]] += n
            thread[re.sub(r"[-:]?\d+$", "", stack[0]) + "/" + leaf.split("|")[0]] += n
            top[leaf] += n
        with gzip.open(f"result/{scene}.json.gz", "wt") as f: json.dump({"scene": scene, "bare": bare, "perf": runs, "stacks": [[n, *s] for s, n in stacks.items()]}, f)
        print("SHARE", scene, f"cpu {statistics.median(b['cpu'] for b in bare):.2f} ms p95 {statistics.median(b['p95'] for b in bare):.2f} with perf {[round(r['cpu'], 2) for r in runs]} sampled {[round(r['sampled'], 2) for r in runs]}",
              " ".join(f"{k} {100 * where[k] / total:.1f}" for k, _ in kinds), flush=True)
        print("  THREADS", " ".join(f"{k} {100 * v / total:.1f}" for k, v in thread.most_common(9)), flush=True)
        for k, v in top.most_common(8): print(f"  TOP {100 * v / total:.1f} {k[:140]}", flush=True)
    except Exception as error: print("FAILED", scene, repr(error)[:600], flush=True)
