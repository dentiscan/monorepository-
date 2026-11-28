import subprocess
import time
import shutil
import os
import xml.etree.ElementTree as ET
import re

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
SCREENSHOTS_DIR = r"c:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(SCREENSHOTS_DIR, exist_ok=True)
os.makedirs(ARTIFACTS_DIR, exist_ok=True)

def sh(cmd):
    return subprocess.run([ADB, "-s", DEV, "shell", cmd], capture_output=True, text=True)

def dump_ui():
    sh("uiautomator dump /sdcard/uidump.xml")
    subprocess.run([ADB, "-s", DEV, "pull", "/sdcard/uidump.xml", "scratch_uidump.xml"], capture_output=True)
    return ET.parse("scratch_uidump.xml")

def capture(filename):
    remote = f"/sdcard/{filename}"
    local_doc = os.path.join(SCREENSHOTS_DIR, filename)
    local_art = os.path.join(ARTIFACTS_DIR, filename)
    sh(f"screencap -p {remote}")
    subprocess.run([ADB, "-s", DEV, "pull", remote, local_doc], capture_output=True)
    shutil.copy2(local_doc, local_art)
    sh(f"rm -f {remote}")
    print(f"Captured: {filename} -> {local_doc} and {local_art}")

# 1. Reset scroll to top
print("Resetting to top of O-016...")
for _ in range(3):
    sh("input swipe 640 1000 640 1900 200")
    time.sleep(0.4)

time.sleep(1.0)
capture("01_o016_directorio_pacientes_inicial_en_tratamiento_inactivo.png")

# 2. Scroll to show prueba06, 07, 08, 10
print("Scrolling to mid/bottom...")
sh("input swipe 640 1800 640 1100 350")
time.sleep(0.8)
sh("input swipe 640 1800 640 1200 350")
time.sleep(1.0)
capture("02_o016_scroll_completado_requiere_radiografia_deuda_al_dia.png")

# Reset to top
for _ in range(3):
    sh("input swipe 640 1000 640 1900 200")
    time.sleep(0.3)
time.sleep(0.8)

# 3. Open Filter Modal O-017
print("Tapping Filters button [908, 240]...")
sh("input tap 908 240")
time.sleep(1.5)
capture("03_o017_modal_filtros_pacientes.png")

# 4. In Filter Modal, tap "EN TRATAMIENTO" and Apply
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'En Tratamiento' in text or 'EN TRATAMIENTO' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            print(f"Tapping 'En Tratamiento' filter chip at {cx}, {cy}...")
            sh(f"input tap {cx} {cy}")
            time.sleep(0.5)
            break

# Tap "Aplicar Filtros"
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Aplicar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            print(f"Tapping 'Aplicar' at {cx}, {cy}...")
            sh(f"input tap {cx} {cy}")
            time.sleep(1.5)
            break

capture("04_o120_directorio_filtrado_en_tratamiento.png")

# 5. Open Filters again, clear or select "Con Deuda" / "DEUDA"
sh("input tap 908 240")
time.sleep(1.5)
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Limpiar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            sh(f"input tap {cx} {cy}")
            time.sleep(0.5)
            break

tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Deuda' in text or 'DEUDA' in text or 'Con deuda' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            print(f"Tapping 'Deuda' filter chip at {cx}, {cy}...")
            sh(f"input tap {cx} {cy}")
            time.sleep(0.5)
            break

# Tap Apply
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Aplicar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            sh(f"input tap {cx} {cy}")
            time.sleep(1.5)
            break

capture("05_o120_directorio_filtrado_deuda.png")

# 6. Filter by "REQUIERE RADIOGRAFÍA"
sh("input tap 908 240")
time.sleep(1.5)
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Limpiar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            sh(f"input tap {cx} {cy}")
            time.sleep(0.5)
            break

tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Radiografía' in text or 'Rayos X' in text or 'REQUIERE' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            print(f"Tapping 'Requiere Radiografía' filter chip at {cx}, {cy}...")
            sh(f"input tap {cx} {cy}")
            time.sleep(0.5)
            break

tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Aplicar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            sh(f"input tap {cx} {cy}")
            time.sleep(1.5)
            break

capture("06_o120_directorio_filtrado_requiere_radiografia.png")

# 7. Clear filters and perform search "prueba10"
sh("input tap 908 240")
time.sleep(1.5)
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Limpiar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            sh(f"input tap {cx} {cy}")
            time.sleep(0.5)
            break
tree = dump_ui()
for n in tree.iter():
    text = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
    if 'Aplicar' in text:
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.attrib['bounds'])
        if m:
            cx, cy = (int(m.group(1)) + int(m.group(3))) // 2, (int(m.group(2)) + int(m.group(4))) // 2
            sh(f"input tap {cx} {cy}")
            time.sleep(1.5)
            break

print("Typing search query 'prueba10'...")
sh("input tap 640 420")
time.sleep(0.5)
sh("input text prueba10")
time.sleep(0.5)
sh("input keyevent 111") # hide keyboard
time.sleep(1.5)
capture("07_o121_busqueda_dinamica_prueba10.png")

# 8. Reload / refresh directory
print("Clearing search and refreshing...")
sh("input tap 640 420")
time.sleep(0.5)
sh("input keyevent KEYCODE_MOVE_END")
for _ in range(15):
    sh("input keyevent 67")
time.sleep(0.3)
sh("input keyevent 111") # hide keyboard
time.sleep(1.0)

# Pull-to-refresh swipe down
sh("input swipe 640 800 640 1800 400")
time.sleep(2.5)
capture("08_o016_directorio_recargado_persistencia.png")

print("All screenshots successfully captured!")

