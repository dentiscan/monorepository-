import subprocess
import re
import os

adb = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
subprocess.run([adb, "-s", "emulator-5554", "shell", "uiautomator", "dump", "/sdcard/window_dump.xml"], capture_output=True)
subprocess.run([adb, "-s", "emulator-5554", "pull", "/sdcard/window_dump.xml", "scripts/window_dump.xml"], capture_output=True)

if os.path.exists("scripts/window_dump.xml"):
    with open("scripts/window_dump.xml", "r", encoding="utf-8") as f:
        xml = f.read()
    texts = re.findall(r'text="([^"]+)"', xml)
    descs = re.findall(r'content-desc="([^"]+)"', xml)
    print("Texts found:", texts)
    print("Content-descs found:", descs)
