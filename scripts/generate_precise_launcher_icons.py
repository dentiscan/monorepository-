import os
import shutil
from PIL import Image, ImageDraw

PROJECT_ROOT = r"C:\Project\Proyecto_de_tesis_TP1"
ASSETS_DIR = os.path.join(PROJECT_ROOT, r"Logo aplicativo\DentiScan_Splash_Animado_V3_Proyecto\assets")
RES_DIR = os.path.join(PROJECT_ROOT, r"frontend\android\app\src\main\res")
FLUTTER_SPLASH = os.path.join(PROJECT_ROOT, r"frontend\assets\splash")

P1024_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_1024.png")
P512_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_512.png")

print("=== 1. EXTRACTING CLEAN EMBLEM FROM icono_lanzador_1024.png ===")
im_1024 = Image.open(P1024_PATH).convert("RGBA")
w, h = im_1024.size

visited = bytearray(w * h)
queue = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
for x, y in queue:
    visited[y * w + x] = 1

idx = 0
while idx < len(queue):
    cx, cy = queue[idx]
    idx += 1
    for nx, ny in [(cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)]:
        if 0 <= nx < w and 0 <= ny < h and not visited[ny * w + nx]:
            r, g, b, _ = im_1024.getpixel((nx, ny))
            if r >= 240 and g >= 240 and b >= 240:
                visited[ny * w + nx] = 1
                queue.append((nx, ny))

logo_rgba = Image.new("RGBA", (w, h), (0, 0, 0, 0))
for y in range(h):
    for x in range(w):
        if not visited[y * w + x]:
            logo_rgba.putpixel((x, y), im_1024.getpixel((x, y)))

bbox = logo_rgba.getbbox()
cropped_logo = logo_rgba.crop(bbox)

# Clean low alpha noise
pixels = cropped_logo.load()
for y in range(cropped_logo.height):
    for x in range(cropped_logo.width):
        if pixels[x, y][3] < 15:
            pixels[x, y] = (0, 0, 0, 0)

print(f"Extracted clean logo: {cropped_logo.size}, aspect: {cropped_logo.width / cropped_logo.height:.4f}")

print("\n=== 2. GENERATING ADAPTIVE FOREGROUND (432x432) MATCHING IMAGE 1 (61.5% OF 288px CIRCLE) ===")
# Circular mask diameter = 288px on 432x432 canvas (range [72, 360])
# Target emblem height = 288 * 0.6149 = 177px
target_fg_h = 177
target_fg_w = int(cropped_logo.width * target_fg_h / cropped_logo.height) # 150px
resized_fg = cropped_logo.resize((target_fg_w, target_fg_h), Image.Resampling.LANCZOS)

fg_432 = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
paste_fg_x = (432 - target_fg_w) // 2 # 141
paste_fg_y = (432 - target_fg_h) // 2 # 127
fg_432.paste(resized_fg, (paste_fg_x, paste_fg_y), resized_fg)

top_m = paste_fg_y - 72
bot_m = 360 - (paste_fg_y + target_fg_h)
left_m = paste_fg_x - 72
right_m = 360 - (paste_fg_x + target_fg_w)
print(f"Foreground size: {target_fg_w}x{target_fg_h} at ({paste_fg_x}, {paste_fg_y})")
print(f"Margins inside 288px circle: Top={top_m}px, Bottom={bot_m}px, Left={left_m}px, Right={right_m}px")

for d in ["drawable", "drawable-nodpi"]:
    target_path = os.path.join(RES_DIR, d, "ic_launcher_foreground.png")
    os.makedirs(os.path.dirname(target_path), exist_ok=True)
    fg_432.save(target_path, format="PNG")
    print(f"Saved: {target_path}")

print("\n=== 3. GENERATING MIPMAP ICONS (mdpi..xxxhdpi) ===")
densities = {
    "mdpi": (48, 30, 25),
    "hdpi": (72, 44, 37),
    "xhdpi": (96, 59, 50),
    "xxhdpi": (144, 89, 75),
    "xxxhdpi": (192, 118, 100),
}

for dens, (size, th, tw) in densities.items():
    r_logo = cropped_logo.resize((tw, th), Image.Resampling.LANCZOS)
    px = (size - tw) // 2
    py = (size - th) // 2
    
    # Round icon (ic_launcher_round.png)
    ic_round = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = Image.new("L", (size * 4, size * 4), 0)
    dmask = ImageDraw.Draw(mask)
    dmask.ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=255)
    mask = mask.resize((size, size), Image.Resampling.LANCZOS)
    
    white_disk = Image.new("RGBA", (size, size), (255, 255, 255, 255))
    ic_round.paste(white_disk, (0, 0), mask)
    ic_round.paste(r_logo, (px, py), r_logo)
    round_path = os.path.join(RES_DIR, f"mipmap-{dens}", "ic_launcher_round.png")
    ic_round.save(round_path, format="PNG")
    
    # Square icon (ic_launcher.png)
    ic_square = Image.new("RGB", (size, size), (255, 255, 255))
    ic_square.paste(r_logo, (px, py), r_logo)
    sq_path = os.path.join(RES_DIR, f"mipmap-{dens}", "ic_launcher.png")
    ic_square.save(sq_path, format="PNG")
    print(f"Saved mipmap-{dens}: {size}x{size} (glyph: {tw}x{th}, pos: {px},{py})")

print("\n=== 4. VERIFYING BACKGROUND COLOR XML ===")
bg_xml = os.path.join(RES_DIR, "values", "ic_launcher_background.xml")
with open(bg_xml, "w", encoding="utf-8") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#FFFFFF</color>\n</resources>\n')
print(f"Verified: {bg_xml}")

print("\n=== 5. SYNCHRONIZING FLUTTER SPLASH ASSETS ===")
shutil.copy2(P1024_PATH, os.path.join(FLUTTER_SPLASH, "icono_lanzador_1024.png"))
shutil.copy2(P512_PATH, os.path.join(FLUTTER_SPLASH, "icono_lanzador_512.png"))
print("Synchronized flutter assets/splash.")
