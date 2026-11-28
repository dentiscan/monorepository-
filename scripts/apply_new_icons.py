import os
import shutil
from PIL import Image, ImageDraw

PROJECT_ROOT = r"C:\Project\Proyecto_de_tesis_TP1"
ASSETS_DIR = os.path.join(PROJECT_ROOT, r"Logo aplicativo\DentiScan_Splash_Animado_V3_Proyecto\assets")
RES_DIR = os.path.join(PROJECT_ROOT, r"frontend\android\app\src\main\res")
BACKUP_DIR = os.path.join(PROJECT_ROOT, r"backups\res_icons_backup_20261113_pre_update")
FLUTTER_SPLASH_ASSETS = os.path.join(PROJECT_ROOT, r"frontend\assets\splash")

P1024_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_1024.png")
P512_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_512.png")
EMBLEM_PATH = os.path.join(ASSETS_DIR, "Glossy Neon Dental D-S Emblem.png")

print("=== STEP 1: BACKUP PREVIOUS RESOURCES ===")
os.makedirs(BACKUP_DIR, exist_ok=True)
backup_targets = [
    os.path.join(RES_DIR, "values", "ic_launcher_background.xml"),
    os.path.join(RES_DIR, "drawable", "ic_launcher_foreground.png"),
    os.path.join(RES_DIR, "drawable", "splash_icon_native.png"),
    os.path.join(RES_DIR, "drawable-nodpi", "ic_launcher_foreground.png"),
    os.path.join(RES_DIR, "drawable-nodpi", "splash_icon_native.png"),
]
for sev in ["mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"]:
    backup_targets.append(os.path.join(RES_DIR, f"mipmap-{sev}", "ic_launcher.png"))
    backup_targets.append(os.path.join(RES_DIR, f"mipmap-{sev}", "ic_launcher_round.png"))

for target in backup_targets:
    if os.path.exists(target):
        rel = os.path.relpath(target, RES_DIR)
        b_path = os.path.join(BACKUP_DIR, rel)
        os.makedirs(os.path.dirname(b_path), exist_ok=True)
        shutil.copy2(target, b_path)
print(f"Backed up {len(backup_targets)} files to {BACKUP_DIR}.")

print("\n=== STEP 2: UPDATE ic_launcher_background.xml TO #FFFFFF ===")
bg_xml_path = os.path.join(RES_DIR, "values", "ic_launcher_background.xml")
with open(bg_xml_path, "w", encoding="utf-8") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#FFFFFF</color>\n</resources>\n')
print(f"Updated: {bg_xml_path} to #FFFFFF")

print("\n=== STEP 3: EXTRACT LOGO EMBLEM FROM icono_lanzador_1024.png ===")
im_1024 = Image.open(P1024_PATH).convert("RGBA")
w, h = im_1024.size

# Flood fill outer background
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
            if r >= 238 and g >= 238 and b >= 238:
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

print("\n=== STEP 4: GENERATE ic_launcher_foreground.png (432x432) ===")
# 432x432 canvas with logo scaled to 260px max dimension (well inside 288px safe circle)
fg_432 = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
target_fg_max = 260
scale_fg = target_fg_max / max(cropped_logo.width, cropped_logo.height)
fg_w = int(cropped_logo.width * scale_fg)
fg_h = int(cropped_logo.height * scale_fg)
resized_fg = cropped_logo.resize((fg_w, fg_h), Image.Resampling.LANCZOS)
paste_x = (432 - fg_w) // 2
paste_y = (432 - fg_h) // 2
fg_432.paste(resized_fg, (paste_x, paste_y), resized_fg)

# Write to drawable and drawable-nodpi
for d in ["drawable", "drawable-nodpi"]:
    target_path = os.path.join(RES_DIR, d, "ic_launcher_foreground.png")
    os.makedirs(os.path.dirname(target_path), exist_ok=True)
    fg_432.save(target_path, format="PNG")
    print(f"Saved: {target_path} ({os.path.getsize(target_path)} bytes)")

print("\n=== STEP 5: GENERATE LEGACY MIPMAP ICONS (mdpi..xxxhdpi) ===")
densities = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

for dens, size in densities.items():
    # A. Square icon (ic_launcher.png)
    # White background, logo scaled to ~72% of size
    target_max = int(size * 0.72)
    sc = target_max / max(cropped_logo.width, cropped_logo.height)
    lw = max(1, int(cropped_logo.width * sc))
    lh = max(1, int(cropped_logo.height * sc))
    r_logo = cropped_logo.resize((lw, lh), Image.Resampling.LANCZOS)

    # Square icon
    ic_square = Image.new("RGB", (size, size), (255, 255, 255))
    px = (size - lw) // 2
    py = (size - lh) // 2
    ic_square.paste(r_logo, (px, py), r_logo)

    sq_path = os.path.join(RES_DIR, f"mipmap-{dens}", "ic_launcher.png")
    os.makedirs(os.path.dirname(sq_path), exist_ok=True)
    ic_square.save(sq_path, format="PNG")

    # B. Round icon (ic_launcher_round.png)
    # Circle mask with antialiasing
    ic_round = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = Image.new("L", (size * 4, size * 4), 0)
    draw_mask = ImageDraw.Draw(mask)
    draw_mask.ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=255)
    mask = mask.resize((size, size), Image.Resampling.LANCZOS)

    white_circle = Image.new("RGBA", (size, size), (255, 255, 255, 255))
    ic_round.paste(white_circle, (0, 0), mask)
    ic_round.paste(r_logo, (px, py), r_logo)

    round_path = os.path.join(RES_DIR, f"mipmap-{dens}", "ic_launcher_round.png")
    ic_round.save(round_path, format="PNG")
    print(f"Generated mipmap-{dens}: {size}x{size} (square & round)")

print("\n=== STEP 6: GENERATE splash_icon_native.png (640x640) FROM GLOSSY NEON EMBLEM ===")
im_emblem = Image.open(EMBLEM_PATH).convert("RGBA")
emblem_bbox = im_emblem.getbbox()
print(f"Emblem bbox: {emblem_bbox} (w={emblem_bbox[2]-emblem_bbox[0]}, h={emblem_bbox[3]-emblem_bbox[1]})")
cropped_emblem = im_emblem.crop(emblem_bbox)

splash_640 = Image.new("RGBA", (640, 640), (0, 0, 0, 0))
splash_target_max = 400
scale_splash = splash_target_max / max(cropped_emblem.width, cropped_emblem.height)
sp_w = int(cropped_emblem.width * scale_splash)
sp_h = int(cropped_emblem.height * scale_splash)
resized_emblem = cropped_emblem.resize((sp_w, sp_h), Image.Resampling.LANCZOS)
sp_x = (640 - sp_w) // 2
sp_y = (640 - sp_h) // 2
splash_640.paste(resized_emblem, (sp_x, sp_y), resized_emblem)

for d in ["drawable", "drawable-nodpi"]:
    sp_path = os.path.join(RES_DIR, d, "splash_icon_native.png")
    splash_640.save(sp_path, format="PNG")
    print(f"Saved: {sp_path} ({os.path.getsize(sp_path)} bytes)")

print("\n=== STEP 7: UPDATE FLUTTER ASSETS (assets/splash/) ===")
shutil.copy2(P1024_PATH, os.path.join(FLUTTER_SPLASH_ASSETS, "icono_lanzador_1024.png"))
shutil.copy2(P512_PATH, os.path.join(FLUTTER_SPLASH_ASSETS, "icono_lanzador_512.png"))
print("Copied updated launcher icons to frontend/assets/splash/.")

print("\n=== COMPLETED ALL RESOURCE UPDATES SUCCESSFULLY ===")

