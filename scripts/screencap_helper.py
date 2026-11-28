import subprocess
import os
import sys
from PIL import Image

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"

def capture_screen(target_path):
    os.makedirs(os.path.dirname(os.path.abspath(target_path)), exist_ok=True)
    temp_remote = "/sdcard/temp_screenshot_safe.png"
    
    # 1. Take screencap on device
    res1 = subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "screencap", "-p", temp_remote], capture_output=True, text=True)
    if res1.returncode != 0:
        raise RuntimeError(f"screencap failed: {res1.stderr}")
        
    # 2. Pull raw binary
    res2 = subprocess.run([ADB_PATH, "-s", DEVICE_ID, "pull", temp_remote, target_path], capture_output=True, text=True)
    if res2.returncode != 0:
        raise RuntimeError(f"adb pull failed: {res2.stderr}")
        
    # 3. Clean up remote temp
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "rm", temp_remote], capture_output=True)
    
    # 4. Verify with PIL
    if not os.path.exists(target_path):
        raise FileNotFoundError(f"Target file {target_path} does not exist after pull")
        
    with Image.open(target_path) as img:
        img.verify() # Verify file integrity
        
    with Image.open(target_path) as img:
        size = img.size
        mode = img.mode
        filesize = os.path.getsize(target_path)
        
    print(f"SUCCESS: Captured {target_path} (size={size}, mode={mode}, bytes={filesize})")
    return size, mode, filesize

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python screencap_helper.py <target_path>")
        sys.exit(1)
    capture_screen(sys.argv[1])

