import subprocess
import time
import xml.etree.ElementTree as ET
import re

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"

def sh(cmd):
    return subprocess.run([ADB, "-s", DEV, "shell", cmd], capture_output=True, text=True)

sh("uiautomator dump /sdcard/uidump.xml")
subprocess.run([ADB, "-s", DEV, "pull", "/sdcard/uidump.xml", "scratch_uidump.xml"], capture_output=True)
tree = ET.parse("scratch_uidump.xml")

for n in tree.iter():
    desc = n.attrib.get('content-desc', '')
    text = n.attrib.get('text', '')
    if 'Log In' in desc or 'Log In' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            x1, y1, x2, y2 = map(int, m.groups())
            cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
            print(f"Tapping Log In at {cx}, {cy}...")
            sh(f"input tap {cx} {cy}")

time.sleep(5.0)
print("Finished tap.")

