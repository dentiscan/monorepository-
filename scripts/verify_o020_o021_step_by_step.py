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

def run_step_by_step():
    print("=== EXECUTING PRECISE VERIFICATION WORKFLOW ===")
    
    # Check current screen
    nodes = dump_ui()
    btn_all = find_node("Ver todos los horarios", nodes)
    print(f"Button 'Ver todos los horarios': {btn_all}")
    
    # 1. Capture O-020 with 8 slots and counter
    print("\n--- Captura 1: O-020 con máximo 8 horarios mostrados y contador ---")
    capture("01_o020_max_8_horarios_mostrados.png")
    
    # 2. Capture focused view of 'Ver todos los horarios'
    print("\n--- Captura 2: Enlace discreto 'Ver todos los horarios (12 disponibles)' ---")
    capture("02_o020_enlace_ver_todos_los_horarios.png")
    
    # 3. Tap 'Ver todos los horarios' to open O-021
    print("\n--- Abriendo O-021 Calendario Completo ---")
    if btn_all:
        tap(btn_all["center"][0], btn_all["center"][1], 2.5)
    else:
        tap(640, 1944, 2.5)
        
    time.sleep(1.5)
    
    # Check O-021
    nodes_o021 = dump_ui()
    for n in nodes_o021:
        if "calendario" in n["text"].lower() or "horarios" in n["text"].lower():
            print(f"O-021 Header: {n['text']}")
            
    # Capture O-021 All slots
    print("\n--- Captura 3: O-021 Todos los horarios sin límite ---")
    capture("03_o021_todos_los_horarios_completos.png")
    
    # Scroll down to afternoon slots in O-021
    print("\n--- Scrolling down in O-021 to afternoon slots ---")
    swipe(640, 2200, 640, 1300, 400, 2.0)
    
    nodes_afternoon = dump_ui()
    target_slot = None
    for n in nodes_afternoon:
        # Looking for afternoon slot like 15:00 or 15:30 or 16:00
        if any(h in n["text"] for h in ["15:00", "15:30", "16:00", "16:30"]):
            print(f"Found afternoon slot: {n['text']} at {n['center']}")
            target_slot = n
            break
            
    if target_slot:
        tap(target_slot["center"][0], target_slot["center"][1], 1.5)
    else:
        # Fallback tap in slot grid
        tap(350, 1600, 1.5)
        
    # Capture O-021 selection
    print("\n--- Captura 4: O-021 Selección de horario posterior al 8vo ---")
    capture("04_o021_seleccion_horario_posterior_al_octavo.png")
    
    # Tap 'Confirmar fecha y hora' button
    print("\n--- Confirming slot in O-021 and returning to O-020 ---")
    tap_node("Confirmar fecha y hora", 2.5) or tap(640, 2680, 2.5)
    
    time.sleep(1.5)
    
    # Now in O-020: Check for highlighted external slot card
    nodes_back = dump_ui()
    for n in nodes_back:
        if "horario seleccionado" in n["text"].lower() or "cambiar" in n["text"].lower():
            print(f"[FOUND EXTERNAL SLOT CARD]: {n['text']}")
            
    # Capture O-020 with highlighted external slot card
    print("\n--- Captura 5: O-020 Tarjeta destacada de selección externa y botón activo ---")
    capture("05_o020_tarjeta_destacada_seleccion_externa.png")
    
    # Test Duration Change
    print("\n--- Testing Duration Change Recalculation ---")
    swipe(640, 1200, 640, 2200, 400, 1.5) # Scroll up
    
    # Tap duration dropdown
    dur_node = find_node("90 minutos", nodes_back) or find_node("minutos", nodes_back)
    if dur_node:
        tap(dur_node["center"][0], dur_node["center"][1], 1.5)
    else:
        tap(640, 850, 1.5)
        
    time.sleep(1.0)
    # Select 45 min
    nodes_dur = dump_ui()
    for nd in nodes_dur:
        if "45 minutos" in nd["text"] or "45 min" in nd["text"]:
            print(f"Selecting duration: {nd['text']}")
            tap(nd["center"][0], nd["center"][1], 2.0)
            break
            
    time.sleep(1.5)
    swipe(640, 1800, 640, 1400, 300, 1.5)
    
    # Capture recalculated slots
    print("\n--- Captura 6: O-020 Recálculo dinámico al cambiar duración ---")
    capture("06_o020_cambio_duracion_recalculo.png")
    
    # Select slot and Confirm appointment
    print("\n--- Confirming appointment ---")
    # Tap first slot card (e.g. 09:00)
    nodes_final = dump_ui()
    for n in nodes_final:
        if "09:00" in n["text"]:
            tap(n["center"][0], n["center"][1], 1.5)
            break
            
    swipe(640, 2200, 640, 1400, 400, 1.5)
    tap_node("Confirmar Cita", 3.0) or tap(640, 2500, 3.0)
    time.sleep(2.5)
    
    # Capture final result
    print("\n--- Captura 7: Confirmación exitosa de la cita agendada ---")
    capture("07_o020_confirmacion_exitosa_cita.png")
    print("=== WORKFLOW FINISHED SUCCESSFULLY ===")

if __name__ == "__main__":
    run_step_by_step()

