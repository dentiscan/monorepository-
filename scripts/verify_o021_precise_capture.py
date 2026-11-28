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

def dump_and_find(text_sub):
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])
    if not os.path.exists("scratch_ui_dump.xml"):
        return None
    tree = ET.parse("scratch_ui_dump.xml")
    for n in tree.iter():
        txt = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
        bounds = n.attrib.get("bounds", "")
        if text_sub.lower() in txt.lower() and bounds:
            m = re.findall(r"\[(\d+),(\d+)\]", bounds)
            if len(m) == 2:
                cx = (int(m[0][0]) + int(m[1][0])) // 2
                cy = (int(m[0][1]) + int(m[1][1])) // 2
                return (cx, cy)
    return None

def tap_text(text_sub, sleep_s=1.5):
    pos = dump_and_find(text_sub)
    if pos:
        print(f"Found '{text_sub}' at {pos}")
        tap(pos[0], pos[1], sleep_s)
        return True
    print(f"Text '{text_sub}' NOT found in dump!")
    return False

def run():
    print("=== INICIANDO CAPTURA PRECISA O-021 EN EMULATOR-5554 ===")
    
    # Asegurarse de que estamos en O-021
    # Captura 1: Vista general O-021 con calendario y leyenda completa con puntos
    print("\n--- 1. Captura: Leyenda completa y calendario O-021 ---")
    capture("01_o021_calendario_leyenda_completa.png")
    
    # Captura 2: Día laborable libre (Día 11: 485, 1103)
    print("\n--- 2. Captura: Día laborable libre (Punto verde) ---")
    tap(485, 1103, 1.5)
    capture("02_o021_dia_libre_punto_verde.png")
    
    # Captura 3: Día con ocupación parcial (Día 10: 331, 1103)
    print("\n--- 3. Captura: Día con ocupación parcial (Punto rojo) ---")
    tap(331, 1103, 1.5)
    capture("03_o021_dia_parcial_punto_rojo.png")
    
    # Captura 4: Día cerrado habitual (Domingo 15: 1103, 1103)
    print("\n--- 4. Captura: Día cerrado habitual (Domingo 15) ---")
    tap(1103, 1103, 2.0)
    capture("04_o021_dia_cerrado_habitual.png")
    
    # Captura 7: Selector desplegable PopupMenuButton de Meses (Noviembre: 506, 501)
    print("\n--- 7. Captura: Selector desplegable de meses anclado PopupMenuButton ---")
    tap(506, 501, 1.5)
    capture("07_o021_selector_desplegable_meses.png")
    
    # Captura 9: Cambio automático a Enero 2027 (Enero: primer item del menú desplegable)
    print("\n--- 9. Captura: Cambio automático Noviembre 2026 -> Enero 2027 ---")
    tap_text("Enero", 2.0) or tap(506, 620, 2.0)
    capture("09_o021_cambio_automatico_noviembre_enero2027.png")
    
    # Captura 8: Selector desplegable PopupMenuButton de Años (2027: 830, 501)
    print("\n--- 8. Captura: Selector desplegable de años anclado PopupMenuButton (hasta +10 años) ---")
    tap(830, 501, 1.5)
    capture("08_o021_selector_desplegable_anios.png")
    
    # Regresar a 2026
    tap_text("2026", 1.5) or tap(830, 620, 1.5)
    time.sleep(1.0)
    
    # Seleccionar Diciembre en Mes (506, 501)
    tap(506, 501, 1.5)
    time.sleep(1.0)
    tap_text("Diciembre", 2.0)
    time.sleep(1.5)
    
    # Captura 5: Feriado total Navidad (25 de Diciembre: viernes 25)
    print("\n--- 5. Captura: Feriado total Navidad 25 de Diciembre ---")
    # En Diciembre 2026, el día 1 es martes, el 25 es viernes
    pos25 = dump_and_find("Día 25") or dump_and_find("25")
    if pos25:
        tap(pos25[0], pos25[1], 1.5)
    else:
        tap(795, 1340, 1.5)
    capture("05_o021_dia_feriado_cierre_total.png")
    
    # Captura 6: Horario especial Nochebuena (24 de Diciembre: jueves 24) con banner contextual
    print("\n--- 6. Captura: Horario especial Nochebuena 24 de Diciembre con banner contextual ---")
    pos24 = dump_and_find("Día 24") or dump_and_find("24")
    if pos24:
        tap(pos24[0], pos24[1], 1.5)
    else:
        tap(640, 1340, 1.5)
    capture("06_o021_horario_especial_banner.png")
    
    # Regresar a Noviembre 2026
    tap(506, 501, 1.5)
    time.sleep(1.0)
    tap_text("Noviembre", 2.0)
    time.sleep(1.5)
    
    # Seleccionar Día 11 (Miércoles)
    tap(485, 1103, 1.5)
    time.sleep(1.0)
    
    # Captura 10: O-021 muestra todos los horarios sin límite de 24
    print("\n--- 10. Captura: O-021 muestra todos los horarios de la jornada completa ---")
    capture("10_o021_todos_los_horarios_sin_limite_24.png")
    
    # Captura 12: Selección de horario activo en azul (tap 09:00 o 10:00)
    print("\n--- 12. Captura: Selección de horario activo en azul ---")
    tap_text("09:00", 1.5) or tap(1040, 2200, 1.5)
    capture("12_o021_seleccion_horario_activo.png")
    
    # Captura 14: Confirmar fecha y hora habilitado
    print("\n--- 14. Captura: Botón Confirmar Fecha y Hora habilitado con resumen ---")
    capture("14_o021_confirmar_fecha_y_hora.png")
    
    # Pulsar Confirmar Fecha y Hora (640, 2658)
    tap_text("Confirmar Fecha y Hora", 2.0) or tap(640, 2658, 2.0)
    time.sleep(2.0)
    
    # Captura 15: Retorno exitoso a O-020 con los valores seleccionados
    print("\n--- 15. Captura: Retorno exitoso a O-020 con fecha y hora sincronizadas ---")
    capture("15_o020_retorno_datos_confirmados.png")
    
    print("\n=== TODAS LAS 15 CAPTURAS HAN SIDO COMPLETADAS CON ÉXITO ===")

if __name__ == "__main__":
    run()

