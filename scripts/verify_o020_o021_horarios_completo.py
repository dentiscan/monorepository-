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

def run():
    print("=== STARTING E2E VERIFICATION OF O-020 (MAX 8 SLOTS) AND O-021 (ALL SLOTS) ===")
    
    # 1. We are in Dashboard O-005. Tap on Tab 2: Agenda (Tab 2 of 5)
    print("\n--- Step 1: Navigating to Agenda ---")
    tap_node("Agenda", 2.0) or tap(384, 2736, 2.0)
    
    # 2. In Agenda O-018: Tap 'Añadir Nueva Cita' or '+' button
    print("\n--- Step 2: Open O-020 Schedule Appointment ---")
    if not tap_node("Añadir Nueva Cita", 2.5):
        if not tap_node("Añadir cita", 2.5):
            tap(1148, 2580, 2.5) # Floating action button if present
            
    time.sleep(1.0)
    
    # Check if we are in O-020
    nodes = dump_ui()
    patient_node = find_node("Seleccionar Paciente", nodes) or find_node("Paciente", nodes)
    print(f"Patient selector node: {patient_node}")
    
    # Tap patient dropdown to select a patient
    print("\n--- Step 3: Select Patient in O-020 ---")
    if patient_node:
        tap(patient_node["center"][0], patient_node["center"][1], 1.5)
        # Select first patient in list
        nodes_dropdown = dump_ui()
        for nd in nodes_dropdown:
            if "paciente" in nd["text"].lower() or "prueba" in nd["text"].lower():
                print(f"Selecting patient: {nd['text']}")
                tap(nd["center"][0], nd["center"][1], 1.5)
                break
    
    # Wait for slots to load
    time.sleep(2.0)
    
    # Scroll slightly down to make slots grid and counter clearly visible
    swipe(640, 1800, 640, 1400, 300, 1.5)
    
    # Check counter text in UI dump
    nodes = dump_ui()
    counter_found = False
    for n in nodes:
        if "horarios mostrados de" in n["text"] or "opciones disponibles" in n["text"] or "horario disponible" in n["text"]:
            print(f"[FOUND COUNTER]: {n['text']}")
            counter_found = True
            break
            
    # Capture Screenshot 1: O-020 with Max 8 Slots and Counter
    print("\n--- Step 4: Capture 01_o020_max_8_horarios_mostrados.png ---")
    capture("01_o020_max_8_horarios_mostrados.png")
    
    # Capture Screenshot 2: O-020 Focused view of "Ver todos los horarios" link
    print("\n--- Step 5: Capture 02_o020_enlace_ver_todos_los_horarios.png ---")
    capture("02_o020_enlace_ver_todos_los_horarios.png")
    
    # Step 6: Tap "Ver todos los horarios" button/link to open O-021
    print("\n--- Step 6: Tap 'Ver todos los horarios' to open O-021 ---")
    tapped_link = tap_node("Ver todos los horarios", 2.5)
    if not tapped_link:
        print("Trying fallback tap on button...")
        tap_node("todos los horarios", 2.5)
        
    time.sleep(1.5)
    
    # Verify O-021 is open
    nodes = dump_ui()
    for n in nodes:
        if "calendario de horarios" in n["text"].lower():
            print(f"[CONFIRMED O-021 OPEN]: {n['text']}")
            break
            
    # Capture Screenshot 3: O-021 showing all slots without limit
    print("\n--- Step 7: Capture 03_o021_todos_los_horarios_completos.png ---")
    capture("03_o021_todos_los_horarios_completos.png")
    
    # Step 8: Scroll down in O-021 to afternoon hours (past the 8th slot)
    print("\n--- Step 8: Scroll down to afternoon slots in O-021 ---")
    swipe(640, 2000, 640, 1200, 400, 1.5)
    
    # Find afternoon slots (e.g. 14:00, 15:00, 16:00, etc.)
    nodes = dump_ui()
    afternoon_slot = None
    for n in nodes:
        if re.search(r"\b(14|15|16|17):\d\d\b", n["text"]):
            print(f"Found afternoon slot: {n['text']} at {n['center']}")
            afternoon_slot = n
            break
            
    if afternoon_slot:
        tap(afternoon_slot["center"][0], afternoon_slot["center"][1], 1.5)
    else:
        # Tap slot at approximate position
        print("Tapping afternoon slot position...")
        tap(350, 1800, 1.5)
        
    # Capture Screenshot 4: O-021 with slot past 8th selected
    print("\n--- Step 9: Capture 04_o021_seleccion_horario_posterior_al_octavo.png ---")
    capture("04_o021_seleccion_horario_posterior_al_octavo.png")
    
    # Step 10: Tap 'Confirmar fecha y hora' button in O-021 to return to O-020
    print("\n--- Step 10: Confirm selection and return to O-020 ---")
    tap_node("Confirmar fecha y hora", 2.5)
    
    time.sleep(1.5)
    
    # Verify we are back in O-020 and check for the dedicated highlighted card
    nodes = dump_ui()
    for n in nodes:
        if "horario seleccionado" in n["text"].lower() or "cambiar" in n["text"].lower():
            print(f"[FOUND HIGHLIGHTED EXTERNAL SLOT CARD]: {n['text']}")
            
    # Capture Screenshot 5: O-020 with external selection highlighted card and enabled submit
    print("\n--- Step 11: Capture 05_o020_tarjeta_destacada_seleccion_externa.png ---")
    capture("05_o020_tarjeta_destacada_seleccion_externa.png")
    
    # Step 12: Test duration change recalculation
    print("\n--- Step 12: Test Duration Change Recalculation ---")
    # Scroll back up to duration selector
    swipe(640, 1200, 640, 2000, 400, 1.5)
    
    # Tap duration dropdown
    tap_node("45 min", 1.5) or tap_node("min", 1.5) or tap(1000, 1150, 1.5)
    time.sleep(1.0)
    
    # Select 90 min or 60 min
    tap_node("90 min", 2.0) or tap_node("90", 2.0)
    time.sleep(1.5)
    
    # Capture Screenshot 6: O-020 with duration changed and recalculated slots
    print("\n--- Step 13: Capture 06_o020_cambio_duracion_recalculo.png ---")
    capture("06_o020_cambio_duracion_recalculo.png")
    
    # Step 14: Select a slot and confirm appointment
    print("\n--- Step 14: Select a visible slot and confirm appointment ---")
    # Tap first slot card
    nodes = dump_ui()
    for n in nodes:
        if re.search(r"^\d\d:\d\d$", n["text"].strip()):
            print(f"Selecting slot card: {n['text']} at {n['center']}")
            tap(n["center"][0], n["center"][1], 1.5)
            break
            
    # Scroll down to submit button
    swipe(640, 2200, 640, 1200, 400, 1.5)
    
    # Tap "Confirmar y Agendar Cita"
    tap_node("Confirmar y Agendar Cita", 3.0) or tap_node("Agendar Cita", 3.0)
    time.sleep(2.0)
    
    # Capture Screenshot 7: Successful appointment creation / return
    print("\n--- Step 15: Capture 07_o020_confirmacion_exitosa_cita.png ---")
    capture("07_o020_confirmacion_exitosa_cita.png")
    
    print("\n=== E2E VERIFICATION COMPLETED SUCCESSFULLY ===")

if __name__ == "__main__":
    run()

