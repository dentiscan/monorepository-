import os
import time
import subprocess
import shutil

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
OUT_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_3d_update"
ARTIFACT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(ARTIFACT_DIR, exist_ok=True)

def adb_cmd(args):
    return subprocess.run([ADB, "-s", DEVICE] + args, capture_output=True, text=True)

def tap(x, y, delay=1.2):
    adb_cmd(["shell", "input", "tap", str(x), str(y)])
    time.sleep(delay)

def swipe(x1, y1, x2, y2, duration=350, delay=1.2):
    adb_cmd(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(delay)

def capture(name):
    local_path = os.path.join(OUT_DIR, name)
    art_path = os.path.join(ARTIFACT_DIR, name)
    with open(local_path, "wb") as f:
        subprocess.run([ADB, "-s", DEVICE, "exec-out", "screencap", "-p"], stdout=f)
    shutil.copy2(local_path, art_path)
    size = os.path.getsize(local_path)
    print(f"Captured: {name} ({size} bytes)")
    return local_path

def main():
    print("=== STARTING 3D DENTAL MODELS QA CAPTURE SUITE ===")

    # 1. Capture current Upper Arch state (Arcada Superior, Pieza 12 D0)
    print("\n1. Capturing Upper Arch with Pieza 12 D0...")
    capture("01_p020_arcada_superior_pieza_12_d0.png")

    # 2. Navigate carousel to Pieza 11 (central incisor superior)
    print("\n2. Navigating to Pieza 11...")
    # Pieza anterior at (120, 879) moves left in sequence (18 -> 11 -> 21 -> 28)
    tap(120, 879)
    time.sleep(1.0)
    capture("02_p020_arcada_superior_pieza_11_d0.png")

    # 3. Navigate carousel to Pieza 21
    print("\n3. Navigating to Pieza 21...")
    tap(1160, 879) # next
    time.sleep(0.5)
    tap(1160, 879) # next
    time.sleep(1.0)
    capture("03_p020_arcada_superior_pieza_21_d0.png")

    # 4. Switch to Arcada Inferior (16) at (943, 421)
    print("\n4. Switching to Arcada Inferior...")
    tap(943, 421)
    time.sleep(1.5)
    capture("04_p020_arcada_inferior_overview.png")

    # 5. In Arcada Inferior, navigate to tooth with findings (Pieza 37 / 38 D1)
    # Lower arch order: 48..41, 31..38
    print("\n5. Navigating carousel in Arcada Inferior towards 37/38...")
    # Swipe carousel or tap next a few times
    for _ in range(6):
        tap(1160, 879, delay=0.6)
    time.sleep(1.0)
    capture("05_p020_arcada_inferior_pieza_con_hallazgo_d1.png")

    # 6. Open Modal P-072: "Sobre la vista 3D" at (1208, 240)
    print("\n6. Opening Modal P-072 'Sobre la vista 3D'...")
    tap(1208, 240)
    time.sleep(1.2)
    capture("06_p072_modal_sobre_la_vista_3d.png")

    # Close modal (tap outside or back button)
    tap(640, 400)
    time.sleep(1.0)

    # 7. Open Modal P-050: Evolución Bucal / Seguimiento (tap P-050 button at 1109, 2297)
    print("\n7. Opening Modal P-050...")
    # Swipe down a bit to ensure P-050 button is visible
    swipe(640, 2000, 640, 1500, 300)
    time.sleep(0.8)
    # Find and tap P-050
    adb_cmd(["shell", "uiautomator", "dump", "/sdcard/dump.xml"])
    adb_cmd(["pull", "/sdcard/dump.xml", "dump_modal.xml"])
    if os.path.exists("dump_modal.xml"):
        import re
        content = open("dump_modal.xml", encoding="utf-8").read()
        m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*content-desc="P-050"', content)
        if not m:
            m = re.search(r'content-desc="P-050"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', content)
        if m:
            cx = (int(m.group(1)) + int(m.group(3))) // 2
            cy = (int(m.group(2)) + int(m.group(4))) // 2
            print(f"Tapping P-050 at ({cx}, {cy})")
            tap(cx, cy)
            time.sleep(1.5)
            capture("07_p050_modal_evolucion_bucal.png")
            # Close modal
            tap(1180, 500)
            time.sleep(1.0)

    # 8. Return to Tab 1 (Inicio) and navigate to P-015 "Mi Recuperación Dental" to verify 2D intact
    print("\n8. Navigating to Tab 1 (Inicio) to verify P-015...")
    tap(128, 2700) # Tab 1
    time.sleep(1.5)
    capture("08_p007_inicio_paciente.png")

    # Scroll down to Progreso de Tratamiento
    swipe(640, 2200, 640, 1000, 400)
    time.sleep(1.0)
    capture("09_p007_seccion_progreso_tratamiento.png")

    # Tap on treatment progress card to open P-015
    adb_cmd(["shell", "uiautomator", "dump", "/sdcard/dump.xml"])
    adb_cmd(["pull", "/sdcard/dump.xml", "dump_p015.xml"])
    if os.path.exists("dump_p015.xml"):
        import re
        content = open("dump_p015.xml", encoding="utf-8").read()
        m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*content-desc="[^"]*Presupuesto[^"]*"', content)
        if m:
            cx = (int(m.group(1)) + int(m.group(3))) // 2
            cy = (int(m.group(2)) + int(m.group(4))) // 2
            print(f"Tapping treatment card at ({cx}, {cy}) to open P-015...")
            tap(cx, cy)
            time.sleep(2.0)
            capture("10_p015_mi_recuperacion_dental_2d_preservada.png")

    print("\n=== QA CAPTURE SUITE COMPLETED SUCCESSFULLY ===")

if __name__ == "__main__":
    main()

