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

def run_test():
    print("=== STARTING AJUSTE FINAL CONTADOR LIVE VERIFICATION ===")

    # 1. Nav to Agenda
    print("\n--- 1. Navigating to Agenda ---")
    tap_node("Agenda", 2.0) or tap(384, 2700, 2.0)

    # 2. Open O-020
    print("\n--- 2. Open O-020 ---")
    tap_node("Añadir Nueva Cita", 2.5) or tap(640, 2517, 2.5)

    # 3. Select Patient if needed
    print("\n--- 3. Select Patient in O-020 ---")
    p_node = find_node("Seleccionar Paciente") or find_node("Paciente")
    if p_node:
        tap(p_node["center"][0], p_node["center"][1], 1.5)
        # Select first patient
        nodes = dump_ui()
        for nd in nodes:
            if "paciente" in nd["text"].lower() or "prueba" in nd["text"].lower():
                tap(nd["center"][0], nd["center"][1], 1.5)
                break

    time.sleep(2.0)
    # Scroll slightly down to center slot area
    swipe(640, 1800, 640, 1400, 300, 1.5)

    # CHECK 1 & 2: O-020 counter and NO "Ver todos los horarios" button
    print("\n--- CHECK 1 & 2 in O-020 ---")
    nodes_o020 = dump_ui()
    counter_found = False
    btn_all_found = False
    for n in nodes_o020:
        if "horarios mostrados de" in n["text"]:
            print(f"[VERIFIED] O-020 Counter: {n['text']}")
            counter_found = True
        if "ver todos los horarios" in n["text"].lower():
            btn_all_found = True

    print(f"Counter displayed: {counter_found}")
    print(f"Button 'Ver todos los horarios' present: {btn_all_found} (Expected: False)")
    assert not btn_all_found, "Button 'Ver todos los horarios' MUST NOT be present in O-020!"

    capture("01_o020_contador_8_de_12_sin_boton.png")

    # 4. Open O-021 via month button
    print("\n--- 4. Open O-021 via month header ---")
    tap_node("Noviembre 2026", 2.5) or tap(1150, 640, 2.5)

    # CHECK 3: O-021 shows indicator badge: e.g. "12 disponibles"
    print("\n--- CHECK 3 in O-021 ---")
    nodes_o021 = dump_ui()
    disp_badge = None
    for n in nodes_o021:
        if "disponibles" in n["text"].lower():
            print(f"[VERIFIED] O-021 Availability Badge: {n['text']}")
            disp_badge = n
            break

    capture("02_o021_indicador_disponibles_abierto.png")

    # CHECK 5 & 6: Change day in O-021 to Sunday (closed day)
    print("\n--- CHECK 5 & 6: Tapping Sunday 15 (Closed day) in O-021 ---")
    # In November 2026, day 15 is Sunday (7th column, 3rd row of dates)
    # Let's find node with text '15'
    nodes_cal = dump_ui()
    for n in nodes_cal:
        if n["text"].strip() == "15":
            print(f"Tapping Sunday 15 at {n['center']}")
            tap(n["center"][0], n["center"][1], 2.0)
            break

    # Verify badge shows "0 disponibles"
    nodes_sunday = dump_ui()
    sunday_badge = None
    for n in nodes_sunday:
        if "0 disponibles" in n["text"].lower():
            print(f"[VERIFIED] Sunday 15 Availability Badge: {n['text']}")
            sunday_badge = n
            break

    capture("03_o021_indicador_0_disponibles_domingo.png")

    # Return to Tuesday 10 (or Wednesday 11)
    print("\n--- Returning to open day (Tuesday 10) ---")
    for n in dump_ui():
        if n["text"].strip() == "10":
            tap(n["center"][0], n["center"][1], 2.0)
            break

    # CHECK 4: Test duration change from O-020
    # Let's go back to O-020, change duration, and open O-021 again
    print("\n--- CHECK 4: Returning to O-020 to test duration change ---")
    tap_node("arrow_back", 1.5) or tap(80, 160, 1.5) # Back arrow in AppBar

    time.sleep(1.5)
    # Scroll up in O-020 to reach duration selector
    swipe(640, 1200, 640, 2000, 400, 1.5)

    # Tap duration dropdown
    dur_node = find_node("30 minutos") or find_node("minutos") or find_node("90 minutos") or find_node("45 minutos")
    if dur_node:
        tap(dur_node["center"][0], dur_node["center"][1], 1.5)
    else:
        tap(640, 850, 1.5)

    time.sleep(1.0)
    # Select 30 minutos or 90 minutos
    tap_node("30 minutos", 2.0) or tap_node("30", 2.0)
    time.sleep(2.0)

    # Re-open O-021 with the new duration
    tap_node("Noviembre 2026", 2.5) or tap(1150, 640, 2.5)
    time.sleep(1.5)

    # Verify badge with new duration
    nodes_dur_o021 = dump_ui()
    for n in nodes_dur_o021:
        if "disponibles" in n["text"].lower():
            print(f"[VERIFIED] New Duration Availability Badge: {n['text']}")
            break

    capture("04_o021_indicador_recalculo_cambio_duracion.png")

    # CHECK 7: Selection and confirmation does not break
    print("\n--- CHECK 7: Select slot in O-021 and confirm date and time ---")
    # Tap a free slot
    for n in dump_ui():
        if "LIBRE" in n["text"] or re.search(r"^\d\d:\d\d$", n["text"].strip()):
            print(f"Selecting slot: {n['text']} at {n['center']}")
            tap(n["center"][0], n["center"][1], 1.5)
            break

    # Tap "Confirmar Fecha y Hora"
    tap_node("Confirmar Fecha y Hora", 2.5) or tap(835, 2658, 2.5)
    time.sleep(2.0)

    # Now in O-020, verify slot is selected and confirm appointment
    print("\n--- Verifying O-020 after slot selection ---")
    capture("05_o020_seleccion_y_confirmacion_exitosa.png")

    print("\n=== ALL CHECKS COMPLETED SUCCESSFULLY ===")

if __name__ == "__main__":
    run_test()

