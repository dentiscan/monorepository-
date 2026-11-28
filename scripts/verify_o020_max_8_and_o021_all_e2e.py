import subprocess
import time
import os
import sys
import xml.etree.ElementTree as ET
import re
from PIL import Image

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EVIDENCIAS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\evidencias_agenda"
BRAIN_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(EVIDENCIAS_DIR, exist_ok=True)
os.makedirs(BRAIN_DIR, exist_ok=True)

def adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True)

def capture(name):
    path_docs = os.path.join(EVIDENCIAS_DIR, name)
    path_brain = os.path.join(BRAIN_DIR, name)
    temp_remote = "/sdcard/temp_screen.png"
    
    adb(["shell", "screencap", "-p", temp_remote])
    adb(["pull", temp_remote, path_docs])
    adb(["shell", "rm", temp_remote])
    
    if os.path.exists(path_docs):
        with Image.open(path_docs) as img:
            img.save(path_brain)
            print(f"[OK] Captured: {name} (size={img.size})")
    else:
        print(f"[FAIL] Could not capture {name}")

def tap(x, y, sleep_s=1.5):
    print(f"Tapping ({x}, {y})...")
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(sleep_s)

def dump_ui():
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])
    if not os.path.exists("scratch_ui_dump.xml"):
        return []
    tree = ET.parse("scratch_ui_dump.xml")
    nodes = []
    for n in tree.iter():
        txt = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
        cls = n.attrib.get("class", "")
        bounds = n.attrib.get("bounds", "")
        if bounds:
            m = re.findall(r"\[(\d+),(\d+)\]", bounds)
            if len(m) == 2:
                cx = (int(m[0][0]) + int(m[1][0])) // 2
                cy = (int(m[0][1]) + int(m[1][1])) // 2
                nodes.append({"text": txt, "class": cls, "bounds": bounds, "center": (cx, cy)})
    return nodes

def find_node(text_sub, nodes=None):
    if nodes is None:
        nodes = dump_ui()
    for n in nodes:
        if text_sub.lower() in n["text"].lower():
            return n
    return None

def tap_node(text_sub, sleep_s=1.5):
    n = find_node(text_sub)
    if n:
        print(f"Tapping '{n['text']}' at {n['center']}")
        tap(n['center'][0], n['center'][1], sleep_s)
        return True
    print(f"Node '{text_sub}' not found!")
    return False

def swipe(x1, y1, x2, y2, duration_ms=400, sleep_s=1.5):
    print(f"Swiping from ({x1}, {y1}) to ({x2}, {y2})...")
    adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration_ms)])
    time.sleep(sleep_s)

if __name__ == "__main__":
    print("Helper script ready.")

