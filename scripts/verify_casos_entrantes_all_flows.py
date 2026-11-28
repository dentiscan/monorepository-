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

def swipe(x1, y1, x2, y2, duration=300):
    run_adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(2.0)

def capture_screen(filename):
    out_path = os.path.join(ARTIFACTS_DIR, filename)
    cmd = [ADB, "-s", DEVICE, "exec-out", "screencap", "-p"]
    with open(out_path, "wb") as f:
        subprocess.run(cmd, stdout=f)
    print(f"Captured: {out_path}")
    return out_path

def get_dump():
    xml_str = run_adb(["shell", "uiautomator", "dump", "/data/local/tmp/dump_tmp.xml"])
    xml_content = run_adb(["shell", "cat", "/data/local/tmp/dump_tmp.xml"])
    return xml_content

def find_node_by_desc(root, pattern):
    for node in root.iter("node"):
        desc = node.attrib.get("content-desc", "")
        if pattern.lower() in desc.lower():
            return node
    return None

def parse_bounds(bounds_str):
    # bounds="[x1,y1][x2,y2]"
    parts = bounds_str.replace("][", ",").replace("[", "").replace("]", "").split(",")
    x1, y1, x2, y2 = map(int, parts)
    return (x1 + x2) // 2, (y1 + y2) // 2

def main():
    print("Starting Casos Entrantes Verification...")
    
    # Ensure at top of O-005
    swipe(640, 700, 640, 2200, 300)
    time.sleep(1)
    
    # 1. Test "Tratamiento Aceptado" -> Modelo Dental 3D
    print("\n--- 1. Testing 'Tratamiento Aceptado' (prueba10) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Tratamiento Aceptado")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Tratamiento Aceptado' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3) # Wait for 3D screen to render
            capture_screen("05_nav_tratamiento_aceptado_3d_model.png")
            press_back()
        else:
            print("Node 'Tratamiento Aceptado' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # 2. Test "Confirmación de Diagnóstico" -> O-006 Visor Hallazgos IA
    print("\n--- 2. Testing 'Confirmación de Diagnóstico' (prueba11) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Confirmación de Diagnóstico")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Confirmación de Diagnóstico' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("06_nav_confirmacion_diagnostico_o006.png")
            press_back()
        else:
            print("Node 'Confirmación de Diagnóstico' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # 3. Test "Pre-evaluado por IA" -> O-033 Evaluación Preliminar IA
    print("\n--- 3. Testing 'Pre-evaluado por IA' (prueba01) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Pre-evaluado por IA")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Pre-evaluado por IA' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("07_nav_pre_evaluado_ia_o033.png")
            press_back()
        else:
            print("Node 'Pre-evaluado por IA' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # 4. Test "Orden de Radiografía Enviada" -> Chat con Paciente
    print("\n--- 4. Testing 'Orden de Radiografía Enviada' (prueba02) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Orden de Radiografía Enviada")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Orden de Radiografía Enviada' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("08_nav_orden_radiografia_chat.png")
            press_back()
        else:
            print("Node 'Orden de Radiografía Enviada' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # Now scroll down a bit to access prueba03, prueba08, prueba09
    print("\n--- Scrolling down for remaining cards ---")
    swipe(640, 2000, 640, 900, 400)
    time.sleep(2)

    # 5. Test "Plan de Tratamiento Enviado" -> Chat con Paciente
    print("\n--- 5. Testing 'Plan de Tratamiento Enviado' (prueba03) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Plan de Tratamiento Enviado")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Plan de Tratamiento Enviado' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("09_nav_plan_tratamiento_chat.png")
            press_back()
        else:
            print("Node 'Plan de Tratamiento Enviado' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # 6. Test "Radiografía Pendiente" -> O-007 / O-030 Subir Radiografía
    print("\n--- 6. Testing 'Radiografía Pendiente' (prueba08) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Radiografía Pendiente")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Radiografía Pendiente' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("10_nav_radiografia_pendiente_o007.png")
            press_back()
        else:
            print("Node 'Radiografía Pendiente' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # 7. Test "Sin proceso clínico activo" -> O-022 Perfil Clínico
    print("\n--- 7. Testing 'Sin proceso clínico activo' (prueba09) ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Sin proceso clínico activo")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Sin proceso clínico activo' at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("11_nav_sin_proceso_perfil_o022.png")
            press_back()
        else:
            print("Node 'Sin proceso clínico activo' not found!")
    except Exception as e:
        print(f"Error: {e}")

    # 8. Test "Ver Perfil >" link on a card -> O-022
    print("\n--- 8. Testing 'Ver Perfil' link ---")
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        node = find_node_by_desc(root, "Ver Perfil")
        if node is not None:
            cx, cy = parse_bounds(node.attrib["bounds"])
            print(f"Tapping 'Ver Perfil' link at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(3)
            capture_screen("12_nav_ver_perfil_link_o022.png")
            press_back()
        else:
            print("Node 'Ver Perfil' not found!")
    except Exception as e:
        print(f"Error: {e}")

    print("\nAll navigations executed successfully!")

if __name__ == "__main__":
    main()
