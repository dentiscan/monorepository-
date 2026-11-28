import subprocess
import time
import shutil
import os
import xml.etree.ElementTree as ET
import re
import openpyxl
import sys

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
SCREENSHOTS_DIR = r"c:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
TARGET_EMAIL = "dr.controlled.qa@dentiscan.pe"

os.makedirs(SCREENSHOTS_DIR, exist_ok=True)
os.makedirs(ARTIFACTS_DIR, exist_ok=True)

def sh(cmd):
    return subprocess.run([ADB, "-s", DEV, "shell", cmd], capture_output=True, text=True)

def dump_ui():
    sh("uiautomator dump /sdcard/uidump.xml")
    subprocess.run([ADB, "-s", DEV, "pull", "/sdcard/uidump.xml", "scratch_uidump_o018.xml"], capture_output=True)
    if os.path.exists("scratch_uidump_o018.xml"):
        try:
            return ET.parse("scratch_uidump_o018.xml")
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

def ensure_logged_in_as_dentist():
    tree = dump_ui()
    text_content = ""
    if tree:
        for n in tree.iter():
            text_content += (n.attrib.get('text', '') or n.attrib.get('content-desc', '')) + " "

    # Check if already on dentist screens (Agenda, Pacientes, Inicio)
    if "Agenda Odontológica" in text_content or "Directorio de Pacientes" in text_content or "Pacientes" in text_content:
        print("Already in Dentist portal.")
        return

    # Check if on login screen
    if "Iniciar Sesión" in text_content or "Correo Electrónico" in text_content or "Contraseña" in text_content:
        print("On login screen, performing login...")
        wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
        sheet = wb.active
        pwd = None
        for row in sheet.iter_rows(values_only=True):
            if row and len(row) >= 5 and str(row[3]).strip() == TARGET_EMAIL:
                pwd = str(row[4]).strip()
                break
        if not pwd:
            raise RuntimeError(f"Password not found for {TARGET_EMAIL}")

        # Tap email field
        sh("input tap 640 1186")
        time.sleep(0.5)
        # Select all and delete
        sh("input keyevent 29 --meta_ctrl_on") # Ctrl+A
        sh("input keyevent 67")
        escaped_email = TARGET_EMAIL.replace("@", "\\@")
        sh(f"input text {escaped_email}")
        time.sleep(0.5)
        sh("input keyevent 61") # TAB
        time.sleep(0.5)
        escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
        sh(f"input text {escaped_pwd}")
        time.sleep(0.5)
        sh("input keyevent 111") # dismiss keyboard
        time.sleep(0.5)
        sh("input tap 640 1851") # tap login button
        time.sleep(4.0)

def navigate_to_agenda():
    print("Navigating to Agenda Odontológica (O-018)...")
    # Tap Agenda on bottom bar (second tab, approx x=324, y=2600)
    tree = dump_ui()
    tapped = False
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'Agenda' in t:
                bounds = get_node_bounds(n)
                if bounds and bounds[1] > 2000: # Bottom nav bar
                    sh(f"input tap {bounds[0]} {bounds[1]}")
                    tapped = True
                    break
    if not tapped:
        # Fallback to standard bottom bar tab 2 coords
        sh("input tap 324 2636")
    time.sleep(2.0)

def main():
    ensure_logged_in_as_dentist()
    navigate_to_agenda()
    time.sleep(1.5)

    # 1. Reset scroll to top
    print("Resetting to top of Agenda...")
    for _ in range(3):
        sh("input swipe 640 800 640 1800 200")
        time.sleep(0.3)
    time.sleep(1.0)

    # Ensure "Todos" filter is selected (approx x=120, y=395)
    tap_node("Todos")
    time.sleep(1.0)

    # Capture 1: Top of agenda showing 09:00 PRIMERA CONSULTA and 10:00 REVISIÓN X-RAY
    capture("01_o018_agenda_primera_consulta_y_revision_xray.png")

    # Capture 2: Scroll down to show 11:30 ENDODONCIA and 14:00 PROCEDIMIENTOS
    print("Scrolling to mid section...")
    sh("input swipe 640 1400 640 900 300")
    time.sleep(1.0)
    capture("02_o018_agenda_endodoncia_y_procedimientos.png")

    # Capture 3: Scroll down to bottom to show 15:00 DIAGNÓSTICO and 16:00 LIMPIEZA (CANCELADA)
    print("Scrolling to bottom section...")
    sh("input swipe 640 1600 640 900 300")
    time.sleep(1.0)
    capture("03_o018_agenda_diagnostico_y_limpieza_cancelada.png")

    # Reset back to top
    for _ in range(3):
        sh("input swipe 640 800 640 1800 200")
        time.sleep(0.3)
    time.sleep(1.0)

    # Capture 4: Open detail modal ("Ver") on the first appointment
    print("Opening appointment detail modal...")
    ver_tapped = False
    tree = dump_ui()
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if t == 'Ver':
                bounds = get_node_bounds(n)
                if bounds:
                    sh(f"input tap {bounds[0]} {bounds[1]}")
                    ver_tapped = True
                    break
    if not ver_tapped:
        sh("input tap 1140 750")
    time.sleep(1.5)
    capture("04_o018_modal_detalle_cita.png")

    # Close modal (tap outside or close icon)
    sh("input keyevent 4") # Back key
    time.sleep(1.0)

    # Capture 5: Tap "Mañana" filter chip
    print("Applying 'Mañana' filter...")
    tap_node("Mañana")
    time.sleep(1.2)
    capture("05_o018_agenda_filtros_horarios.png")

    # Capture 6: Tap "Todos" and pull to refresh
    print("Restoring 'Todos' and refreshing...")
    tap_node("Todos")
    time.sleep(0.8)
    sh("input swipe 640 800 640 1600 400") # pull to refresh
    time.sleep(2.0)
    capture("06_o018_agenda_recargada_persistencia.png")

    print("All 6 evidences successfully captured!")

if __name__ == "__main__":
    main()
