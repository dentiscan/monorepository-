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
    print(f"Captured: {out_path}", flush=True)
    return out_path

def get_dump():
    run_adb(["shell", "uiautomator", "dump", "/data/local/tmp/dump_tmp.xml"])
    xml_content = run_adb(["shell", "cat", "/data/local/tmp/dump_tmp.xml"])
    return xml_content

def find_node(pattern):
    xml_data = get_dump()
    try:
        root = ET.fromstring(xml_data)
        for node in root.iter("node"):
            desc = node.attrib.get("content-desc", "")
            if pattern.lower() in desc.lower():
                return node
    except Exception as e:
        print(f"XML parse error: {e}", flush=True)
    return None

def parse_bounds(bounds_str):
    parts = bounds_str.replace("][", ",").replace("[", "").replace("]", "").split(",")
    x1, y1, x2, y2 = map(int, parts)
    return (x1 + x2) // 2, (y1 + y2) // 2

def main():
    print("Testing remaining flows...", flush=True)
    
    # 1. Test Orden de Radiografía Enviada
    node = find_node("Orden de Radiografía Enviada")
    if node is not None:
        cx, cy = parse_bounds(node.attrib["bounds"])
        print(f"Tapping 'Orden de Radiografía Enviada' at ({cx}, {cy})", flush=True)
        tap(cx, cy)
        time.sleep(3)
        capture_screen("08_nav_orden_radiografia_chat.png")
        press_back()
    else:
        print("Could not find 'Orden de Radiografía Enviada'", flush=True)

    # 2. Scroll down to show Radiografía Pendiente and Sin proceso clínico activo
    print("Scrolling down...", flush=True)
    swipe(640, 2000, 640, 1100, 400)
    time.sleep(1.5)
    
    node = find_node("Radiografía Pendiente")
    if node is not None:
        cx, cy = parse_bounds(node.attrib["bounds"])
        print(f"Tapping 'Radiografía Pendiente' at ({cx}, {cy})", flush=True)
        tap(cx, cy)
        time.sleep(3)
        capture_screen("10_nav_radiografia_pendiente_o007.png")
        press_back()
    else:
        print("Could not find 'Radiografía Pendiente'", flush=True)

    # 3. Test Sin proceso clínico activo
    node = find_node("Sin proceso clínico activo")
    if node is None:
        # scroll slightly more
        swipe(640, 1800, 640, 1400, 300)
        node = find_node("Sin proceso clínico activo")
        
    if node is not None:
        cx, cy = parse_bounds(node.attrib["bounds"])
        print(f"Tapping 'Sin proceso clínico activo' at ({cx}, {cy})", flush=True)
        tap(cx, cy)
        time.sleep(3)
        capture_screen("11_nav_sin_proceso_perfil_o022.png")
        press_back()
    else:
        print("Could not find 'Sin proceso clínico activo'", flush=True)

    print("Completed remaining flows test!", flush=True)

if __name__ == "__main__":
    main()
