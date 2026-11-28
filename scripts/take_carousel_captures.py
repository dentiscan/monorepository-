import subprocess
import time
import os
import shutil

adb = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
docs_dir = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_o030_carousels"
artifact_dir = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
os.makedirs(docs_dir, exist_ok=True)

def capture(filename):
    remote = f"/sdcard/{filename}"
    local_doc = os.path.join(docs_dir, filename)
    local_art = os.path.join(artifact_dir, filename)
    subprocess.run([adb, "-s", "emulator-5554", "shell", "screencap", "-p", remote], check=True)
    subprocess.run([adb, "-s", "emulator-5554", "pull", remote, local_doc], check=True)
    shutil.copy2(local_doc, local_art)
    print(f"Captured {filename} ({os.path.getsize(local_doc)} bytes)")

# 1. 01_o030_vista_inicial.png
print("1. Capturing 01_o030_vista_inicial.png...")
capture("01_o030_vista_inicial.png")

# 2. 02_o030_planes_carrusel.png
print("2. Capturing 02_o030_planes_carrusel.png...")
capture("02_o030_planes_carrusel.png")

# 3. 03_o030_planes_scroll_interno.png: swipe inside Carrusel A
print("3. Swiping inside Carrusel A (640, 1500 -> 640, 950)...")
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "1500", "640", "950", "350"])
time.sleep(1)
capture("03_o030_planes_scroll_interno.png")

# 4. Scroll main page down slightly to highlight Cuotas Activas
print("4. Scrolling main page to Cuotas Activas...")
# Swipe on the header area or below carousel to scroll main view
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "2200", "640", "1400", "400"])
time.sleep(1)
capture("04_o030_cuotas_activas.png")

# 5. Cobros independientes
print("5. Capturing Cobros Independientes...")
capture("05_o030_cobros_independientes.png")

# 6. Scroll further to show Historial de Transacciones
print("6. Scrolling to Historial de Transacciones...")
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "2200", "640", "1200", "400"])
time.sleep(1)
capture("06_o030_historial_transacciones.png")

# 7. Main page scroll demonstration
print("7. Capturing full scroll / bottom of screen...")
capture("07_o030_desplazamiento_principal.png")

print("All 7 screenshots captured successfully!")
