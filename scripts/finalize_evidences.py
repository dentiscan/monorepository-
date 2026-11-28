import os
import shutil
import subprocess

OUT_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_icon_splash"
ART_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
FRAMES_DIR = r"C:\Project\Proyecto_de_tesis_TP1\scratch\launch_frames"
ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"

os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(ART_DIR, exist_ok=True)

# 1. First screen: Frame 008 (Native Splash on black background with Glossy Neon Emblem)
frame_splash1 = os.path.join(FRAMES_DIR, "frame_008.png")
dst_splash1 = os.path.join(OUT_DIR, "02_primer_splash_glossy_neon_negro.png")
shutil.copy2(frame_splash1, dst_splash1)
shutil.copy2(dst_splash1, os.path.join(ART_DIR, "02_primer_splash_glossy_neon_negro.png"))
print("Saved: 02_primer_splash_glossy_neon_negro.png")

# 2. Splash V3: Frame 022 (Animated Splash V3 with waves, dark gradient, beam, dots)
frame_splash_v3 = os.path.join(FRAMES_DIR, "frame_022.png")
dst_splash_v3 = os.path.join(OUT_DIR, "03_splash_animado_v3_fondo_degradado_olas.png")
shutil.copy2(frame_splash_v3, dst_splash_v3)
shutil.copy2(dst_splash_v3, os.path.join(ART_DIR, "03_splash_animado_v3_fondo_degradado_olas.png"))
print("Saved: 03_splash_animado_v3_fondo_degradado_olas.png")

# 3. Login Screen (direct screencap from emulator)
dst_login = os.path.join(OUT_DIR, "04_login_screen_intacto.png")
with open(dst_login, "wb") as f:
    subprocess.run([ADB, "-s", DEV, "exec-out", "screencap", "-p"], stdout=f)
shutil.copy2(dst_login, os.path.join(ART_DIR, "04_login_screen_intacto.png"))
print("Saved: 04_login_screen_intacto.png")

# Check all evidences
for f in sorted(os.listdir(OUT_DIR)):
    p = os.path.join(OUT_DIR, f)
    print(f"Evidence file: {f} ({os.path.getsize(p)} bytes)")

