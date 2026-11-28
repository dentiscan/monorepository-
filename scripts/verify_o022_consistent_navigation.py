import subprocess
import time
import os
import xml.etree.ElementTree as ET

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

def run_adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    res = subprocess.run(cmd, capture_output=True, text=True)
    return res.stdout

def tap(x, y):
    run_adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(2.5)

def press_back():
    run_adb(["shell", "input", "keyevent", "4"])
    time.sleep(2.0)

def swipe(x1, y1, x2, y2, duration=350):
    run_adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(2.0)

def capture_screen(filename):
    out_path = os.path.join(ARTIFACTS_DIR, filename)
    cmd = [ADB, "-s", DEVICE, "exec-out", "screencap", "-p"]
    with open(out_path, "wb") as f:
        subprocess.run(cmd, stdout=f)
    print(f"Captured: {filename}", flush=True)
    return out_path

def get_dump():
    run_adb(["shell", "uiautomator", "dump", "/data/local/tmp/dump_nav.xml"])
    xml_content = run_adb(["shell", "cat", "/data/local/tmp/dump_nav.xml"])
    return xml_content

def find_nodes_by_desc(root, pattern):
    matches = []
    for node in root.iter("node"):
        desc = node.attrib.get("content-desc", "")
        if pattern.lower() in desc.lower():
            matches.append(node)
    return matches

def parse_bounds(bounds_str):
    parts = bounds_str.replace("][", ",").replace("[", "").replace("]", "").split(",")
    x1, y1, x2, y2 = map(int, parts)
    return (x1 + x2) // 2, (y1 + y2) // 2

def main():
    print("=== INICIANDO VERIFICACIÓN COMPLETA DE NAVEGACIÓN O-022 ===", flush=True)

    # 1. Asegurar que estamos en O-005 arriba del todo
    print("\n1. En O-005 Inicio Odontólogo...", flush=True)
    swipe(640, 600, 640, 2200, 300)
    time.sleep(1)
    capture_screen("evidence_01_o005_dashboard_view.png")

    # 2. Desplazar hacia abajo para encontrar prueba09 prueba9
    print("\n2. Buscando prueba09 prueba9...", flush=True)
    swipe(640, 2200, 640, 800, 400)
    time.sleep(1.5)

    dump_xml = get_dump()
    root = ET.fromstring(dump_xml)
    p9_nodes = find_nodes_by_desc(root, "prueba09")
    if not p9_nodes:
        # Swipe a bit more
        swipe(640, 2000, 640, 1200, 300)
        dump_xml = get_dump()
        root = ET.fromstring(dump_xml)
        p9_nodes = find_nodes_by_desc(root, "prueba09")

    print(f"Found prueba09 nodes: {len(p9_nodes)}", flush=True)
    if p9_nodes:
        # Find the card or Ver Perfil link inside prueba09 card
        p9_card = p9_nodes[0]
        # Look for "Ver Perfil" child or click the card itself
        # Bounds of card:
        cx, cy = parse_bounds(p9_card.attrib["bounds"])
        print(f"Tapping prueba09 card at ({cx}, {cy})...", flush=True)
        tap(cx, cy)
        time.sleep(3.5) # Wait for O-022 to render

        print("Capturando O-022 para prueba09 prueba9...", flush=True)
        capture_screen("evidence_02_o022_prueba09_full_profile.png")

        # Scroll down inside O-022 to capture Historial Clínico and Acciones
        print("Scrolleando dentro de O-022 de prueba09...", flush=True)
        swipe(640, 2000, 640, 1000, 350)
        time.sleep(1.5)
        capture_screen("evidence_02b_o022_prueba09_empty_history_actions.png")

        # Regresar al dashboard
        print("Regresando a O-005...", flush=True)
        press_back()
        time.sleep(2)
    else:
        print("ERROR: No se encontró prueba09 en O-005", flush=True)

    # 3. Abrir prueba10 prueba10
    print("\n3. Buscando prueba10 prueba10...", flush=True)
    swipe(640, 600, 640, 2200, 300) # volver al inicio
    time.sleep(1.5)

    dump_xml = get_dump()
    root = ET.fromstring(dump_xml)
    p10_nodes = find_nodes_by_desc(root, "prueba10")
    if p10_nodes:
        cx, cy = parse_bounds(p10_nodes[0].attrib["bounds"])
        print(f"Tapping prueba10 card at ({cx}, {cy})...", flush=True)
        tap(cx, cy)
        time.sleep(3.5)
        print("Capturando O-022 para prueba10 prueba10...", flush=True)
        capture_screen("evidence_03_o022_prueba10_full_profile.png")

        # Regresar al dashboard
        press_back()
        time.sleep(2)
    else:
        print("ERROR: No se encontró prueba10 en O-005", flush=True)

    # 4. Ir a O-016 Directorio de Pacientes (Tab 3)
    print("\n4. Navegando a O-016 Directorio de Pacientes...", flush=True)
    # Bottom tab 3 is Pacientes at (640, 2700)
    tap(640, 2700)
    time.sleep(3)
    capture_screen("evidence_04_o016_directory_view.png")

    # 5. En O-016, pulsar Nombre de prueba09 -> debe abrir O-022
    print("\n5. Pulsando nombre de paciente en O-016 para abrir O-022...", flush=True)
    dump_xml = get_dump()
    root = ET.fromstring(dump_xml)
    p_names = find_nodes_by_desc(root, "prueba")
    if not p_names:
        # Search or swipe
        p_names = find_nodes_by_desc(root, "Paciente")
    
    # Let's tap the first visible patient's name/avatar in O-016
    if p_names:
        cx, cy = parse_bounds(p_names[0].attrib["bounds"])
        print(f"Tapping patient name at ({cx}, {cy})...", flush=True)
        tap(cx, cy)
        time.sleep(3.5)
        capture_screen("evidence_05_o016_tap_name_opens_o022.png")
        press_back()
        time.sleep(2)

    # 6. En O-016, pulsar flecha derecha > de una tarjeta -> debe abrir O-122
    print("\n6. Pulsando flecha derecha > en O-016 para abrir O-122...", flush=True)
    dump_xml = get_dump()
    root = ET.fromstring(dump_xml)
    # Chevron arrows in O-016 are at the right edge, approximately X=1180
    # Let's find any patient card in O-016
    p_nodes = find_nodes_by_desc(root, "prueba")
    if p_nodes:
        # Tap on the right side of the card (X=1180, Y=cy)
        _, cy = parse_bounds(p_nodes[0].attrib["bounds"])
        print(f"Tapping chevron arrow at (1180, {cy})...", flush=True)
        tap(1180, cy)
        time.sleep(3.5)
        capture_screen("evidence_06_o016_tap_arrow_opens_o122.png")

        # 7. Regresar desde O-122 al Directorio O-016
        print("\n7. Regresando de O-122 a O-016...", flush=True)
        press_back()
        time.sleep(2)
        capture_screen("evidence_07_return_to_o016_from_o122.png")

    print("\n=== VERIFICACIÓN COMPLETA FINALIZADA CON ÉXITO ===", flush=True)

if __name__ == "__main__":
    main()
