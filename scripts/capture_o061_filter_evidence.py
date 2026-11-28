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
    subprocess.run([ADB, "-s", DEV, "pull", "/sdcard/uidump.xml", "scratch_uidump_filter.xml"], capture_output=True)
    if os.path.exists("scratch_uidump_filter.xml"):
        try:
            return ET.parse("scratch_uidump_filter.xml")
        except Exception:
            return None
    return None

def find_node(text_sub=None, res_id=None):
    tree = dump_ui()
    if not tree:
        return None
    for n in tree.iter():
        t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
        rid = n.attrib.get('resource-id', '')
        if text_sub and text_sub.lower() in t.lower():
            return n
        if res_id and res_id in rid:
            return n
    return None

def get_node_bounds(node):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.attrib['bounds'])
    if m:
        cx = (int(m.group(1)) + int(m.group(3))) // 2
        cy = (int(m.group(2)) + int(m.group(4))) // 2
        return cx, cy
    return None

def tap_node(text_sub=None, res_id=None):
    n = find_node(text_sub=text_sub, res_id=res_id)
    if n is not None:
        coords = get_node_bounds(n)
        if coords:
            print(f"Tapping '{text_sub or res_id}' at {coords}...")
            sh(f"input tap {coords[0]} {coords[1]}")
            time.sleep(1.2)
            return True
    return False

def capture(filename):
    remote = f"/sdcard/{filename}"
    local_doc = os.path.join(SCREENSHOTS_DIR, filename)
    local_art = os.path.join(ARTIFACTS_DIR, filename)
    sh(f"screencap -p {remote}")
    subprocess.run([ADB, "-s", DEV, "pull", remote, local_doc], capture_output=True)
    shutil.copy2(local_doc, local_art)
    sh(f"rm -f {remote}")
    print(f"Captured: {filename} -> {local_doc} and {local_art}")

def open_filter_modal():
    print("Opening filter modal O-061...")
    tree = dump_ui()
    opened = False
    if tree:
        for n in tree.iter():
            desc = n.attrib.get('content-desc', '') or n.attrib.get('text', '')
            if 'Filtros' in desc or 'HU0056' in desc:
                bounds = get_node_bounds(n)
                if bounds:
                    sh(f"input tap {bounds[0]} {bounds[1]}")
                    opened = True
                    break
    if not opened:
        sh("input tap 1208 240")
    time.sleep(1.5)

def apply_filters():
    print("Applying filters...")
    tap_node("Aplicar")
    time.sleep(1.5)

def main():
    print("Beginning O-061 and O-018 filter verification...")

    # Ensure in Agenda Odontológica
    tree = dump_ui()
    text_content = ""
    if tree:
        for n in tree.iter():
            text_content += (n.attrib.get('text', '') or n.attrib.get('content-desc', '')) + " "
    if "Agenda Odontológica" not in text_content:
        # Tap Tab 2
        sh("input tap 384 2700")
        time.sleep(2.0)

    # 1. Open Filter Modal O-061
    open_filter_modal()
    time.sleep(1.2)

    # Scroll down slightly inside modal if needed to view all options
    # Capture 1: Modal O-061 showing "Tipo de Cita" with the 5 options
    capture("01_o061_modal_filtros_tipo_de_cita_5_opciones.png")

    # 2. Tap "Primera Consulta" and apply
    print("Testing Filter: Primera Consulta...")
    tap_node("Primera Consulta")
    apply_filters()
    time.sleep(1.2)
    capture("02_o018_filtrado_primera_consulta.png")

    # 3. Open modal, tap "Revisión X-Ray / Diagnóstico" and apply
    print("Testing Filter: Revisión X-Ray / Diagnóstico...")
    open_filter_modal()
    tap_node("Revisión X-Ray / Diagnóstico")
    apply_filters()
    time.sleep(1.2)
    capture("03_o018_filtrado_revision_xray_diagnostico.png")

    # 4. Open modal, tap "Procedimientos (Endodoncia, Resina)" and apply
    print("Testing Filter: Procedimientos...")
    open_filter_modal()
    tap_node("Procedimientos (Endodoncia, Resina)")
    apply_filters()
    time.sleep(1.2)
    capture("04_o018_filtrado_procedimientos.png")

    # 5. Open modal, tap "Mantenimiento / Limpieza" and apply
    print("Testing Filter: Mantenimiento / Limpieza...")
    open_filter_modal()
    tap_node("Mantenimiento / Limpieza")
    apply_filters()
    time.sleep(1.2)
    capture("05_o018_filtrado_mantenimiento_limpieza.png")

    # 6. Open modal, tap "Limpiar Todo" and apply
    print("Testing: Limpiar Todo...")
    open_filter_modal()
    tap_node("Limpiar Todo")
    apply_filters()
    time.sleep(1.2)
    capture("06_o018_filtros_combinados_limpiar_todo.png")

    print("All filter captures successfully completed!")

if __name__ == "__main__":
    main()
