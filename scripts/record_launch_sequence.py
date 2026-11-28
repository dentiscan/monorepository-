import subprocess
import time
import os
import shutil

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
FFMPEG = r"C:\Users\bruce\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe"
OUT_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_icon_splash"
ART_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
FRAMES_DIR = r"C:\Project\Proyecto_de_tesis_TP1\scratch\launch_frames"

os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(ART_DIR, exist_ok=True)
os.makedirs(FRAMES_DIR, exist_ok=True)

def cmd(c):
    return subprocess.run([ADB, "-s", DEV] + c, capture_output=True, text=True)

print("1. Force stopping DentiScan...")
cmd(["shell", "am", "force-stop", "com.dentiscan.frontend"])
time.sleep(1.0)

# Clean old video on device
cmd(["shell", "rm", "-f", "/sdcard/launch_seq.mp4"])

print("2. Starting screenrecord on device...")
rec_proc = subprocess.Popen([ADB, "-s", DEV, "shell", "screenrecord", "--time-limit", "10", "/sdcard/launch_seq.mp4"])
time.sleep(1.0) # wait for recorder to initialize

print("3. Launching DentiScan via Monkey/Launcher...")
cmd(["shell", "monkey", "-p", "com.dentiscan.frontend", "-c", "android.intent.category.LAUNCHER", "1"])

print("4. Recording entire launch sequence (8 seconds)...")
time.sleep(8.0)

print("5. Stopping recording...")
# Kill screenrecord process on device
cmd(["shell", "pkill", "-2", "screenrecord"])
time.sleep(1.0)
rec_proc.terminate()

# Pull video
local_mp4 = os.path.join(FRAMES_DIR, "launch_seq.mp4")
print("6. Pulling recorded video...")
subprocess.run([ADB, "-s", DEV, "pull", "/sdcard/launch_seq.mp4", local_mp4], check=True)
print(f"Video pulled: {local_mp4} ({os.path.getsize(local_mp4)} bytes)")

# Extract frames every 0.25s using ffmpeg
print("7. Extracting frames using ffmpeg...")
frame_pattern = os.path.join(FRAMES_DIR, "frame_%03d.png")
subprocess.run([FFMPEG, "-y", "-i", local_mp4, "-vf", "fps=4", frame_pattern], capture_output=True, check=True)

frames = sorted([f for f in os.listdir(FRAMES_DIR) if f.startswith("frame_") and f.endswith(".png")])
print(f"Extracted {len(frames)} frames.")

# Analyze frames
from PIL import Image
for idx, f in enumerate(frames):
    fp = os.path.join(FRAMES_DIR, f)
    im = Image.open(fp)
    c = im.getpixel((im.width//2, im.height//2))
    corner = im.getpixel((0, 0))
    print(f"Frame {f}: center={c}, corner={corner}")

print("Done recording and frame extraction.")

