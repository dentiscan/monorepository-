import subprocess
import time
import os
from PIL import Image

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EVIDENCIAS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\evidencias_agenda"
BRAIN_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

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

def tap_xy(x, y, delay=1.5):
    print(f"Tap ({x}, {y})")
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(delay)

def main():
    print("Step 1: Create active appointment at 15:00...")
    # Tap Nueva Cita on O-018
    tap_xy(1026, 2481, 2.0)
    # Tap Seleccionar Paciente
    tap_xy(640, 585, 2.0)
    # Select first patient (Paciente Vinculado QA)
    tap_xy(640, 1102, 1.5)
    # Open calendar
    tap_xy(640, 1704, 2.0)
    # Swipe down to slots
    adb(["shell", "input", "swipe", "640", "2000", "640", "1200", "300"])
    time.sleep(1.0)
    # Tap slot 15:00 (around x=240, y=1820)
    tap_xy(240, 1820, 1.0)
    # Tap Confirmar Fecha y Hora
    tap_xy(835, 2658, 2.0)
    # Tap Confirmar Cita
    tap_xy(640, 2418, 3.0)
    # On O-116, tap Ver en Agenda
    tap_xy(640, 1842, 2.0)

    print("Step 2: Try to create second appointment at the same slot (15:00) to trigger O-077...")
    # Tap Nueva Cita
    tap_xy(1026, 2481, 2.0)
    # Tap Seleccionar Paciente
    tap_xy(640, 585, 2.0)
    # Select second patient (prueba01 prueba01) around y=1400
    tap_xy(640, 1400, 1.5)
    # Open calendar
    tap_xy(640, 1704, 2.0)
    # Swipe down to slots
    adb(["shell", "input", "swipe", "640", "2000", "640", "1200", "300"])
    time.sleep(1.0)
    # Tap slot 15:00
    tap_xy(240, 1820, 1.0)
    # Tap Confirmar Fecha y Hora
    tap_xy(835, 2658, 2.0)
    # Tap Confirmar Cita -> should trigger 409 Conflict -> O-077!
    tap_xy(640, 2418, 3.0)

    # Capture O-077
    capture("11_o077_conflicto_horario_no_disponible.png")

    # Tap Volver al formulario
    tap_xy(640, 2660, 1.5)
    # Tap Cancelar
    tap_xy(640, 2267, 2.0)

    print("Conflict test completed!")

if __name__ == "__main__":
    main()

