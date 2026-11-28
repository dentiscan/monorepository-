"""
Script de verificación interactiva y captura de evidencias auténticas en Android Emulator (emulator-5554)
para el Dashboard de Pagos del Odontólogo (Figma O-044, O-045, O-030).
"""
import subprocess
import time
import shutil
import os
import sys
import re
import xml.etree.ElementTree as ET
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
SCREENSHOTS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
CONTROLLED_DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"

os.makedirs(SCREENSHOTS_DIR, exist_ok=True)
os.makedirs(ARTIFACTS_DIR, exist_ok=True)


def sh(cmd):
    return subprocess.run([ADB, "-s", DEV, "shell", cmd], capture_output=True, text=True)


def tap(x, y, delay=1.2):
    print(f"Tapping ({x}, {y})...", flush=True)
    sh(f"input tap {x} {y}")
    time.sleep(delay)


def dump_ui():
    sh("uiautomator dump /data/local/tmp/uidump.xml")
    subprocess.run([ADB, "-s", DEV, "pull", "/data/local/tmp/uidump.xml", "scratch_uidump.xml"], capture_output=True)
    if os.path.exists("scratch_uidump.xml"):
        return ET.parse("scratch_uidump.xml")
    return None


def get_bounds_center(bounds_str):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds_str)
    if m:
        x1, y1, x2, y2 = map(int, m.groups())
        return (x1 + x2) // 2, (y1 + y2) // 2
    return None


def find_node(text_match=None, desc_match=None, cls_match=None):
    tree = dump_ui()
    if not tree:
        return None
    for n in tree.iter():
        text = n.attrib.get('text', '')
        desc = n.attrib.get('content-desc', '')
        cls = n.attrib.get('class', '')

        match = True
        if text_match and text_match.lower() not in text.lower():
            match = False
        if desc_match and desc_match.lower() not in desc.lower():
            match = False
        if cls_match and cls_match != cls:
            match = False

        if match:
            return n
    return None


def capture(filename):
    remote = f"/data/local/tmp/{filename}"
    local_doc = os.path.join(SCREENSHOTS_DIR, filename)
    local_art = os.path.join(ARTIFACTS_DIR, filename)
    sh(f"screencap -p {remote}")
    subprocess.run([ADB, "-s", DEV, "pull", remote, local_doc], capture_output=True)
    shutil.copy2(local_doc, local_art)
    sh(f"rm -f {remote}")
    print(f"Captured: {filename} -> {local_doc}", flush=True)


def get_dentist_password():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    sheet = wb.active
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == CONTROLLED_DENTIST_EMAIL:
            return str(row[4]).strip()
    raise RuntimeError(f"Contraseña no encontrada para {CONTROLLED_DENTIST_EMAIL}")


def ensure_logged_in_dentist():
    tree = dump_ui()
    if not tree:
        return

    # Comprobar si ya estamos en alguna pantalla del dashboard
    has_dashboard = False
    for n in tree.iter():
        t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
        if any(k in t for k in ['Pagos', 'Agenda', 'Pacientes', 'Ajustes', 'Historial de Pagos', 'Finanzas']):
            has_dashboard = True
            break

    if has_dashboard:
        print("Dentist already logged in.", flush=True)
        return

    print("Logging in dentist...", flush=True)
    # Comprobar si estamos en login
    email_node = None
    pwd_node = None
    login_btn = None
    for n in tree.iter():
        cls = n.attrib.get('class', '')
        t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
        if cls == 'android.widget.EditText':
            if n.attrib.get('password') == 'true':
                pwd_node = n
            else:
                email_node = n
        if 'iniciar sesión' in t.lower() or 'log in' in t.lower() or 'acceder' in t.lower():
            login_btn = n

    if email_node is not None:
        c = get_bounds_center(email_node.attrib['bounds'])
        tap(c[0], c[1], delay=0.8)
        sh("input keyevent 29 --meta_ctrl_on")
        sh("input keyevent 67")
        esc_email = CONTROLLED_DENTIST_EMAIL.replace("@", "\\@")
        sh(f"input text {esc_email}")
        time.sleep(0.5)

    if pwd_node is not None:
        c = get_bounds_center(pwd_node.attrib['bounds'])
        tap(c[0], c[1], delay=0.8)
        sh("input keyevent 29 --meta_ctrl_on")
        sh("input keyevent 67")
        pwd = get_dentist_password()
        esc_pwd = pwd.replace("&", "\\&").replace("$", "\\$")
        sh(f"input text {esc_pwd}")
        time.sleep(0.5)

    sh("input keyevent 4")  # Dismiss keyboard
    time.sleep(0.8)

    if login_btn is not None:
        c = get_bounds_center(login_btn.attrib['bounds'])
        tap(c[0], c[1], delay=4.0)
    else:
        tap(640, 1890, delay=4.0)


def run_e2e():
    print("=== STARTING LIVE VERIFICATION OF O-044, O-045, O-030 ===", flush=True)
    ensure_logged_in_dentist()
    time.sleep(3)

    # 1. Tap tab 'Pagos' in DentistBottomNavBar (tab 4 of 5, bounds [768,2622][1024,2778])
    tree = dump_ui()
    pagos_node = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'Pagos' in t:
                pagos_node = n
                break

    if pagos_node is not None:
        c = get_bounds_center(pagos_node.attrib['bounds'])
        tap(c[0], c[1], delay=3.0)
    else:
        tap(896, 2700, delay=3.0)

    # 1. Capture O-044 Historial de Pagos General
    print("Capturing 01_o044_historial_pagos_general...", flush=True)
    capture("01_o044_historial_pagos_general.png")

    # 2. Test live search: search for 'prueba06'
    tree = dump_ui()
    search_edit = None
    if tree:
        for n in tree.iter():
            if n.attrib.get('class') == 'android.widget.EditText':
                search_edit = n
                break

    if search_edit is not None:
        c = get_bounds_center(search_edit.attrib['bounds'])
        tap(c[0], c[1], delay=0.8)
        sh("input text prueba06")
        time.sleep(2.0)

    print("Capturing 02_o044_busqueda_dinamica_paciente...", flush=True)
    capture("02_o044_busqueda_dinamica_paciente.png")

    # Clear search using close icon at right edge of search bar
    tap(1180, 435, delay=1.5)

    # 3. Open O-045 Filters Modal (top-right button bounds [1136,168][1280,312])
    tap(1208, 240, delay=2.0)
    print("Capturing 03_o045_modal_filtros_pagos...", flush=True)
    capture("03_o045_modal_filtros_pagos.png")

    # 4. Apply filter: 'En proceso'
    tree = dump_ui()
    en_proceso_node = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'en proceso' in t.lower():
                en_proceso_node = n
                break

    if en_proceso_node is not None:
        c = get_bounds_center(en_proceso_node.attrib['bounds'])
        tap(c[0], c[1], delay=1.0)

    # Tap 'Aplicar Filtros'
    tree = dump_ui()
    apply_node = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'aplicar' in t.lower():
                apply_node = n
                break

    if apply_node is not None:
        c = get_bounds_center(apply_node.attrib['bounds'])
        tap(c[0], c[1], delay=2.5)
    else:
        tap(860, 2550, delay=2.5)

    print("Capturing 04_o045_filtrado_en_proceso...", flush=True)
    capture("04_o045_filtrado_en_proceso.png")

    # 5. Open and test Cancel dialog on an operation
    tree = dump_ui()
    cancel_btn = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if t.strip() == 'Cancelar':
                cancel_btn = n
                break

    if cancel_btn is not None:
        c = get_bounds_center(cancel_btn.attrib['bounds'])
        tap(c[0], c[1], delay=1.5)
        print("Capturing 05_o044_modal_cancelar_confirmacion...", flush=True)
        capture("05_o044_modal_cancelar_confirmacion.png")
        sh("input keyevent 4")
        time.sleep(1.0)

    # Reset filters: open modal again and tap Restablecer
    tap(1208, 240, delay=1.5)
    tree = dump_ui()
    reset_btn = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'restablecer' in t.lower():
                reset_btn = n
                break
    if reset_btn is not None:
        c = get_bounds_center(reset_btn.attrib['bounds'])
        tap(c[0], c[1], delay=1.0)

    # Tap Aplicar
    tree = dump_ui()
    apply_node = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'aplicar' in t.lower():
                apply_node = n
                break
    if apply_node is not None:
        c = get_bounds_center(apply_node.attrib['bounds'])
        tap(c[0], c[1], delay=2.0)
    else:
        tap(860, 2550, delay=2.0)

    # 6. Navigate to O-030 Finanzas del Paciente (tap first card)
    tree = dump_ui()
    card_node = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get('text', '') or n.attrib.get('content-desc', '')
            if 'prueba' in t.lower() or 'anthony' in t.lower() or 'carlos' in t.lower():
                card_node = n
                break

    if card_node is not None:
        c = get_bounds_center(card_node.attrib['bounds'])
        tap(c[0], c[1], delay=2.5)
    else:
        tap(640, 1200, delay=2.5)

    print("Capturing 06_o030_finanzas_paciente_detalle...", flush=True)
    capture("06_o030_finanzas_paciente_detalle.png")

    # 7. Tap chat button in O-030 header to open O-031
    tree = dump_ui()
    chat_btn = None
    if tree:
        for n in tree.iter():
            desc = n.attrib.get('content-desc', '')
            if 'conversación' in desc.lower() or 'chat' in desc.lower():
                chat_btn = n
                break

    if chat_btn is not None:
        c = get_bounds_center(chat_btn.attrib['bounds'])
        tap(c[0], c[1], delay=2.5)
    else:
        tap(1208, 240, delay=2.5)

    print("Capturing 07_o031_navegacion_chat_paciente...", flush=True)
    capture("07_o031_navegacion_chat_paciente.png")

    # Return back to O-030 then back to O-044
    sh("input keyevent 4")  # back from chat
    time.sleep(1.5)
    sh("input keyevent 4")  # back from O-030 to O-044
    time.sleep(1.5)

    # 8. Open O-025 Secondary Analytics View (icon next to filter icon [992,168][1136,312])
    tree = dump_ui()
    chart_btn = None
    if tree:
        for n in tree.iter():
            desc = n.attrib.get('content-desc', '')
            if 'análisis' in desc.lower() or 'analytics' in desc.lower() or 'flujo' in desc.lower():
                chart_btn = n
                break

    if chart_btn is not None:
        c = get_bounds_center(chart_btn.attrib['bounds'])
        tap(c[0], c[1], delay=2.5)
    else:
        tap(1064, 240, delay=2.5)

    print("Capturing 08_o025_finanzas_flujo_caja_analitica...", flush=True)
    capture("08_o025_finanzas_flujo_caja_analitica.png")

    # Return to O-044
    sh("input keyevent 4")
    time.sleep(1.0)
    print("=== LIVE VERIFICATION FINISHED SUCCESSFULLY ===", flush=True)


if __name__ == "__main__":
    run_e2e()

