import subprocess
import time
import os
import shutil
from PIL import Image

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
DOCS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
BRAIN_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(DOCS_DIR, exist_ok=True)
os.makedirs(BRAIN_DIR, exist_ok=True)

def adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True)

def capture_evidence(filename):
    path_docs = os.path.join(DOCS_DIR, filename)
    path_brain = os.path.join(BRAIN_DIR, filename)
    temp_remote = "/sdcard/evid.png"
    
    adb(["shell", "screencap", "-p", temp_remote])
    adb(["pull", temp_remote, path_docs])
    adb(["shell", "rm", temp_remote])
    
    shutil.copyfile(path_docs, path_brain)
    with Image.open(path_docs) as img:
        print(f"Captured and copied: {filename} ({img.size[0]}x{img.size[1]})")

def tap(x, y, delay=2.0):
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(delay)

def main():
    print("=== Capturing 5 Official Evidences for O-018 ===")

    # Step 1: Ensure modal is closed
    adb(["shell", "input", "keyevent", "4"]) # back key to close modal if open
    time.sleep(1.5)

    # Step 1: Capture Today (Miércoles 11 Noviembre 2026)
    print("1. Capturing Today view: 01_o018_hoy_linea_tiempo_actual.png...")
    capture_evidence("01_o018_hoy_linea_tiempo_actual.png")

    # Step 2: Open modal for past appointment Elena Rosales QA (tap Ver at 1072, 1007)
    print("2. Opening detail modal for finished appointment (Elena Rosales QA)...")
    tap(1072, 1007, delay=2.5)
    capture_evidence("02_o018_modal_detalle_cita_pasada_status_intacto.png")

    # Close modal (tap X or keyevent 4)
    print("Closing modal...")
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(2.0)

    # Step 3: Navigate to Yesterday (chevron left at 94, 430)
    print("3. Navigating to Yesterday (tap 94, 430)...")
    tap(94, 430, delay=2.5)
    capture_evidence("03_o018_ayer_sin_linea_etiquetas_ocultas.png")

    # Step 4: Navigate to Tomorrow (tap chevron right twice: yesterday -> today -> tomorrow)
    # Chevron right is at 1160, 430
    print("4. Navigating to Tomorrow (tap 1160, 430 twice)...")
    tap(1160, 430, delay=1.5) # from yesterday to today
    tap(1160, 430, delay=2.5) # from today to tomorrow
    capture_evidence("04_o018_manana_sin_linea_etiquetas_visibles.png")

    # Step 5: Return to Today (tap "Hoy" button or chevron left)
    # When viewing tomorrow, "Hoy" button is present to the left of chevron right (roughly at 1060, 430)
    # Or tap chevron left at 94, 430 to return to today
    print("5. Returning to Today (tap 94, 430)...")
    tap(94, 430, delay=2.5)
    capture_evidence("05_o018_volver_a_hoy_linea_restaurada.png")

    print("=== All 5 evidences captured successfully! ===")

if __name__ == "__main__":
    main()
