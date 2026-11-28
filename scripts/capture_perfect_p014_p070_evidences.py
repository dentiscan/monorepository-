import os
import sys
import time
import subprocess
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
DOCS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(DOCS_DIR, exist_ok=True)
os.makedirs(ARTIFACT_DIR, exist_ok=True)

def adb(cmd):
    return subprocess.run([ADB, "-s", DEVICE, "shell", cmd], capture_output=True, text=True)

def tap(x, y, delay=1.5):
    adb(f"input tap {x} {y}")
    time.sleep(delay)

def swipe(x1, y1, x2, y2, duration=300, delay=1.5):
    adb(f"input swipe {x1} {y1} {x2} {y2} {duration}")
    time.sleep(delay)

def snap(filename):
    device_path = f"/sdcard/{filename}"
    adb(f"screencap -p {device_path}")
    doc_path = os.path.join(DOCS_DIR, filename)
    art_path = os.path.join(ARTIFACT_DIR, filename)
    subprocess.run([ADB, "-s", DEVICE, "pull", device_path, doc_path], capture_output=True)
    if os.path.exists(doc_path):
        with open(doc_path, "rb") as f_src, open(art_path, "wb") as f_dst:
            f_dst.write(f_src.read())
    print(f"Captured: {filename}")

def get_pwd(email_frag):
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    ws = wb.active
    for row in ws.iter_rows(min_row=2, values_only=True):
        if row[3] and email_frag in str(row[3]):
            return str(row[3]).strip(), str(row[4]).strip()
    raise ValueError(f"Credentials not found for {email_frag}")

def do_login(email_frag):
    email, pwd = get_pwd(email_frag)
    print(f"Performing login for {email}...")

    # Focus Email field (640, 1186)
    tap(640, 1186, 0.5)
    adb("input keyevent 123")
    for _ in range(60): adb("input keyevent 67")
    adb("input keyevent 122")
    for _ in range(60): adb("input keyevent 112")
    time.sleep(0.3)
    escaped_email = email.replace("@", r"\@")
    adb(f"input text {escaped_email}")
    time.sleep(0.5)

    # Focus Password field (640, 1490)
    tap(640, 1490, 0.5)
    adb("input keyevent 123")
    for _ in range(50): adb("input keyevent 67")
    adb("input keyevent 122")
    for _ in range(50): adb("input keyevent 112")
    time.sleep(0.3)
    escaped_pwd = pwd.replace("#", r"\#").replace("!", r"\!").replace("&", r"\&").replace("$", r"\$")
    adb(f"input text {escaped_pwd}")
    time.sleep(0.5)

    adb("input keyevent 111") # hide keyboard
    time.sleep(0.5)

    tap(640, 1851, 4.5) # Log In
    print("Login finished.")

def run_all():
    print("=== STARTING CAPTURE OF 11 PERFECT EVIDENCES ===")

    # RECORRIDO A: Dashboard P-007
    print("--- [1/11] Screenshot 01: P-007 Próxima Cita con dos flechas ---")
    snap("01_p007_tarjeta_proxima_cita_dos_flechas.png")

    print("--- [2/11] Screenshot 02: P-013 Agenda Paciente desde Flecha Superior ---")
    # Tap upper row of appointment (640, 946)
    tap(640, 946, 3.0)
    snap("02_p013_agenda_paciente_desde_flecha_superior.png")

    # Return to P-007
    tap(72, 220, 2.0)

    # RECORRIDO B: P-014 Ubicación de la Clínica
    print("--- [3/11] Screenshot 03: P-014 Mapa de Ubicación con Marcador ---")
    # Tap lower row of appointment (location / 2nd chevron) at (640, 1110)
    tap(640, 1110, 4.0)
    snap("03_p014_mapa_ubicacion_clinica_marcador.png")

    print("--- [4/11] Screenshot 04: P-014 Detalle Inferior con Horarios y Estado ---")
    snap("04_p014_detalle_inferior_horarios_y_estado.png")

    print("--- [5/11] Screenshot 05: P-014 Mapa con Zoom Interactivo ---")
    # Tap Zoom In button (1200, 320)
    tap(1200, 320, 1.5)
    snap("05_p014_mapa_zoom_interactivo.png")

    # RECORRIDO C: P-014 -> P-070 Perfil Público -> Chat P-016
    print("--- [6/11] Screenshot 06: P-070 Perfil Público Modo Paciente ---")
    # Tap «Tu odontólogo/a» button in bottom card (960, 2680)
    tap(960, 2680, 3.5)
    snap("06_p070_perfil_publico_odontologo_modo_paciente.png")

    print("--- [7/11] Screenshot 07: P-070 Botones Ver Clínica y Abrir Chat ---")
    # Scroll down to reveal full action buttons
    swipe(640, 2200, 640, 1200, 300, 2.0)
    snap("07_p070_botones_ver_clinica_y_abrir_chat.png")

    print("--- [8/11] Screenshot 08: P-016 Chat con Odontólogo desde Perfil ---")
    # Tap «Abrir chat» button at (960, 2650)
    tap(960, 2650, 3.5)
    snap("08_p016_chat_con_odontologo_desde_perfil.png")

    # Return to P-070 -> P-014 -> P-007
    tap(72, 220, 2.0)
    tap(72, 220, 2.0)
    tap(72, 220, 2.0)

    # RECORRIDO D: Tarjeta «Tu Clínica Odontológica» en P-007
    print("--- [9/11] Screenshot 09: P-007 Tarjeta Clínica Asociada con Acceso ---")
    snap("09_p007_tarjeta_clinica_asociada_acceso.png")

    print("--- [10/11] Screenshot 10: P-014 Acceso desde Tarjeta de Clínica Asociada ---")
    # Tap Tarjeta de clínica asociada (640, 540)
    tap(640, 540, 3.5)
    snap("10_p014_acceso_desde_tarjeta_clinica_asociada.png")

    # Return to P-007
    tap(72, 220, 2.0)

    # RECORRIDO E: Odontólogo en Modo Vista Previa P-070
    print("--- [11/11] Screenshot 11: P-070 Modo Vista Previa Odontólogo con Botón Volver ---")
    # Log out patient: tap Cerrar sesión at (1160, 264)
    tap(1160, 264, 1.5)
    # Confirm logout dialog tap (800, 1550)
    tap(800, 1550, 2.5)

    # Login as dentist
    do_login("dr.controlled.qa")

    # In dentist dashboard, tap Ajustes tab (1152, 2700)
    tap(1152, 2700, 2.5)
    # Tap «Perfil Profesional» at (640, 950)
    tap(640, 950, 3.0)
    # Scroll down in profile
    swipe(640, 2200, 640, 800, 300, 2.0)
    # Tap «Guardar y ver perfil público» at (640, 2600)
    tap(640, 2600, 3.5)
    snap("11_p070_modo_vista_previa_odontologo_boton_volver.png")

    # Return dentist: tap Volver button at (640, 2650) or back icon (72, 220)
    tap(72, 220, 2.0)
    tap(72, 220, 2.0)

    # Logout dentist
    swipe(640, 2200, 640, 600, 300, 1.5)
    tap(640, 2400, 2.0)
    tap(800, 1550, 3.0)

    # Re-login patient so patient dashboard remains active
    do_login("patient.linked.qa")
    print("=== ALL 11 EVIDENCES CAPTURED AND PATIENT RESTORED SUCCESSFULLY ===")

if __name__ == "__main__":
    run_all()

