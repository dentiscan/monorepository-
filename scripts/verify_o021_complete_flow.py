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
    print("=== INICIANDO CAPTURA INTEGRAL O-020 Y O-021 EN EMULATOR-5554 ===")
    
    # Paso 1: Asegurarse de estar en Dashboard Odontólogo
    # Navegar a pestaña Agenda (Tab 2: center 384, 2700)
    print("\n--- PASO 1: Navegar a Agenda (Tab 2) ---")
    tap_coords(384, 2700, 2.0)
    
    # Paso 2: Abrir O-020 (+ Añadir Nueva Cita)
    print("\n--- PASO 2: Abrir O-020 ---")
    if not tap_node("Añadir Nueva Cita", 2.0):
        tap_coords(640, 2490, 2.0)
    time.sleep(1.5)
    
    # Paso 3: Seleccionar Paciente
    print("\n--- PASO 3: Seleccionar Paciente en O-020 ---")
    tap_node("Buscar", 1.5) or tap_coords(640, 480, 1.5)
    time.sleep(1.0)
    tap_node("Paciente Vinculado QA", 1.5) or tap_coords(400, 450, 1.5)
    time.sleep(1.0)
    
    # Captura 11: O-020 límite de 24 horarios
    print("\n--- Captura 11: O-020 límite de 24 horarios ---")
    capture("11_o020_limite_24_horarios_ergonomico.png")
    
    # Paso 4: Abrir O-021 Calendario de Horarios desde "Mes · Año"
    print("\n--- PASO 4: Abrir O-021 Calendario de Horarios ---")
    tap_node("Mes · Año", 2.0) or tap_coords(1130, 1500, 2.0)
    time.sleep(2.0)
    
    # Captura 1: Calendario O-021 con leyenda completa (Libre, Ocupado, Seleccionado + Punto verde / Punto rojo)
    print("\n--- Captura 1: O-021 Calendario con leyenda y puntos explicados ---")
    capture("01_o021_calendario_leyenda_completa.png")
    
    # Captura 2: Día laborable libre (Punto verde)
    print("\n--- Captura 2: Día laborable libre con punto verde ---")
    tap_node("11", 1.5) or tap_coords(460, 830, 1.5)
    capture("02_o021_dia_libre_punto_verde.png")
    
    # Captura 3: Día con ocupación parcial (Punto rojo)
    print("\n--- Captura 3: Día con ocupación parcial con punto rojo ---")
    # Día 10 (hoy) tiene citas o día 10 seleccionado
    tap_node("10", 1.5) or tap_coords(330, 830, 1.5)
    capture("03_o021_dia_parcial_punto_rojo.png")
    
    # Captura 4: Día cerrado habitual (Domingo 15)
    print("\n--- Captura 4: Día cerrado habitual (Domingo 15) ---")
    tap_node("15", 2.0) or tap_coords(1120, 830, 2.0)
    capture("04_o021_dia_cerrado_habitual.png")
    
    # Captura 7: Selector desplegable PopupMenuButton de Meses (Noviembre ˅)
    print("\n--- Captura 7: Selector desplegable de Meses anclado PopupMenuButton ---")
    tap_coords(520, 520, 1.5)
    time.sleep(1.0)
    capture("07_o021_selector_desplegable_meses.png")
    
    # Captura 9: Cambio automático a Enero 2027 al seleccionar Enero
    print("\n--- Captura 9: Cambio automático Noviembre 2026 -> Enero 2027 ---")
    tap_node("Ene", 1.5) or tap_coords(520, 580, 1.5)
    time.sleep(1.5)
    capture("09_o021_cambio_automatico_noviembre_enero2027.png")
    
    # Captura 8: Selector desplegable PopupMenuButton de Años (2027 ˅)
    print("\n--- Captura 8: Selector desplegable de Años anclado PopupMenuButton (hasta +10 años) ---")
    tap_coords(720, 520, 1.5)
    time.sleep(1.0)
    capture("08_o021_selector_desplegable_anios.png")
    
    # Regresar a 2026 y luego a Diciembre para ver feriado Navidad y Nochebuena
    tap_node("2026", 1.5) or tap_coords(720, 580, 1.5)
    time.sleep(1.5)
    
    # Seleccionar Diciembre en el mes
    tap_coords(520, 520, 1.5)
    time.sleep(1.0)
    # Scroll o tap en Diciembre
    tap_node("Diciembre", 1.5) or tap_coords(520, 1100, 1.5)
    time.sleep(1.5)
    
    # Captura 5: Feriado total Navidad 25 de Diciembre
    print("\n--- Captura 5: Feriado total Navidad (25 de Diciembre) ---")
    tap_node("25", 2.0) or tap_coords(900, 1050, 2.0)
    time.sleep(1.0)
    capture("05_o021_dia_feriado_cierre_total.png")
    
    # Captura 6: Horario especial Nochebuena 24 de Diciembre (08:00 a 12:00)
    print("\n--- Captura 6: Horario especial Nochebuena (24 de Diciembre) con banner contextual ---")
    tap_node("24", 2.0) or tap_coords(750, 1050, 2.0)
    time.sleep(1.0)
    capture("06_o021_horario_especial_banner.png")
    
    # Regresar a Noviembre 2026 para flujo de selección de horario
    tap_coords(520, 520, 1.5)
    time.sleep(1.0)
    tap_node("Noviembre", 1.5) or tap_coords(520, 1000, 1.5)
    time.sleep(1.5)
    
    # Seleccionar día 11 (Miércoles)
    tap_node("11", 1.5) or tap_coords(460, 830, 1.5)
    time.sleep(1.0)
    
    # Captura 10: Todos los horarios en O-021 sin límite de 24
    print("\n--- Captura 10: O-021 muestra todos los horarios de la jornada completa ---")
    capture("10_o021_todos_los_horarios_sin_limite_24.png")
    
    # Captura 12: Selección de horario activo (09:00 o 10:00 en azul)
    print("\n--- Captura 12: Selección de horario activo en azul ---")
    tap_node("09:00", 1.5) or tap_coords(200, 1500, 1.5)
    time.sleep(1.0)
    capture("12_o021_seleccion_horario_activo.png")
    
    # Captura 14: Confirmar fecha y hora
    print("\n--- Captura 14: Botón Confirmar Fecha y Hora habilitado con resumen ---")
    capture("14_o021_confirmar_fecha_y_hora.png")
    
    # Pulsar Confirmar Fecha y Hora
    tap_node("Confirmar Fecha y Hora", 2.0) or tap_coords(800, 2700, 2.0)
    time.sleep(2.0)
    
    # Captura 15: Retorno exitoso a O-020 con los valores seleccionados
    print("\n--- Captura 15: Retorno exitoso a O-020 con fecha y hora sincronizadas ---")
    capture("15_o020_retorno_datos_confirmados.png")
    
    # Probar selectores de duración en O-020 (45 min y 90 min)
    print("\n--- Probar duración 45 min en O-020 ---")
    tap_node("30 min", 1.5) or tap_coords(640, 1050, 1.5)
    time.sleep(0.5)
    tap_node("45 min", 1.5) or tap_coords(640, 1300, 1.5)
    time.sleep(1.0)
    capture("10_o020_duracion_45_minutos.png")
    
    print("\n--- Probar duración 90 min en O-020 ---")
    tap_node("45 min", 1.5) or tap_coords(640, 1050, 1.5)
    time.sleep(0.5)
    tap_node("1 h 30 min", 1.5) or tap_node("90 min", 1.5) or tap_coords(640, 1500, 1.5)
    time.sleep(1.0)
    capture("09_o020_duracion_90_minutos.png")
    
    print("\n=== VERIFICACIÓN Y CAPTURA INTEGRAL FINALIZADA CON ÉXITO ===")

if __name__ == "__main__":
    run()

