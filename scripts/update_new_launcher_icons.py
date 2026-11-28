import os
import shutil
import hashlib
from PIL import Image, ImageDraw

PROJECT_ROOT = r"C:\Project\Proyecto_de_tesis_TP1"
ASSETS_DIR = os.path.join(PROJECT_ROOT, r"Logo aplicativo\DentiScan_Splash_Animado_V3_Proyecto\assets")
RES_DIR = os.path.join(PROJECT_ROOT, r"frontend\android\app\src\main\res")
FLUTTER_SPLASH_ASSETS = os.path.join(PROJECT_ROOT, r"frontend\assets\splash")

P1024_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_1024.png")
P512_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_512.png")

print("=== 1. VERIFYING SOURCE FILES AND HASHES ===")
def get_sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()

sha_1024 = get_sha256(P1024_PATH)
sha_512 = get_sha256(P512_PATH)
print(f"icono_lanzador_1024.png SHA-256: {sha_1024}")
print(f"icono_lanzador_512.png  SHA-256: {sha_512}")

print("\n=== 2. EXTRACTING CLEAN EMBLEM FROM NEW icono_lanzador_1024.png ===")
im_1024 = Image.open(P1024_PATH).convert("RGBA")
w, h = im_1024.size

visited = bytearray(w * h)
queue = [(0, 0), (w-1, 0), (0, h-1), (w-1, h-1)]
for x, y in queue:
    visited[y * w + x] = 1

idx = 0
while idx < len(queue):
    cx, cy = queue[idx]
    idx += 1
    for nx, ny in [(cx+1, cy), (cx-1, cy), (cx, cy+1), (cx, cy-1)]:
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
print(f"Extracted logo bbox: {bbox} (w={bbox[2]-bbox[0]}, h={bbox[3]-bbox[1]})")
cropped_logo = logo_rgba.crop(bbox)

# Clean low-alpha noise
pixels = cropped_logo.load()
for y in range(cropped_logo.height):
    for x in range(cropped_logo.width):
        if pixels[x, y][3] < 15:
            pixels[x, y] = (0, 0, 0, 0)

print(f"Clean cropped logo size: {cropped_logo.size}, aspect ratio: {cropped_logo.width / cropped_logo.height:.4f}")

print("\n=== 3. GENERATING ADAPTIVE FOREGROUND ACCORDING TO IMAGE 1 REFERENCE ===")
# Image 1 Reference measurements:
# Circle diameter: 288px on 432x432 canvas (range [72, 360])
# D height: 180px (62.5% of circle diameter, matching Image 1 exactly)
# D width: 152px
# D bounding box in 288 circle: (77, 56) to (228, 235)
# In 432x432 canvas:
# paste_x = 72 + 77 = 149
# paste_y = 72 + 56 = 128
target_fg_h = 180
target_fg_w = int(cropped_logo.width * target_fg_h / cropped_logo.height) # 152
resized_fg = cropped_logo.resize((target_fg_w, target_fg_h), Image.Resampling.LANCZOS)

fg_432 = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
paste_fg_x = 149
paste_fg_y = 128
fg_432.paste(resized_fg, (paste_fg_x, paste_fg_y), resized_fg)

top_m = paste_fg_y - 72
bot_m = 360 - (paste_fg_y + target_fg_h)
left_m = paste_fg_x - 72
right_m = 360 - (paste_fg_x + target_fg_w)
print(f"Foreground placement: ({paste_fg_x}, {paste_fg_y}), size: {target_fg_w}x{target_fg_h}")
print(f"Margins inside 288px circle: Top={top_m}px, Bottom={bot_m}px, Left={left_m}px, Right={right_m}px")

for d in ["drawable", "drawable-nodpi"]:
    target_path = os.path.join(RES_DIR, d, "ic_launcher_foreground.png")
    os.makedirs(os.path.dirname(target_path), exist_ok=True)
    fg_432.save(target_path, format="PNG")
    print(f"Saved: {target_path} ({os.path.getsize(target_path)} bytes)")

print("\n=== 4. GENERATING MIPMAP ICONS ACCORDING TO IMAGE 1 (mdpi..xxxhdpi) ===")
densities = {
    "mdpi": (48, 20, 24, 13, 11),
    "hdpi": (72, 30, 36, 19, 17),
    "xhdpi": (96, 40, 48, 26, 23),
    "xxhdpi": (144, 61, 72, 39, 34),
    "xxxhdpi": (192, 81, 96, 52, 45),
}

for dens, (size, tw, th, px, py) in densities.items():
    r_logo = cropped_logo.resize((tw, th), Image.Resampling.LANCZOS)
    
    # A. Square icon (ic_launcher.png)
    ic_square = Image.new("RGB", (size, size), (255, 255, 255))
    ic_square.paste(r_logo, (px, py), r_logo)
    sq_path = os.path.join(RES_DIR, f"mipmap-{dens}", "ic_launcher.png")
    ic_square.save(sq_path, format="PNG")
    
    # B. Round icon (ic_launcher_round.png)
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
    print(f"Generated mipmap-{dens}: {size}x{size} (glyph: {tw}x{th}, pos: {px},{py})")

print("\n=== 5. SYNCHRONIZING FLUTTER ASSETS ===")
shutil.copy2(P1024_PATH, os.path.join(FLUTTER_SPLASH_ASSETS, "icono_lanzador_1024.png"))
shutil.copy2(P512_PATH, os.path.join(FLUTTER_SPLASH_ASSETS, "icono_lanzador_512.png"))
print("Updated frontend/assets/splash/ with new launcher icons.")

print("\n=== COMPLETED RESOURCE GENERATION ACCORDING TO IMAGE 1 ===")
