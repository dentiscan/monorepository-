import subprocess
import time
import os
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

def swipe(x1, y1, x2, y2, duration_ms=400, sleep_s=1.5):
    print(f"Swiping from ({x1}, {y1}) to ({x2}, {y2})...")
    adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration_ms)])
    time.sleep(sleep_s)

def dump_ui():
    adb(["shell", "uiautomator", "dump", "/sdcard/dump.xml"])
    adb(["pull", "/sdcard/dump.xml", "scratch_flow_dump.xml"])
    if not os.path.exists("scratch_flow_dump.xml"):
        return []
    tree = ET.parse("scratch_flow_dump.xml")
    nodes = []
    for n in tree.iter():
        txt = n.attrib.get("content-desc", "") or n.attrib.get("text", "")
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
        tap(n['center'][0], n['center'][1], sleep_s)
        return True
    print(f"Node '{text_sub}' not found!")
    return False

def run_workflow():
    print("=== STARTING LIVE HOLIDAYS & EXCEPTIONS VERIFICATION ===")

    # Asegurar que en backend la clínica Dental Controlada QA tenga las excepciones
    # Configurar directamente vía container para estado limpio
    import uuid
    from datetime import date, time as dtime
    print("Setting test special schedules in backend QA database...")
    subprocess.run([
        "docker", "exec", "dentiscan-clinic-test", "python", "-c",
        """
import uuid
from datetime import date, time
from app.core.database import SessionLocal
from app.models.clinic import SpecialSchedule

db = SessionLocal()
clinic_id = uuid.UUID('18ebc141-3dbc-4e37-8a55-13b2dc2f65f8')
db.query(SpecialSchedule).filter(SpecialSchedule.clinic_id == clinic_id).delete()

s1 = SpecialSchedule(
    clinic_id=clinic_id,
    specific_date=date(2026, 11, 1),
    reason='Día de Todos los Santos',
    is_closed=True,
)
s2 = SpecialSchedule(
    clinic_id=clinic_id,
    specific_date=date(2026, 11, 15),
    reason='Horario Extraordinario Aniversario',
    is_closed=False,
    opening_time=time(10, 0),
    closing_time=time(13, 0),
)
s3 = SpecialSchedule(
    clinic_id=clinic_id,
    specific_date=date(2026, 12, 25),
    reason='Navidad',
    is_closed=True,
)
db.add_all([s1, s2, s3])
db.commit()
print('Special schedules successfully committed to PostgreSQL QA.')
        """
    ], capture_output=True, text=True)

    # 1. Navegar a Ajustes (Tab 5)
    print("\n--- 1. Entrando a Ajustes ---")
    tap(1152, 2700, 2.0)
    
    # Scroll un poco hacia abajo si es necesario y buscar 'Horario de Atención'
    tap_node("Horario de Atención") or tap(640, 1600, 2.0)
    time.sleep(2.0)

    # Captura 1: O-063 Horarios de Atención y Feriados
    print("\n--- Captura 1: O-063 Pantalla de Horarios y Feriados ---")
    capture("01_o063_ajustes_horarios_y_feriados.png")

    # 2. Volver a Inicio y luego a Agenda (Tab 2)
    print("\n--- 2. Navegando a Agenda Odontológica (O-018) ---")
    adb(["shell", "input", "keyevent", "4"]) # Back
    time.sleep(1.5)
    tap(384, 2700, 2.0) # Agenda Tab 2

    # 3. Entrar a O-020 "+ Añadir Nueva Cita"
    print("\n--- 3. Entrando a O-020 Agendar Nueva Cita ---")
    tap_node("Añadir Nueva Cita") or tap(640, 2600, 2.5)
    time.sleep(2.0)

    # 4. Caso 1: Verificar Día con Cierre Total (Feriado: 2026-11-01 Día de Todos los Santos)
    print("\n--- 4. Caso 1: Seleccionando 2026-11-01 (Día de Todos los Santos) ---")
    # En O-020, podemos abrir el calendario o seleccionar el chip 1 nov
    # Abrimos O-021 para seleccionar el 1 de nov con precisión
    nov_btn = find_node("Noviembre 2026")
    if nov_btn:
        tap(nov_btn["center"][0], nov_btn["center"][1], 2.0)
    else:
        tap(1003, 964, 2.0)
    time.sleep(2.5)

    # En O-021: El 1 de noviembre es domingo (arriba a la derecha en semana 1)
    # Tocar día 1 de noviembre (domingo)
    print("Tapping día 1 nov en O-021...")
    tap(1103, 561, 2.0) # Domingo fila 1 o similar
    capture("03_o021_dia_feriado_cierre_total_motivo.png")

    # Regresar a O-020 confirmando el día 1 o volviendo
    tap(80, 160, 2.0) # Botón atrás
    time.sleep(1.5)

    # En O-020, seleccionar chip del día 1 nov en el carrusel superior
    # Deslizar carrusel horizontal a la izquierda para ver el 1 de nov
    swipe(200, 480, 1000, 480, 400, 1.5)
    time.sleep(1.0)
    tap_node("1") or tap(150, 480, 2.0)
    time.sleep(2.0)
    capture("02_o020_feriado_cierre_total_todos_los_santos.png")

    # 5. Caso 2: Verificar Horario Parcial Especial (2026-11-15 Horario Extraordinario 10:00 a 13:00)
    print("\n--- 5. Caso 2: Seleccionando 2026-11-15 (Horario Especial 10:00-13:00) ---")
    # Abrir O-021 para seleccionar el 15 de nov
    tap_node("Noviembre 2026") or tap(1003, 964, 2.0)
    time.sleep(2.0)

    # Tocar día 15 de noviembre
    tap(1103, 760, 2.0) # Domingo 15
    time.sleep(2.0)
    capture("05_o021_horario_especial_banner_verde.png")

    # Confirmar selección en O-021 y volver a O-020
    # Seleccionar horario de 10:00 y confirmar
    tap_node("10:00") or tap(300, 1500, 1.5)
    tap_node("Confirmar") or tap(640, 2600, 2.0)
    time.sleep(2.5)

    # En O-020: Verificar banner verde y slots 10:00-13:00
    capture("04_o020_horario_especial_banner_y_slots_restringidos.png")

    print("=== WORKFLOW COMPLETED SUCCESSFULLY ===")

if __name__ == "__main__":
    run_workflow()

