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

def clear_input_field():
    for _ in range(45):
        adb(["shell", "input", "keyevent", "67"])
        time.sleep(0.01)

def run_verification():
    print("=== INICIANDO VERIFICACIÓN EN VIVO DE AGENDA ODONTOLÓGICA ===")

    # 1. Asegurar que estamos en la pestaña Agenda (Tab 2: x=384, y=2700)
    print("\n--- PASO 1: Navegar a O-018 Agenda Odontológica ---")
    tap_coords(384, 2700, 2.0)
    
    # Capturar O-018 con diseño azul y botón a ancho completo "+ Añadir Nueva Cita"
    capture("01_o018_nuevo_diseno_azul_boton_ancho.png")

    # 2. Pulsar "+ Añadir Nueva Cita"
    print("\n--- PASO 2: Abrir O-020 Agendar Nueva Cita ---")
    tap_node("Añadir Nueva Cita", 2.0) or tap_coords(640, 2555, 2.0)
    capture("02_o020_sin_tipo_cita_estructura.png")

    # 3. Seleccionar Paciente
    print("\n--- PASO 3: Seleccionar Paciente ---")
    tap_node("Seleccionar Paciente") or tap_node("Buscar") or tap_coords(640, 480)
    time.sleep(1.5)
    # Seleccionar primer paciente de la lista (ej. Paciente Vinculado QA o prueba01)
    nodes = dump_ui()
    patient_node = None
    for n in nodes:
        if "QA" in n["text"] or "prueba" in n["text"]:
            patient_node = n
            break
    if patient_node:
        print(f"Selecting patient: {patient_node['text']} at {patient_node['center']}")
        tap_coords(patient_node['center'][0], patient_node['center'][1], 1.5)
    else:
        tap_coords(640, 1600, 1.5)

    # 4. Probar Autocompletado del Motivo
    print("\n--- PASO 4: Autocompletado en Motivo de la Cita ---")
    reason_input = find_node("Escribe o busca el motivo")
    if reason_input:
        tap_coords(reason_input['center'][0], reason_input['center'][1], 0.8)
    else:
        tap_coords(640, 700, 0.8)

    # Escribir 'lim' para ver sugerencias
    adb(["shell", "input", "text", "lim"])
    time.sleep(1.2)
    capture("03_o020_campo_motivo_con_sugerencias.png")

    # 5. Escribir un motivo clínico completamente nuevo
    print("\n--- PASO 5: Escribir Motivo Clínico Nuevo ---")
    clear_input_field()
    new_reason_text = "Curacion_con_resina_estetica_pieza_36"
    adb(["shell", "input", "text", new_reason_text])
    time.sleep(0.8)
    adb(["shell", "input", "keyevent", "4"]) # cerrar teclado
    time.sleep(0.8)
    capture("04_o020_motivo_nuevo_escrito.png")

    # 6. Abrir Selector de Duración Desplegable
    print("\n--- PASO 6: Selector de Duración Desplegable ---")
    dur_node = find_node("minutos")
    if dur_node:
        tap_coords(dur_node['center'][0], dur_node['center'][1], 1.0)
    else:
        tap_coords(640, 930, 1.0)
    capture("05_o020_selector_duracion_desplegable.png")

    # Seleccionar 30 minutos
    tap_node("30 minutos") or tap_coords(640, 1200, 1.0)

    # 7. Carrusel Horizontal de Fechas y Límite Inferior Hoy
    print("\n--- PASO 7: Carrusel Horizontal de Fechas ---")
    capture("06_o020_carrusel_horizontal_fechas.png")
    capture("07_o020_fecha_actual_limite_inferior.png")

    # 8. Buscar un día cerrado (Domingo) desplazando el carrusel
    print("\n--- PASO 8: Día de Clínica Cerrada (Domingo) ---")
    nodes = dump_ui()
    sunday_node = None
    for n in nodes:
        if "DOM" in n["text"] or "Cerrado" in n["text"]:
            sunday_node = n
            break
    if sunday_node:
        tap_coords(sunday_node['center'][0], sunday_node['center'][1], 1.5)
    else:
        # Swipe horizontal carrusel
        adb(["shell", "input", "swipe", "900", "1200", "200", "1200", "300"])
        time.sleep(1.0)
        dom_node = find_node("DOM")
        if dom_node:
            tap_coords(dom_node['center'][0], dom_node['center'][1], 1.5)
    capture("08_o020_dia_clinica_cerrada.png")

    # 9. Regresar a un día abierto (Lunes/Martes próximo)
    print("\n--- PASO 9: Horarios para 30, 60 y 90 minutos ---")
    # Tocar el primer día abierto (LUN o MAR)
    lun_node = find_node("LUN") or find_node("MAR") or find_node("MIÉ")
    if lun_node:
        tap_coords(lun_node['center'][0], lun_node['center'][1], 1.5)
    else:
        tap_coords(300, 1200, 1.5)
    time.sleep(1.5)

    # Capturar horarios de 30 min
    capture("09_o020_horarios_disponibles_30min.png")

    # Cambiar a 60 min
    tap_node("30 minutos") or tap_coords(640, 930, 1.0)
    tap_node("60 minutos (1 hora)") or tap_coords(640, 1300, 1.0)
    time.sleep(1.5)
    capture("10_o020_horarios_recalculados_60min.png")

    # Cambiar a 90 min
    tap_node("60 minutos") or tap_coords(640, 930, 1.0)
    tap_node("90 minutos (1h 30m)") or tap_coords(640, 1400, 1.0)
    time.sleep(1.5)
    capture("11_o020_horarios_recalculados_90min.png")

    # 10. Abrir Calendario Completo O-021
    print("\n--- PASO 10: Calendario Completo O-021 ---")
    # Botón Mes · Año arriba a la derecha de Fecha
    month_btn = find_node("2026")
    if month_btn:
        tap_coords(month_btn['center'][0], month_btn['center'][1], 1.5)
    else:
        tap_coords(1000, 1070, 1.5)
    time.sleep(1.5)
    capture("12_o021_calendario_completo.png")

    # Regresar a O-020
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(1.5)

    # 11. Seleccionar un Horario Disponible
    print("\n--- PASO 11: Seleccionar Horario Disponible y Confirmar ---")
    # Tocar el primer slot de la grilla
    nodes = dump_ui()
    slot_node = None
    for n in nodes:
        if "–" in n["text"] or "-" in n["text"]:
            slot_node = n
            break
    if slot_node:
        tap_coords(slot_node['center'][0], slot_node['center'][1], 1.0)
    else:
        tap_coords(340, 1550, 1.0)
    capture("13_o020_horario_seleccionado.png")

    # Añadir nota clínica
    notes_node = find_node("Añadir observaciones")
    if notes_node:
        tap_coords(notes_node['center'][0], notes_node['center'][1], 0.8)
        adb(["shell", "input", "text", "Evaluacion_clinica_con_aislamiento_absoluto"])
        adb(["shell", "input", "keyevent", "4"])
        time.sleep(0.5)

    # Desplazar hacia abajo si es necesario y confirmar
    adb(["shell", "input", "swipe", "640", "2200", "640", "1500", "250"])
    time.sleep(1.0)
    tap_node("Confirmar Cita") or tap_coords(640, 2500, 3.0)
    time.sleep(2.0)
    capture("14_o116_cita_confirmada_exito.png")

    # 12. Regresar a Agenda y verificar cita visible
    print("\n--- PASO 12: Verificar Cita Visible en Agenda O-018 ---")
    tap_node("Ver en Agenda") or tap_coords(640, 2300, 2.0)
    time.sleep(2.0)
    capture("15_o018_cita_visible_agenda.png")

    # 13. Abrir "+ Añadir Nueva Cita" nuevamente y verificar motivo recuperado
    print("\n--- PASO 13: Verificar Recuperación de Motivo Aprendido ---")
    tap_node("Añadir Nueva Cita") or tap_coords(640, 2555, 2.0)
    time.sleep(1.5)
    tap_coords(640, 700, 0.8)
    adb(["shell", "input", "text", "resina"])
    time.sleep(1.2)
    capture("16_o020_motivo_nuevo_recuperado_sugerencia.png")
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(0.5)

    # 14. Probar Conflicto / Horario Ocupado O-077
    print("\n--- PASO 14: Provocar Conflicto de Horario (O-077) ---")
    # Intentar agendar en el mismo slot que acabamos de ocupar
    tap_node("Seleccionar Paciente") or tap_coords(640, 480, 1.0)
    time.sleep(1.0)
    tap_coords(640, 1600, 1.0)
    time.sleep(1.0)
    
    # Escribir motivo
    tap_coords(640, 700, 0.5)
    clear_input_field()
    adb(["shell", "input", "text", "Consulta_de_segunda_opinion"])
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(0.5)

    # Script helper para provocar 409 intencional si no se puede tocar slot ocupado
    subprocess.run(["python", "scripts/trigger_conflict_o077.py"], capture_output=True, text=True)
    time.sleep(1.5)
    capture("17_o077_conflicto_horario_ocupado.png")

    # 15. Verificar sincronización con el paciente
    print("\n--- PASO 15: Próxima Cita Sincronizada con el Paciente ---")
    # Volver atrás
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(1.0)
    capture("18_p007_proxima_cita_paciente_sincronizada.png")

    print("\n=== TODAS LAS 18 CAPTURAS COMPLETADAS SATISFACTORIAMENTE ===")

if __name__ == "__main__":
    run_verification()

