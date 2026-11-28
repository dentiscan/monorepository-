import subprocess
import time
import os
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

def swipe(x1, y1, x2, y2, duration_ms=400, sleep_s=1.5):
    print(f"Swiping from ({x1}, {y1}) to ({x2}, {y2})...")
    adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration_ms)])
    time.sleep(sleep_s)

def dump_ui():
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])
    if not os.path.exists("scratch_ui_dump.xml"):
        return []
    tree = ET.parse("scratch_ui_dump.xml")
    nodes = []
    for n in tree.iter():
        txt = n.attrib.get("content-desc", "") or n.attrib.get("text", "")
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

def run():
    print("=== EXECUTING TARGETED CAPTURE FLOW ===")
    
    # 1. Capture O-020: 8 horarios mostrados de 17 disponibles, sin botón
    print("\n--- 1. Capture 01_o020_contador_8_de_17_sin_boton.png ---")
    capture("01_o020_contador_8_de_17_sin_boton.png")
    
    # 2. Tap Noviembre 2026 to open O-021
    print("\n--- 2. Open O-021 ---")
    tap(1003, 964, 2.0)
    
    # 3. In O-021 on Tuesday 10 (open day):
    print("\n--- 3. Capture 02_o021_indicador_17_disponibles_abierto.png ---")
    nodes_o021 = dump_ui()
    for n in nodes_o021:
        if "disponibles" in n["text"]:
            print(f"Open day badge: {n['text']}")
    capture("02_o021_indicador_17_disponibles_abierto.png")
    
    # 4. In O-021, tap Sunday 15 (closed day)
    print("\n--- 4. Tapping Sunday 15 (Closed day) ---")
    # Find day 15
    for n in nodes_o021:
        # Check text or content-desc == '15'
        if n["text"].strip() == "15":
            print(f"Found day 15 node at {n['center']}")
            tap(n["center"][0], n["center"][1], 2.0)
            break
            
    nodes_sun = dump_ui()
    for n in nodes_sun:
        if "disponibles" in n["text"]:
            print(f"Sunday badge: {n['text']}")
    capture("03_o021_indicador_0_disponibles_domingo.png")
    
    # 5. Return to O-020 by tapping back button
    print("\n--- 5. Returning to O-020 ---")
    tap(80, 160, 2.0)
    
    # 6. In O-020, change duration to 90 minutos
    print("\n--- 6. Change duration to 90 min in O-020 ---")
    # Tap duration selector
    tap_node("30 minutos", 1.5) or tap(640, 750, 1.5)
    time.sleep(1.0)
    tap_node("90 minutos", 2.0) or tap(640, 1750, 2.0)
    time.sleep(2.0)
    
    # Scroll slightly down
    swipe(640, 1800, 640, 1400, 300, 1.5)
    
    nodes_dur90 = dump_ui()
    for n in nodes_dur90:
        if "mostrados" in n["text"]:
            print(f"O-020 90 min counter: {n['text']}")
    capture("04_o020_duracion_90_contador_12_disponibles.png")
    
    # 7. Open O-021 with 90 min
    print("\n--- 7. Open O-021 with 90 min ---")
    tap_node("Noviembre 2026", 2.0) or tap(1003, 964, 2.0)
    time.sleep(1.5)
    
    nodes_o021_90 = dump_ui()
    for n in nodes_o021_90:
        if "disponibles" in n["text"]:
            print(f"O-021 90 min badge: {n['text']}")
    capture("05_o021_indicador_recalculado_90min.png")
    
    print("=== TARGETED CAPTURE FLOW COMPLETED SUCCESSFULLY ===")

if __name__ == "__main__":
    run()

