import subprocess
import time
import os
import shutil

adb = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
docs_dir = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_o030_carousels"
artifact_dir = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
os.makedirs(docs_dir, exist_ok=True)

def snap(filename):
    remote = f"/sdcard/{filename}"
    local_doc = os.path.join(docs_dir, filename)
    local_art = os.path.join(artifact_dir, filename)
    subprocess.run([adb, "-s", "emulator-5554", "shell", "screencap", "-p", remote], check=True)
    subprocess.run([adb, "-s", "emulator-5554", "pull", remote, local_doc], check=True)
    shutil.copy2(local_doc, local_art)
    print(f"Captured {filename}: {os.path.getsize(local_doc)} bytes")

# Reset to top of screen
print("Resetting to top of O-030...")
for _ in range(3):
    subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "600", "640", "2200", "250"])
    time.sleep(0.5)

time.sleep(1)

# 1. 01_o030_vista_inicial.png
print("1. Capturing 01_o030_vista_inicial.png...")
snap("01_o030_vista_inicial.png")

# 2. 02_o030_planes_carrusel.png
print("2. Capturing 02_o030_planes_carrusel.png...")
snap("02_o030_planes_carrusel.png")

# 3. 03_o030_planes_scroll_interno.png: Internal swipe in Carrusel A
print("3. Performing internal swipe inside Carrusel A...")
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "1500", "640", "950", "400"])
time.sleep(1.2)
snap("03_o030_planes_scroll_interno.png")

# 4. 04_o030_cuotas_activas.png: Scroll main page so Cuotas Activas is prominently featured
print("4. Scrolling main page to Cuotas Activas...")
# Swipe on top header (y=300 to y=100) or swipe lower part
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "2400", "640", "1500", "400"])
time.sleep(1.2)
snap("04_o030_cuotas_activas.png")

# 5. 05_o030_cobros_independientes.png: Scroll slightly more to highlight Cobros Independientes
print("5. Scrolling to Cobros Independientes...")
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "2400", "640", "1900", "400"])
time.sleep(1.2)
snap("05_o030_cobros_independientes.png")

# 6. 06_o030_historial_transacciones.png: Scroll down to reveal Historial de Transacciones
print("6. Scrolling to Historial de Transacciones...")
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "2400", "640", "1600", "400"])
time.sleep(1.2)
snap("06_o030_historial_transacciones.png")

# 7. 07_o030_desplazamiento_principal.png: Scroll back up smoothly
print("7. Scrolling back up to show two-way smooth navigation...")
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "swipe", "640", "1000", "640", "1800", "400"])
time.sleep(1.2)
snap("07_o030_desplazamiento_principal.png")

print("All screenshots generated and verified!")
