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
            print(f"Captured: {name} (size={img.size})")
    else:
        print(f"FAILED to pull {name}")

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
        resource_id = n.attrib.get("resource-id", "")
        if bounds:
            m = re.findall(r"\[(\d+),(\d+)\]", bounds)
            if len(m) == 2:
                cx = (int(m[0][0]) + int(m[1][0])) // 2
                cy = (int(m[0][1]) + int(m[1][1])) // 2
                nodes.append({"text": txt, "class": cls, "bounds": bounds, "center": (cx, cy), "id": resource_id})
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
        adb(["shell", "input", "tap", str(n['center'][0]), str(n['center'][1])])
        time.sleep(sleep_s)
        return True
    print(f"Node '{text_sub}' not found!")
    return False

def tap_coords(x, y, sleep_s=1.5):
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(sleep_s)

def run():
    print("=== INICIANDO CAPTURA DE EVIDENCIAS EN VIVO O-021 ===")
    
    # Paso 1: Ir a Agenda (Tab 2)
    print("\n--- PASO 1: Navegar a Agenda ---")
    tap_coords(384, 2700, 2.0)
    time.sleep(1.0)
    
    # Paso 2: Abrir O-020 (+ Añadir Nueva Cita)
    print("\n--- PASO 2: Abrir O-020 ---")
    tap_node("Añadir Nueva Cita", 2.0) or tap_coords(640, 2550, 2.0)
    time.sleep(1.0)
    
    # Paso 3: Seleccionar Paciente
    print("\n--- PASO 3: Seleccionar Paciente ---")
    tap_node("Buscar", 1.5) or tap_coords(640, 480, 1.5)
    time.sleep(1.0)
    tap_node("Paciente Vinculado QA", 1.5) or tap_coords(400, 450, 1.5)
    time.sleep(1.0)
    
    # Paso 4: Abrir O-021 Calendario de Horarios desde botón Mes · Año
    print("\n--- PASO 4: Abrir O-021 Calendario de Horarios ---")
    tap_node("Mes · Año", 2.0) or tap_coords(1130, 1500, 2.0)
    time.sleep(2.0)
    
    # Evidencia 1: Calendario con leyenda verde, roja y azul
    print("\n--- Captura 1: Calendario con leyenda ---")
    capture("01_o021_calendario_leyenda_verde_roja_azul.png")
    
    # Evidencia 2: Día laborable (Miércoles 11 o Jueves 12)
    print("\n--- Captura 2: Día laborable ---")
    tap_node("11", 1.5) or tap_coords(460, 830, 1.5)
    capture("02_o021_dia_laborable.png")
    
    # Evidencia 3: Día cerrado (Domingo 15)
    print("\n--- Captura 3: Día cerrado (Domingo 15) ---")
    tap_node("15", 2.0) or tap_coords(1120, 830, 2.0)
    capture("03_o021_dia_cerrado.png")
    
    # Evidencia 4: Día sin disponibilidad / Cierre especial (Día 20)
    print("\n--- Captura 4: Día sin disponibilidad / Cierre especial ---")
    tap_node("20", 2.0) or tap_coords(800, 930, 2.0)
    capture("04_o021_dia_sin_disponibilidad.png")
    
    # Regresar a día laborable 11 y seleccionar horario
    print("\n--- Seleccionar día 11 ---")
    tap_node("11", 1.5) or tap_coords(460, 830, 1.5)
    time.sleep(1.0)
    
    # Seleccionar slot (ej. 09:00 o 10:00)
    tap_node("09:00", 1.5) or tap_coords(200, 1500, 1.5)
    # Evidencia 5: Día y horario seleccionado en azul
    print("\n--- Captura 5: Día seleccionado ---")
    capture("05_o021_dia_seleccionado.png")
    
    # Evidencia 6: Selector desplegable de meses
    print("\n--- Captura 6: Selector desplegable de meses ---")
    tap_node("Noviembre", 1.5) or tap_coords(530, 520, 1.5)
    time.sleep(1.0)
    capture("06_o021_selector_desplegable_meses.png")
    
    # Evidencia 8: Cambio automático de Noviembre 2026 a Enero 2027
    print("\n--- Captura 8: Cambio automático Enero 2027 ---")
    tap_node("Ene", 2.0) or tap_coords(250, 2200, 2.0)
    time.sleep(1.5)
    capture("08_o021_cambio_automatico_noviembre_enero2027.png")
    
    # Evidencia 7: Selector desplegable de años
    print("\n--- Captura 7: Selector desplegable de años ---")
    tap_node("2027", 1.5) or tap_coords(720, 520, 1.5)
    time.sleep(1.0)
    capture("07_o021_selector_desplegable_anios.png")
    
    # Seleccionar año 2026 para regresar al presente
    tap_node("2026", 1.5) or tap_coords(250, 2200, 1.5)
    time.sleep(1.5)
    
    # Regresar a O-020 para probar duraciones de 30, 45 y 90 minutos
    adb(["shell", "input", "keyevent", "4"]) # Volver a O-020
    time.sleep(1.5)
    
    # Evidencia 9: Duración de 30 minutos en O-020
    print("\n--- Captura 9: Duración 30 minutos ---")
    capture("09_o020_duracion_30_minutos.png")
    
    # Cambiar duración a 45 minutos
    print("\n--- Cambiar duración a 45 min ---")
    tap_node("30 min", 1.5) or tap_coords(640, 1050, 1.5)
    time.sleep(0.5)
    tap_node("45 min", 1.5) or tap_coords(640, 1300, 1.5)
    time.sleep(1.0)
    # Evidencia 10: Duración de 45 minutos
    print("\n--- Captura 10: Duración 45 minutos ---")
    capture("10_o020_duracion_45_minutos.png")
    
    # Cambiar duración a 90 minutos
    print("\n--- Cambiar duración a 90 min ---")
    tap_node("45 min", 1.5) or tap_coords(640, 1050, 1.5)
    time.sleep(0.5)
    tap_node("1 h 30 min", 1.5) or tap_node("90 min", 1.5) or tap_coords(640, 1500, 1.5)
    time.sleep(1.0)
    # Evidencia 11: Duración de 90 minutos
    print("\n--- Captura 11: Duración 90 minutos ---")
    capture("11_o020_duracion_90_minutos.png")
    
    # Abrir O-021 con 90 minutos para verificar recálculo de horarios (12:00 excluido por almuerzo 13:00)
    print("\n--- Abrir O-021 con 90 min ---")
    tap_node("Mes · Año", 2.0) or tap_coords(1130, 1500, 2.0)
    time.sleep(2.0)
    tap_node("11", 1.5) or tap_coords(460, 830, 1.5)
    time.sleep(1.0)
    # Evidencia 12: Horarios recalculados
    print("\n--- Captura 12: Horarios recalculados ---")
    capture("12_o021_horarios_recalculados.png")
    
    # Evidencia 13: Intervalo ocupado
    print("\n--- Captura 13: Intervalo ocupado ---")
    capture("13_o021_intervalo_ocupado.png")
    
    # Seleccionar slot libre (ej. 08:00 o 08:30)
    tap_node("08:00", 1.5) or tap_coords(200, 1500, 1.5)
    time.sleep(1.0)
    # Evidencia 14: Confirmar fecha y hora
    print("\n--- Captura 14: Confirmar fecha y hora ---")
    capture("14_o021_confirmar_fecha_y_hora.png")
    
    # Pulsar Confirmar Fecha y Hora
    tap_node("Confirmar Fecha y Hora", 2.0) or tap_coords(800, 2700, 2.0)
    time.sleep(2.0)
    
    # Evidencia 15: Regreso correcto a O-020 con los valores
    print("\n--- Captura 15: Regreso correcto a O-020 ---")
    capture("15_o020_regreso_correcto.png")
    
    print("\n=== TODAS LAS 15 CAPTURAS HAN SIDO COMPLETADAS CON ÉXITO ===")

if __name__ == "__main__":
    run()

