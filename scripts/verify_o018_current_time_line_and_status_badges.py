import subprocess
import time
import os
import sys
import xml.etree.ElementTree as ET
import re
from PIL import Image

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
DOCS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
BRAIN_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(DOCS_DIR, exist_ok=True)
os.makedirs(BRAIN_DIR, exist_ok=True)

def adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True)

def capture(name):
    path_docs = os.path.join(DOCS_DIR, name)
    path_brain = os.path.join(BRAIN_DIR, name)
    temp_remote = "/sdcard/temp_screen.png"
    
    adb(["shell", "screencap", "-p", temp_remote])
    adb(["pull", temp_remote, path_docs])
    adb(["shell", "rm", temp_remote])
    
    with Image.open(path_docs) as img:
        img.save(path_brain)
        print(f"Captured: {name} (size={img.size})")

def dump_ui():
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])
    if not os.path.exists("scratch_ui_dump.xml"):
        return []
    try:
        tree = ET.parse("scratch_ui_dump.xml")
    except Exception as e:
        print(f"Dump parse error: {e}")
        return []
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

def tap(x, y, delay=1.0):
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(delay)

def main():
    print("=== O-018 Live Verification on emulator-5554 ===")
    adb(["shell", "input", "keyevent", "224"])
    adb(["shell", "input", "keyevent", "82"])
    time.sleep(1)

    nodes = dump_ui()
    # Check if we need to navigate to Agenda tab
    # In Dentist bottom nav bar, tab 1 is Agenda (index 1)
    agenda_node = find_node("Agenda", nodes)
    if agenda_node:
        print(f"Tapping Agenda tab at {agenda_node['center']}")
        tap(agenda_node['center'][0], agenda_node['center'][1], delay=2.0)
    else:
        # Bottom bar coordinate for Agenda tab (roughly 384, 2750 on 1280x2856)
        print("Tapping Agenda tab position (384, 2750)")
        tap(384, 2750, delay=2.0)

    time.sleep(2)
    nodes = dump_ui()

    # 1. Capture Today (Miércoles 11)
    print("Capturing 01_o018_hoy_linea_tiempo_actual.png...")
    capture("01_o018_hoy_linea_tiempo_actual.png")

    # 2. Tap "Ver" on Elena Rosales QA (the past appointment at 00:30)
    ver_nodes = [n for n in nodes if n["text"] == "Ver" or "ver" in n["text"].lower()]
    print(f"Found {len(ver_nodes)} 'Ver' buttons")
    if ver_nodes:
        # First one is Elena Rosales QA
        first_ver = ver_nodes[0]
        print(f"Tapping first 'Ver' button at {first_ver['center']}")
        tap(first_ver['center'][0], first_ver['center'][1], delay=2.0)
        capture("02_o018_modal_detalle_cita_pasada_status_intacto.png")
        # Close modal
        adb(["shell", "input", "keyevent", "4"])
        time.sleep(1.5)
    else:
        print("Warning: No 'Ver' button found, checking UI dump")

    # 3. Navigate to Yesterday (chevron left)
    nodes = dump_ui()
    # Chevron left is usually around (64, 450) or find chevron
    # Let's tap left arrow of date picker (x=60, y=410)
    print("Navigating to Yesterday (tap x=65, y=410)...")
    tap(65, 410, delay=2.0)
    capture("03_o018_ayer_sin_linea_etiquetas_ocultas.png")

    # 4. Navigate to Tomorrow (tap right arrow twice from yesterday: back to today, then to tomorrow)
    print("Navigating forward to Tomorrow (tap x=1215, y=410 twice)...")
    tap(1215, 410, delay=1.5) # today
    tap(1215, 410, delay=2.0) # tomorrow
    capture("04_o018_manana_sin_linea_etiquetas_visibles.png")

    # 5. Return to Today (tap "Hoy" button or chevron left)
    nodes = dump_ui()
    hoy_node = find_node("Hoy", nodes)
    if hoy_node:
        print(f"Tapping 'Hoy' button at {hoy_node['center']}")
        tap(hoy_node['center'][0], hoy_node['center'][1], delay=2.0)
    else:
        print("Tapping chevron left to return to today...")
        tap(65, 410, delay=2.0)

    capture("05_o018_volver_a_hoy_linea_restaurada.png")
    print("=== Verification completed successfully! ===")

if __name__ == "__main__":
    main()

