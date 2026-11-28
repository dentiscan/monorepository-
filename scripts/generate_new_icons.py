import os
from PIL import Image, ImageDraw

ASSETS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\Logo aplicativo\DentiScan_Splash_Animado_V3_Proyecto\assets"
P1024_PATH = os.path.join(ASSETS_DIR, "icono_lanzador_1024.png")
EMBLEM_PATH = os.path.join(ASSETS_DIR, "Glossy Neon Dental D-S Emblem.png")
OUTPUT_TEST_DIR = r"C:\Project\Proyecto_de_tesis_TP1\scratch\test_icons"
os.makedirs(OUTPUT_TEST_DIR, exist_ok=True)

# 1. Process Launcher Icon
print("1. Loading icono_lanzador_1024.png...")
im_1024 = Image.open(P1024_PATH).convert("RGBA")
w, h = im_1024.size

# Extract logo contour using outer floodfill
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

print(f"Floodfill complete: {len(queue)} outer background pixels.")

# Create transparent RGBA logo where visited pixels become (0,0,0,0)
logo_rgba = Image.new("RGBA", (w, h), (0, 0, 0, 0))
for y in range(h):
    for x in range(w):
        if not visited[y * w + x]:
            logo_rgba.putpixel((x, y), im_1024.getpixel((x, y)))

bbox = logo_rgba.getbbox()
print(f"Extracted logo bbox: {bbox} (w={bbox[2]-bbox[0]}, h={bbox[3]-bbox[1]})")
cropped_logo = logo_rgba.crop(bbox)

# Save intermediate extracted logo for verification
cropped_logo.save(os.path.join(OUTPUT_TEST_DIR, "cropped_logo.png"))

# Generate 432x432 adaptive foreground
fg_432 = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
# Safe zone is diameter 288. Let logo fit within 260x260
target_max_size = 260
scale = target_max_size / max(cropped_logo.width, cropped_logo.height)
new_w = int(cropped_logo.width * scale)
new_h = int(cropped_logo.height * scale)
resized_logo = cropped_logo.resize((new_w, new_h), Image.Resampling.LANCZOS)
paste_x = (432 - new_w) // 2
paste_y = (432 - new_h) // 2
fg_432.paste(resized_logo, (paste_x, paste_y), resized_logo)
fg_432.save(os.path.join(OUTPUT_TEST_DIR, "ic_launcher_foreground_432.png"))
print("Generated ic_launcher_foreground_432.png successfully.")

# 2. Process Splash Icon from Glossy Neon Dental D-S Emblem
print("\n2. Loading Glossy Neon Dental D-S Emblem.png...")
im_emblem = Image.open(EMBLEM_PATH).convert("RGBA")
emblem_bbox = im_emblem.getbbox()
print(f"Emblem bbox: {emblem_bbox} (w={emblem_bbox[2]-emblem_bbox[0]}, h={emblem_bbox[3]-emblem_bbox[1]})")
cropped_emblem = im_emblem.crop(emblem_bbox)

# Target splash size: 640x640 with emblem taking ~400px (fits 426 safe circle on Android 12+)
splash_640 = Image.new("RGBA", (640, 640), (0, 0, 0, 0))
splash_target_max = 400
scale_splash = splash_target_max / max(cropped_emblem.width, cropped_emblem.height)
sp_w = int(cropped_emblem.width * scale_splash)
sp_h = int(cropped_emblem.height * scale_splash)
resized_emblem = cropped_emblem.resize((sp_w, sp_h), Image.Resampling.LANCZOS)
sp_x = (640 - sp_w) // 2
sp_y = (640 - sp_h) // 2
splash_640.paste(resized_emblem, (sp_x, sp_y), resized_emblem)
splash_640.save(os.path.join(OUTPUT_TEST_DIR, "splash_icon_native_640.png"))
print("Generated splash_icon_native_640.png successfully.")

# 3. Generate preview of adaptive icon on white background with circle mask
preview_circle = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
draw = ImageDraw.Draw(preview_circle)
# Android circle mask: center (216, 216), radius 144
draw.ellipse([216 - 144, 216 - 144, 216 + 144, 216 + 144], fill=(255, 255, 255, 255))
preview_circle.paste(resized_logo, (paste_x, paste_y), resized_logo)
preview_circle.save(os.path.join(OUTPUT_TEST_DIR, "preview_adaptive_circle.png"))
print("Generated preview_adaptive_circle.png successfully.")

