import subprocess
import time
import shutil
import os

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
SCREENSHOTS_DIR = r"c:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(SCREENSHOTS_DIR, exist_ok=True)
os.makedirs(ARTIFACTS_DIR, exist_ok=True)

def sh(cmd):
    return subprocess.run([ADB, "-s", DEV, "shell", cmd], capture_output=True, text=True)

def tap(x, y, delay=1.2):
    print(f"Tapping ({x}, {y})...", flush=True)
    sh(f"input tap {x} {y}")
    time.sleep(delay)

def capture(filename):
    remote = f"/sdcard/{filename}"
    local_doc = os.path.join(SCREENSHOTS_DIR, filename)
    local_art = os.path.join(ARTIFACTS_DIR, filename)
    sh(f"screencap -p {remote}")
    subprocess.run([ADB, "-s", DEV, "pull", remote, local_doc], capture_output=True)
    shutil.copy2(local_doc, local_art)
    sh(f"rm -f {remote}")
    print(f"Captured: {filename} -> {local_doc} and {local_art}", flush=True)

def main():
    print("=== STARTING FILTER EVIDENCE CAPTURE ===", flush=True)

    # 1. Capture open modal (already open)
    capture("01_o061_modal_filtros_tipo_de_cita_5_opciones.png")

    # 2. Filter: Primera Consulta
    tap(672, 1980) # 'Primera Consulta'
    tap(640, 2712) # 'Aplicar Filtros'
    capture("02_o018_filtrado_primera_consulta.png")

    # 3. Filter: Revisión X-Ray / Diagnóstico
    tap(1208, 240) # open filter modal
    tap(375, 2148) # 'Revisión X-Ray / Diagnóstico'
    tap(640, 2712) # 'Aplicar Filtros'
    capture("03_o018_filtrado_revision_xray_diagnostico.png")

    # 4. Filter: Procedimientos (Endodoncia, Resina)
    tap(1208, 240) # open filter modal
    tap(452, 2316) # 'Procedimientos (Endodoncia, Resina)'
    tap(640, 2712) # 'Aplicar Filtros'
    capture("04_o018_filtrado_procedimientos.png")

    # 5. Filter: Mantenimiento / Limpieza
    tap(1208, 240) # open filter modal
    tap(384, 2484) # 'Mantenimiento / Limpieza'
    tap(640, 2712) # 'Aplicar Filtros'
    capture("05_o018_filtrado_mantenimiento_limpieza.png")

    # 6. Reset with 'Limpiar Todo'
    tap(1208, 240) # open filter modal
    tap(1047, 759) # 'Limpiar Todo'
    tap(640, 2712) # 'Aplicar Filtros'
    capture("06_o018_filtros_combinados_limpiar_todo.png")

    print("=== ALL 6 EVIDENCES SUCCESSFULLY CAPTURED ===", flush=True)

if __name__ == "__main__":
    main()

