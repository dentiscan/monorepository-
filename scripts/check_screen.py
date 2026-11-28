import subprocess
import os
import xml.etree.ElementTree as ET

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"

subprocess.run([ADB, "-s", DEVICE, "shell", "uiautomator", "dump", "/sdcard/dump.xml"], capture_output=True)
subprocess.run([ADB, "-s", DEVICE, "pull", "/sdcard/dump.xml", "current_dump.xml"], capture_output=True)

if os.path.exists("current_dump.xml"):
    tree = ET.parse("current_dump.xml")
    for n in tree.iter():
        txt = n.attrib.get("content-desc", "") or n.attrib.get("text", "")
        if txt.strip():
            print(f"{n.attrib.get('class', '')}: '{txt.strip()}' {n.attrib.get('bounds', '')}")
else:
    print("No dump file generated")

