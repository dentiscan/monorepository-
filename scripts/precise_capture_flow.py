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

def swipe(x1, y1, x2, y2, duration_ms=400, sleep_s=1.5):
    print(f"Swiping from ({x1}, {y1}) to ({x2}, {y2})...")
    adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration_ms)])
    time.sleep(sleep_s)

def precise_capture_flow():
    print("=== EXECUTING PERFECT SCREENSHOT CAPTURE FLOW ===")
    
    # We are currently in O-020.
    # 1. Capture O-020 showing counter "8 horarios mostrados de 17 disponibles" and no button
    print("\n--- 1. Capture O-020 Counter ---")
    nodes = dump_ui()
    for n in nodes:
        if "mostrados" in n["text"]:
            print(f"O-020 Counter: {n['text']}")
    capture("01_o020_contador_8_de_12_sin_boton.png")
    
    # 2. Tap month button to open O-021
    print("\n--- 2. Open O-021 ---")
    month_btn = find_node("Noviembre 2026")
    if month_btn:
        tap(month_btn["center"][0], month_btn["center"][1], 2.0)
    else:
        # Month button position in O-020 header
        tap(1003, 1408, 2.0) or tap(1150, 640, 2.0)
        
    time.sleep(1.5)
    
    # 3. Capture O-021 on Tuesday 10 (open day) showing badge e.g. "17 disponibles"
    print("\n--- 3. Capture O-021 Open Day Badge ---")
    nodes_o021 = dump_ui()
    for n in nodes_o021:
        if "disponibles" in n["text"]:
            print(f"O-021 Open Day Badge: {n['text']}")
    capture("02_o021_indicador_disponibles_abierto.png")
    
    # 4. Tap Sunday 15 (closed day) in O-021
    print("\n--- 4. Tapping Sunday 15 in O-021 ---")
    # In the calendar grid, find the day 15
    for n in nodes_o021:
        if n["text"].strip() == "15":
            print(f"Found day 15 at {n['center']}")
            tap(n["center"][0], n["center"][1], 2.0)
            break
            
    # Verify Sunday badge shows "0 disponibles"
    nodes_sun = dump_ui()
    for n in nodes_sun:
        if "disponibles" in n["text"]:
            print(f"Sunday Badge: {n['text']}")
    capture("03_o021_indicador_0_disponibles_domingo.png")
    
    # 5. Return to Tuesday 10 in O-021
    print("\n--- 5. Returning to Tuesday 10 ---")
    for n in dump_ui():
        if n["text"].strip() == "10":
            tap(n["center"][0], n["center"][1], 2.0)
            break
            
    # Select slot 11:00
    for n in dump_ui():
        if "11:00" in n["text"] and "LIBRE" in n["text"]:
            print(f"Selecting slot 11:00 at {n['center']}")
            tap(n["center"][0], n["center"][1], 1.5)
            break
            
    # Confirm in O-021
    tap_node("Confirmar Fecha y Hora", 2.5) or tap(835, 2658, 2.5)
    time.sleep(1.5)
    
    # 6. Back in O-020: verify selected slot and submit
    print("\n--- 6. Back in O-020: verify selection ---")
    capture("04_o020_seleccion_confirmada.png")
    
    # Submit appointment
    swipe(640, 2200, 640, 1400, 400, 1.5)
    tap_node("Confirmar Cita", 3.0) or tap(640, 2598, 3.0)
    time.sleep(2.0)
    
    capture("05_o018_retorno_agenda_con_cita.png")
    print("=== PERFECT SCREENSHOT CAPTURE FLOW FINISHED ===")

if __name__ == "__main__":
    precise_capture_flow()

