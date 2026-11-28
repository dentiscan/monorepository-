"""
Script de verificación y captura de evidencias auténticas en Android Emulator (emulator-5554)
para el Dashboard de Pagos del Odontólogo (Figma O-044, O-045, O-030).
"""
import subprocess
import time
import shutil
import os
import re
import xml.etree.ElementTree as ET

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
SCREENSHOTS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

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


def capture(filename):
    remote = f"/data/local/tmp/{filename}"
    local_doc = os.path.join(SCREENSHOTS_DIR, filename)
    local_art = os.path.join(ARTIFACTS_DIR, filename)
    sh(f"screencap -p {remote}")
    subprocess.run([ADB, "-s", DEV, "pull", remote, local_doc], capture_output=True)
    shutil.copy2(local_doc, local_art)
    sh(f"rm -f {remote}")
    print(f"Captured: {filename} -> {local_doc}", flush=True)


def main():
    print("=== PASO 1: NAVEGACIÓN A PAGOS (O-044) ===", flush=True)
    # Tap Pagos tab (index 4 of 5)
    tap(896, 2700, delay=3.5)
    capture("01_o044_historial_pagos_general.png")

    print("=== PASO 2: BÚSQUEDA DINÁMICA DE PACIENTE ===", flush=True)
    # Tap search box
    tap(640, 435, delay=0.8)
    sh("input text prueba06")
    time.sleep(2.5)
    # Dismiss keyboard if open
    sh("input tap 100 2760")
    time.sleep(0.8)
    capture("02_o044_busqueda_dinamica_paciente.png")

    # Clear search
    print("Clearing search...", flush=True)
    tap(1180, 435, delay=2.0)

    print("=== PASO 3: MODAL DE FILTROS (O-045) ===", flush=True)
    # Tap filter icon in top right
    tap(1208, 240, delay=2.0)
    capture("03_o045_modal_filtros_pagos.png")

    print("=== PASO 4: APLICAR FILTRO 'EN PROCESO' ===", flush=True)
    tree = dump_ui()
    en_proceso_node = None
    apply_node = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
            if "en proceso" in t.lower() and en_proceso_node is None:
                en_proceso_node = n
            if "aplicar" in t.lower() and apply_node is None:
                apply_node = n

    if en_proceso_node is not None:
        c = get_bounds_center(en_proceso_node.attrib["bounds"])
        tap(c[0], c[1], delay=1.0)
    else:
        tap(770, 1500, delay=1.0)

    # Tap Aplicar Filtros
    if apply_node is not None:
        c = get_bounds_center(apply_node.attrib["bounds"])
        tap(c[0], c[1], delay=2.5)
    else:
        tap(860, 2550, delay=2.5)

    capture("04_o045_filtrado_en_proceso.png")

    print("=== PASO 5: MODAL DE CONFIRMACIÓN DE CANCELACIÓN ===", flush=True)
    tree = dump_ui()
    cancel_btn = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
            if t.strip() == "Cancelar":
                cancel_btn = n
                break

    if cancel_btn is not None:
        c = get_bounds_center(cancel_btn.attrib["bounds"])
        tap(c[0], c[1], delay=1.5)
    else:
        tap(1050, 1475, delay=1.5)

    capture("05_o044_modal_cancelar_confirmacion.png")

    # Dismiss cancel dialog
    tap(300, 1600, delay=1.0)  # Tap 'Volver' or dismiss
    sh("input keyevent 4")
    time.sleep(1.0)

    # Reset filters: open modal, tap Restablecer, tap Aplicar
    print("Resetting filters...", flush=True)
    tap(1208, 240, delay=1.5)
    tree = dump_ui()
    reset_btn = None
    apply_btn = None
    if tree:
        for n in tree.iter():
            t = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
            if "restablecer" in t.lower() and reset_btn is None:
                reset_btn = n
            if "aplicar" in t.lower() and apply_btn is None:
                apply_btn = n

    if reset_btn is not None:
        c = get_bounds_center(reset_btn.attrib["bounds"])
        tap(c[0], c[1], delay=1.0)
    else:
        tap(250, 2550, delay=1.0)

    if apply_btn is not None:
        c = get_bounds_center(apply_btn.attrib["bounds"])
        tap(c[0], c[1], delay=2.5)
    else:
        tap(860, 2550, delay=2.5)

    print("=== PASO 6: DETALLE FINANCIERO DEL PACIENTE (O-030) ===", flush=True)
    # Tap first operation card
    tap(640, 1200, delay=3.0)
    capture("06_o030_finanzas_paciente_detalle.png")

    print("=== PASO 7: NAVEGACIÓN AL CHAT CLÍNICO (O-031) ===", flush=True)
    # Tap chat icon in header
    tap(1208, 240, delay=3.0)
    capture("07_o031_navegacion_chat_paciente.png")

    # Go back to O-030
    sh("input keyevent 4")
    time.sleep(1.5)
    # Go back to O-044
    sh("input keyevent 4")
    time.sleep(2.0)

    print("=== PASO 8: VISTA SECUNDARIA DE ANALÍTICA (O-025) ===", flush=True)
    # Tap analytics chart icon at (1064, 240)
    tap(1064, 240, delay=3.0)
    capture("08_o025_finanzas_flujo_caja_analitica.png")

    # Return to O-044
    sh("input keyevent 4")
    time.sleep(1.0)

    print("=== TODAS LAS CAPTURAS COMPLETADAS CON ÉXITO ===", flush=True)


if __name__ == "__main__":
    main()

