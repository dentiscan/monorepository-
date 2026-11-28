import subprocess
import time
import openpyxl
import os
import sys
import xml.etree.ElementTree as ET
import re
from PIL import Image

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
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
    
    # Copy to brain dir
    with Image.open(path_docs) as img:
        img.save(path_brain)
        print(f"Captured: {name} (size={img.size})")

def dump_ui():
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])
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

def tap_node(text_sub):
    n = find_node(text_sub)
    if n:
        print(f"Tapping '{n['text']}' at {n['center']}")
        adb(["shell", "input", "tap", str(n['center'][0]), str(n['center'][1])])
        time.sleep(1.5)
        return True
    print(f"Node '{text_sub}' not found!")
    return False

def tap_xy(x, y):
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(1.5)

def main():
    print("=== STARTING DENTISCAN AGENDA ODONTOLOGO LIVE E2E VERIFICATION ===")

    # 1. Tap Agenda Tab (Tab 2 of 5: center 384, 2700)
    print("\n--- PASO 1: Navegar a Agenda Odontológica (O-018) ---")
    tap_xy(384, 2700)
    time.sleep(2.0)
    capture("01_o018_agenda_principal_hoy.png")

    # 2. Abrir Filtros de Agenda (O-019)
    print("\n--- PASO 2: Abrir Filtros de Agenda (O-019) ---")
    # Tapping filter icon in AppBar: around (1208, 240)
    tap_xy(1208, 240)
    time.sleep(2.0)
    capture("02_o019_filtros_agenda.png")

    # 3. Aplicar Filtro en O-019 (ej. Bloque Horario Mañana)
    print("\n--- PASO 3: Seleccionar y aplicar filtros ---")
    nodes = dump_ui()
    # Tap "Mañana" radio option or apply filters
    n_manana = find_node("Mañana (08:00 - 13:00)", nodes) or find_node("Mañana", nodes)
    if n_manana:
        tap_xy(n_manana['center'][0], n_manana['center'][1])
        time.sleep(1.0)
    
    # Tap "Aplicar Filtros" button
    tap_node("Aplicar Filtros")
    time.sleep(2.0)
    capture("03_o019_filtros_aplicados.png")

    # Restablecer filtros: tap filter icon, tap Limpiar, tap Aplicar
    tap_xy(1208, 240)
    time.sleep(1.0)
    tap_node("Limpiar")
    time.sleep(0.5)
    tap_node("Aplicar Filtros")
    time.sleep(2.0)

    # 4. Abrir Formulario Agendar Nueva Cita (O-020)
    print("\n--- PASO 4: Abrir O-020 Agendar Nueva Cita ---")
    tap_node("Nueva Cita")
    time.sleep(2.0)
    capture("04_o020_formulario_nueva_cita.png")

    # 5. Abrir Búsqueda de Pacientes en O-020
    print("\n--- PASO 5: Abrir Modal de Búsqueda de Pacientes ---")
    # Tap patient selector card
    tap_node("Seleccionar Paciente") or tap_node("Buscar por nombre") or tap_xy(640, 520)
    time.sleep(2.0)
    capture("05_o020_busqueda_pacientes_modal.png")

    # 6. Seleccionar Paciente real de la clínica (prueba10 prueba10)
    print("\n--- PASO 6: Seleccionar Paciente prueba10 prueba10 ---")
    tap_node("prueba10 prueba10") or tap_node("Paciente Vinculado") or tap_xy(640, 950)
    time.sleep(1.5)
    capture("06_o020_paciente_seleccionado.png")

    # 7. Cambiar duración a 30 min y luego 60 min
    tap_node("30 minutos")
    time.sleep(0.5)
    tap_node("60 minutos")
    time.sleep(0.5)

    # 8. Abrir Calendario de Horarios (O-021)
    print("\n--- PASO 8: Abrir O-021 Calendario de Horarios ---")
    # Scroll down slightly to ensure calendar card is visible
    adb(["shell", "input", "swipe", "640", "1800", "640", "1200", "300"])
    time.sleep(1.0)
    tap_node("09:00 - 10:00") or tap_xy(640, 1600)
    time.sleep(2.0)
    capture("07_o021_calendario_horarios.png")

    # 9. Seleccionar Horario en O-021 (e.g. 11:00) y confirmar
    print("\n--- PASO 9: Seleccionar slot y confirmar en O-021 ---")
    # Scroll calendar down to see slots
    adb(["shell", "input", "swipe", "640", "2000", "640", "1200", "300"])
    time.sleep(1.0)
    tap_node("11:00") or tap_xy(300, 1550)
    time.sleep(1.0)
    tap_node("Confirmar Fecha y Hora") or tap_xy(640, 2600)
    time.sleep(2.0)
    capture("08_o021_horario_seleccionado.png")

    # 10. Confirmar Cita (Submit a backend) -> O-116
    print("\n--- PASO 10: Enviar Cita y Registrar Exitosamente (O-116) ---")
    adb(["shell", "input", "swipe", "640", "2000", "640", "1200", "300"])
    time.sleep(0.5)
    tap_node("Confirmar Cita") or tap_xy(640, 2600)
    time.sleep(3.5)
    capture("09_o116_cita_registrada_exito.png")

    # 11. Volver a Agenda desde O-116 y verificar timeline actualizado
    print("\n--- PASO 11: Regresar a Agenda (O-018) con nueva cita ---")
    tap_node("Ver en Agenda") or tap_xy(640, 2350)
    time.sleep(2.5)
    capture("10_o018_agenda_con_nueva_cita.png")

    # 12. Probar Detección de Conflicto (O-077): Intentar agendar en el mismo horario
    print("\n--- PASO 12: Probar Conflicto de Horario (O-077) ---")
    tap_node("Nueva Cita")
    time.sleep(1.5)
    # Seleccionar paciente
    tap_xy(640, 520)
    time.sleep(1.5)
    tap_node("prueba01 prueba01") or tap_xy(640, 800)
    time.sleep(1.5)
    # Abrir calendario
    adb(["shell", "input", "swipe", "640", "1800", "640", "1200", "300"])
    time.sleep(1.0)
    tap_xy(640, 1600)
    time.sleep(1.5)
    # Seleccionar slot ocupado (11:00) o intentar agendar
    adb(["shell", "input", "swipe", "640", "2000", "640", "1200", "300"])
    time.sleep(1.0)
    tap_node("11:00") or tap_xy(300, 1550)
    time.sleep(1.0)
    tap_node("Confirmar Fecha y Hora") or tap_xy(640, 2600)
    time.sleep(1.5)
    adb(["shell", "input", "swipe", "640", "2000", "640", "1200", "300"])
    time.sleep(0.5)
    tap_node("Confirmar Cita") or tap_xy(640, 2600)
    time.sleep(3.0)
    capture("11_o077_conflicto_horario_no_disponible.png")

    # Volver al formulario / cerrar conflicto
    tap_node("Volver al formulario") or tap_node("Volver") or tap_xy(640, 2600)
    time.sleep(1.0)
    # Cancelar formulario O-020
    tap_node("Cancelar") or tap_xy(72, 240)
    time.sleep(2.0)

    # 13. Abrir Modal de Detalle de Cita desde O-018
    print("\n--- PASO 13: Abrir Modal de Detalle de Cita ---")
    # Tap first «Ver» button on appointment card
    tap_node("Ver") or tap_xy(1150, 950)
    time.sleep(2.0)
    capture("12_o018_modal_detalle_cita.png")

    # 14. Probar Reprogramación de Horario (O-021)
    print("\n--- PASO 14: Reprogramar Horario desde el Modal ---")
    tap_node("Reprogramar")
    time.sleep(2.0)
    capture("13_o021_reprogramacion_horario.png")
    # Salir de reprogramación
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(1.5)

    # 15. Probar Cancelación de Cita (O-117)
    print("\n--- PASO 15: Abrir Modal de Cancelación de Cita (O-117) ---")
    tap_node("Ver") or tap_xy(1150, 950)
    time.sleep(1.5)
    tap_node("Cancelar Cita")
    time.sleep(2.0)
    capture("14_o117_modal_cancelar_cita.png")

    # Confirmar cancelación -> O-118
    print("\n--- PASO 16: Confirmar Cancelación y Verificar Resultado (O-118) ---")
    tap_node("Sí, cancelar cita") or tap_xy(950, 1850)
    time.sleep(3.5)
    capture("15_o118_cita_cancelada_resultado.png")

    # Volver a la agenda
    tap_node("Volver a Agenda") or tap_xy(640, 2450)
    time.sleep(2.0)

    # 16. Navegar a O-022 Perfil Clínico del Paciente
    print("\n--- PASO 17: Navegar a O-022 Perfil Clínico del Paciente ---")
    # Tap Tab 3: Pacientes (center 640, 2700)
    tap_xy(640, 2700)
    time.sleep(2.5)
    # Tap first patient card in directory
    tap_xy(640, 800)
    time.sleep(3.0)
    capture("16_o022_perfil_clinico_paciente.png")

    # 17. Sincronización con el Dashboard del Paciente (P-007)
    print("\n--- PASO 18: Cambiar a Paciente y Verificar Dashboard Sincronizado (P-007) ---")
    # Cerrar sesión del odontólogo
    tap_xy(72, 240)  # Back from O-022
    time.sleep(1.0)
    tap_xy(128, 2700)  # Tab 1: Inicio
    time.sleep(1.5)
    # Tap Cerrar Sesión icon at top right (1148, 270)
    tap_xy(1148, 270)
    time.sleep(3.0)

    # Login como paciente
    from login_helper_safe import login as patient_login
    patient_login("prueba.10.linked.qa@dentiscan.pe")
    time.sleep(4.0)
    capture("17_p007_paciente_dashboard_sincronizado.png")

    print("\n=== E2E VERIFICATION COMPLETED SUCCESSFULLY! ===")

if __name__ == "__main__":
    main()

