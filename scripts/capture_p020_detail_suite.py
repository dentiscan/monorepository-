import subprocess
import time
import os
import shutil

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
OUT_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_3d_update"
ART_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

def adb_cmd(args):
    return subprocess.run([ADB, "-s", DEV] + args, capture_output=True, text=True)

def tap(x, y, delay=1.2):
    adb_cmd(["shell", "input", "tap", str(x), str(y)])
    time.sleep(delay)

def swipe(x1, y1, x2, y2, duration=350, delay=1.2):
    adb_cmd(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(delay)

def capture(name):
    path = os.path.join(OUT_DIR, name)
    art_path = os.path.join(ART_DIR, name)
    with open(path, "wb") as f:
        subprocess.run([ADB, "-s", DEV, "exec-out", "screencap", "-p"], stdout=f)
    shutil.copy2(path, art_path)
    size = os.path.getsize(path)
    print(f"Captured: {name} ({size} bytes)")
    return path

def main():
    print("1. Going back from P-015 to P-007...")
    tap(72, 240) # back
    time.sleep(1.0)

    print("2. Tapping 3D Tab (Tab 3) at (640, 2700)...")
    tap(640, 2700)
    time.sleep(2.0)

    print("3. Capturing P-020 Upper Arch...")
    capture("01_p020_arcada_superior_overview.png")

    print("4. Opening Modal P-072 'Sobre la vista 3D' at (1208, 240)...")
    tap(1208, 240)
    time.sleep(1.5)
    capture("06_p072_modal_sobre_la_vista_3d.png")

    print("5. Closing Modal P-072...")
    tap(640, 400) # tap backdrop
    time.sleep(1.0)

    print("6. Switching to Arcada Inferior at (943, 421)...")
    tap(943, 421)
    time.sleep(2.0)
    capture("04_p020_arcada_inferior_overview.png")

    print("7. Moving carousel to Pieza 37 (D1)...")
    # In lower arch, teeth go 48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38
    # Tap next (1160, 879) multiple times to reach 37
    for i in range(14):
        tap(1160, 879, delay=0.4)
    time.sleep(2.0)
    capture("05_p020_arcada_inferior_pieza_37_d1.png")

    print("8. Navigating to Pieza 38 (D1)...")
    tap(1160, 879, delay=1.0)
    time.sleep(1.5)
    capture("07_p020_arcada_inferior_pieza_38_d1.png")

    print("9. Switching back to Arcada Superior at (336, 421)...")
    tap(336, 421)
    time.sleep(2.0)
    capture("03_p020_arcada_superior_rotacion_3d.png")

    print("All captures completed.")

if __name__ == "__main__":
    main()

