import os, subprocess
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageChops
root = os.path.abspath("programs")
six = ["chat-stream-burst", "chat-fling-live", "search-typing", "media-grid-fling", "sticker-grid-fling", "media-grid-zoom"]
others = "search-results-fling emoji-picker-fling emoji-search-morph modal-over-list theme-switch window-resize sidebar-drag-reflow everything-window chat-history-prepend chat-selection chat-glass-chrome chat-context-menu chat-rich-text chat-albums-loading voice-playback media-viewer-morph profile-parallax stories-collapse nested-cards chatlist-animated-rows push-while-streaming player-morph-glass gift-grid-live chat-emoji-wall chatlist-live chatlist-reorder chatlist-folders chatlist-hover-sweep still-spinner".split()
for f in os.listdir(root):
    os.chmod(f"{root}/{f}/LoomDesktop", 0o755)

def shot(side, scene, step, theme):
    folder, out = f"{root}/{side}", f"/tmp/{side}.{scene}.{step}.{theme}"
    env = dict(os.environ, LD_LIBRARY_PATH=folder, SWIFT_DETERMINISTIC_HASHING="1", VK_DRIVER_FILES="/usr/share/vulkan/icd.d/lvp_icd.json")
    if theme == "Night":
        env["LOOM_NIGHT"] = "1"
    subprocess.run([f"{folder}/LoomDesktop", "--bench", scene, "--frames", "240", "--json", out + ".json", "--shot", out + ".png"] + ["--wait", "0"] * step,
                   env=env, check=True, capture_output=True, timeout=900)
    image = Image.open(out + ".png").convert("RGBA")
    image.load()
    os.remove(out + ".png")
    return image

def compare(job):
    scene, step, theme = job
    try:
        a, b = (shot(side, scene, step, theme) for side in ("main", "branch"))
    except Exception as error:
        return print(f"PICTURE {scene} {step} {theme} FAILED {error!r}"[:300], flush=True)
    if a.size != b.size:
        return print(f"PICTURE {scene} {step} {theme} SIZE {a.size} {b.size}", flush=True)
    worst = max(high for _, high in ImageChops.difference(a, b).getextrema())
    count = sum(1 for p in ImageChops.difference(a, b).getdata() if any(p)) if worst else 0
    colors = len(set(a.resize((64, 64)).getdata()))
    print(f"PICTURE {scene} {step} {theme} " + (f"DIFFERENT {count} pixels, worst {worst}" if worst else "identical") + f" {a.size[0]}x{a.size[1]} colors {colors}", flush=True)

jobs = [(scene, step, theme) for scene in six for step in (31, 150, 230) for theme in ("Day", "Night")]
jobs += [(scene, 120, theme) for scene in others for theme in ("Day", "Night")]
if os.environ.get("SIX"):
    jobs = [job for job in jobs if job[0] in six]
with ThreadPoolExecutor(3) as pool:
    list(pool.map(compare, jobs))
