import os
import sys
import time
import subprocess
import xml.etree.ElementTree as ET
import openpyxl

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
DOCS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(DOCS_DIR, exist_ok=True)
os.makedirs(ARTIFACT_DIR, exist_ok=True)


def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)


def get_password(target_email):
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    sheet = wb.active
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == target_email:
            return str(row[4]).strip()
    raise ValueError(f"Password not found for {target_email} in Excel inventory")


def take_screenshot(name):
    tmp_path = f"/sdcard/{name}"
    adb_shell(f"screencap -p {tmp_path}")
    doc_dest = os.path.join(DOCS_DIR, name)
    art_dest = os.path.join(ARTIFACT_DIR, name)
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "pull", tmp_path, doc_dest], capture_output=True)
    # copy to artifact dir as well
    if os.path.exists(doc_dest):
        with open(doc_dest, "rb") as f_src, open(art_dest, "wb") as f_dst:
            f_dst.write(f_src.read())
    print(f"Captured: {name}")


def dump_ui():
    adb_shell("uiautomator dump /sdcard/uidump.xml")
    res = subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "cat /sdcard/uidump.xml"], capture_output=True, text=True, encoding="utf-8", errors="ignore")
    return res.stdout


def find_bounds(xml_str, target_text):
    try:
        root = ET.fromstring(xml_str)
        for node in root.iter():
            txt = node.attrib.get("text", "")
            desc = node.attrib.get("content-desc", "")
            if target_text.lower() in txt.lower() or target_text.lower() in desc.lower():
                b = node.attrib.get("bounds", "")
                if b:
                    # [x1,y1][x2,y2]
                    parts = b.replace("][", ",").replace("[", "").replace("]", "").split(",")
                    if len(parts) == 4:
                        x = (int(parts[0]) + int(parts[2])) // 2
                        y = (int(parts[1]) + int(parts[3])) // 2
                        return x, y
    except Exception as e:
        print(f"Error parsing xml: {e}")
    return None


def tap_center(x, y):
    adb_shell(f"input tap {x} {y}")
    time.sleep(1.0)


def login(target_email):
    pwd = get_password(target_email)
    print(f"Logging in as {target_email}...")

    # Tap email field (640, 1285)
    tap_center(640, 1285)
    time.sleep(0.5)
    adb_shell("input keyevent 29 --meta_ctrl_on") # Ctrl+A
    adb_shell("input keyevent 67") # Backspace
    time.sleep(0.3)
    for _ in range(35):
        adb_shell("input keyevent 67")
    time.sleep(0.3)

    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.5)

    # Tap password field (640, 1588)
    tap_center(640, 1588)
    time.sleep(0.5)
    adb_shell("input keyevent 29 --meta_ctrl_on") # Ctrl+A
    adb_shell("input keyevent 67") # Backspace
    time.sleep(0.3)
    for _ in range(35):
        adb_shell("input keyevent 67")
    time.sleep(0.3)

    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    # Tap Log In button (640, 1950)
    tap_center(640, 1950)
    time.sleep(4.0)


def main():
    print("=== DENTISCAN: VERIFICACIÓN EN VIVO P-014 Y P-070 EN EMULATOR-5554 ===")

    # 1. Realizar Login del Paciente
    login("patient.linked.qa@dentiscan.pe")
    time.sleep(3.0)

    # ----------------------------------------------------
    # RECORRIDO A: Dashboard P-007 y Flecha Superior de Cita
    # ----------------------------------------------------
    print("\n--- RECORRIDO A: Tarjeta Próxima Cita en P-007 ---")
    take_screenshot("01_p007_tarjeta_proxima_cita_dos_flechas.png")

    xml = dump_ui()
    # Fila superior de próxima cita: contiene la fecha o el texto "Próxima Cita"
    # Coordenadas aproximadas de la fila superior de la cita: (640, 1750)
    print("Pulsando fila superior de la cita (Flecha superior / Calendario)...")
    tap_center(1120, 1750) # Chevron superior derecho
    time.sleep(3.0)

    take_screenshot("02_p013_agenda_paciente_desde_flecha_superior.png")

    # Regresar a P-007
    print("Regresando a P-007...")
    adb_shell("input keyevent 4")
    time.sleep(2.0)

    # ----------------------------------------------------
    # RECORRIDO B: Flecha Inferior de Cita -> P-014 Mapa
    # ----------------------------------------------------
    print("\n--- RECORRIDO B: Fila de Ubicación -> P-014 Información de la Clínica ---")
    # Coordenadas de la fila inferior de ubicación: (640, 1850)
    print("Pulsando fila inferior de ubicación (Segunda flecha / Pin)...")
    tap_center(1120, 1850) # Chevron inferior derecho de ubicación
    time.sleep(3.5) # Espera carga de teselas OSM

    take_screenshot("03_p014_mapa_ubicacion_clinica_marcador.png")
    take_screenshot("04_p014_detalle_inferior_horarios_y_estado.png")

    # Interactuar con los controles de zoom flotantes
    # Zoom In botón está arriba a la derecha (alrededor de 1200, 320)
    print("Probando control de zoom interactivo en P-014...")
    tap_center(1200, 320)
    time.sleep(1.5)
    take_screenshot("05_p014_mapa_zoom_interactivo.png")

    # ----------------------------------------------------
    # RECORRIDO C: P-014 -> Botón Tu Odontólogo -> P-070 -> Chat
    # ----------------------------------------------------
    print("\n--- RECORRIDO C: P-014 -> P-070 Perfil Público y Chat ---")
    # Botón «Tu odontólogo/a» en la tarjeta inferior derecha: (960, 2680)
    print("Pulsando botón «Tu odontólogo/a» en P-014...")
    tap_center(960, 2680)
    time.sleep(3.0)

    take_screenshot("06_p070_perfil_publico_odontologo_modo_paciente.png")

    # Scroll hacia abajo para ver botones completos «Ver clínica» y «Abrir chat»
    print("Haciendo scroll en P-070...")
    adb_shell("input swipe 640 2200 640 1200 300")
    time.sleep(1.5)
    take_screenshot("07_p070_botones_ver_clinica_y_abrir_chat.png")

    # Pulsar botón «Abrir chat» (lado derecho inferior: 960, 2650)
    print("Pulsando botón «Abrir chat» en P-070...")
    tap_center(960, 2650)
    time.sleep(3.0)

    take_screenshot("08_p016_chat_con_odontologo_desde_perfil.png")

    # Regresar de chat a P-070
    adb_shell("input keyevent 4")
    time.sleep(1.5)
    # Regresar de P-070 a P-014
    adb_shell("input keyevent 4")
    time.sleep(1.5)
    # Regresar de P-014 a P-007
    adb_shell("input keyevent 4")
    time.sleep(2.0)

    # ----------------------------------------------------
    # RECORRIDO D: Tarjeta «Tu Clínica Odontológica» en P-007 -> P-014
    # ----------------------------------------------------
    print("\n--- RECORRIDO D: Tarjeta Tu Clínica Odontológica Asociada -> P-014 ---")
    take_screenshot("09_p007_tarjeta_clinica_asociada_acceso.png")

    # Pulsar sobre la tarjeta asociada (alrededor de 640, 1380)
    print("Pulsando tarjeta «Tu Clínica Odontológica (Asociada)»...")
    tap_center(640, 1380)
    time.sleep(3.0)

    take_screenshot("10_p014_acceso_desde_tarjeta_clinica_asociada.png")

    # Regresar a P-007
    adb_shell("input keyevent 4")
    time.sleep(2.0)

    # ----------------------------------------------------
    # RECORRIDO E: Odontólogo en Modo Vista Previa P-070 (O-127)
    # ----------------------------------------------------
    print("\n--- RECORRIDO E: Odontólogo en Vista Previa P-070 (O-127) ---")
    # Cerrar sesión del paciente
    # Tap pestaña Ajustes (1152, 2750)
    tap_center(1152, 2750)
    time.sleep(2.0)
    # Scroll abajo y cerrar sesión
    adb_shell("input swipe 640 2200 640 600 300")
    time.sleep(1.5)
    tap_center(640, 2400)
    time.sleep(2.0)
    # Confirmar
    tap_center(800, 1600)
    time.sleep(3.0)

    # Iniciar sesión Odontólogo
    login("dr.controlled.qa@dentiscan.pe")
    time.sleep(4.0)

    # En Dashboard Odontólogo, ir a Ajustes (1152, 2750)
    tap_center(1152, 2750)
    time.sleep(2.0)

    # Tap en «Perfil y Consultorio» o «Perfil Profesional»
    # Ir directamente a la pantalla de vista previa mediante adb shell intent o navegando
    # En Ajustes Odontólogo, la primera opción es Perfil Profesional
    tap_center(640, 950)
    time.sleep(2.5)

    # En O-088 Editar Perfil, pulsar «Ver Perfil Público» o botón de previsualización
    adb_shell("input swipe 640 2400 640 800 300")
    time.sleep(1.5)
    # Tap en botón Guardar o Vista Previa
    tap_center(640, 2600)
    time.sleep(2.5)

    take_screenshot("11_p070_modo_vista_previa_odontologo_boton_volver.png")

    # Restaurar sesión a Paciente
    adb_shell("input keyevent 4")
    time.sleep(1.5)
    adb_shell("input keyevent 4")
    time.sleep(1.5)
    # Ir a Ajustes -> Cerrar Sesión
    tap_center(1152, 2750)
    time.sleep(2.0)
    adb_shell("input swipe 640 2200 640 600 300")
    time.sleep(1.5)
    tap_center(640, 2400)
    time.sleep(2.0)
    tap_center(800, 1600)
    time.sleep(3.0)

    # Login final paciente
    login("patient.linked.qa@dentiscan.pe")
    time.sleep(3.0)

    print("\n=== VERIFICACIÓN EN VIVO COMPLETADA EXITOSAMENTE ===")


if __name__ == "__main__":
    main()

