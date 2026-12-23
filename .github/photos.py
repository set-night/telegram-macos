import json, os, sys
from PIL import Image, ImageDraw
out = sys.argv[1]; os.makedirs(out + "/media", exist_ok=True)
names = {}
for i in range(60):
    im = Image.new("RGB", (1280, 960)); d = ImageDraw.Draw(im)
    for y in range(0, 960, 8):
        d.rectangle([0, y, 1280, y + 8], fill=((i * 37 + y // 5) % 256, (i * 91 + y // 7) % 256, (i * 53 + 255 - y // 6) % 256))
    for k in range(12):
        x, y, r = (i * 131 + k * 211) % 1280, (i * 71 + k * 167) % 960, 40 + (i * 17 + k * 29) % 120
        d.ellipse([x - r, y - r, x + r, y + r], fill=((k * 60 + i) % 256, (k * 25 + i * 9) % 256, (200 - k * 12) % 256))
    im.save(f"{out}/media/{i}.jpg", quality=85); names[f"photo:{i}"] = f"media/{i}.jpg"
for i in range(3):
    im = Image.new("RGBA", (512, 512), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    for r in range(250, 0, -5): d.ellipse([256 - r, 256 - r, 256 + r, 256 + r], fill=(40 + i * 80, 250 - r, r, 255 - r))
    im.save(f"{out}/media/a{i}.png"); names[f"sticker:{i}"] = f"media/a{i}.png"
json.dump(names, open(out + "/media.json", "w"))
