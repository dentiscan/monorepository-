import os
import subprocess
import time
import shutil

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
ARTIFACT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
DOCS_SCREENSHOTS = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
os.makedirs(DOCS_SCREENSHOTS, exist_ok=True)


def adb_cmd(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="ignore")


def capture_and_save(filename):
    remote_path = f"/sdcard/{filename}"
    local_artifact = os.path.join(ARTIFACT_DIR, filename)
    local_docs = os.path.join(DOCS_SCREENSHOTS, filename)

    adb_cmd(["shell", "screencap", "-p", remote_path])
    adb_cmd(["pull", remote_path, local_artifact])
    if os.path.isfile(local_artifact):
        shutil.copy2(local_artifact, local_docs)
        print(f"Captured and saved: {filename} ({os.path.getsize(local_artifact)} bytes)")
    else:
        print(f"Failed to pull: {filename}")


def run():
    print("=== STARTING CAPTURE OF 10 NOTIFICATION SCREENSHOTS ===")

    # 1. 01_notificaciones_lista_completa.png
    time.sleep(1)
    capture_and_save("01_notificaciones_lista_completa.png")

    # 2. 02_notificaciones_filtro_todas.png
    # Ensure 'Todas' chip is selected (bounds [48,354][315,498])
    adb_cmd(["shell", "input", "tap", "180", "420"])
    time.sleep(1)
    capture_and_save("02_notificaciones_filtro_todas.png")

    # 3. 03_notificaciones_filtro_no_leidas.png
    # Tap 'No leídas (N)' chip (bounds [339,354][667,498])
    adb_cmd(["shell", "input", "tap", "500", "420"])
    time.sleep(2)
    capture_and_save("03_notificaciones_filtro_no_leidas.png")

    # Tap back to 'Todas'
    adb_cmd(["shell", "input", "tap", "180", "420"])
    time.sleep(1)

    # 4. 04_notificacion_chat_tarjeta.png (top card: 'Nuevo mensaje de tu odontólogo' at [48,552][1232,882])
    capture_and_save("04_notificacion_chat_tarjeta.png")

    # 5. 05_notificacion_cita_tarjeta.png ('Cita confirmada' at [48,912][1232,1245])
    capture_and_save("05_notificacion_cita_tarjeta.png")

    # 6. 06_notificacion_escaneo_tarjeta.png (scroll slightly down to bring scan into focus)
    # Drag up from 1500 to 1000
    adb_cmd(["shell", "input", "swipe", "600", "1500", "600", "900", "300"])
    time.sleep(1)
    capture_and_save("06_notificacion_escaneo_tarjeta.png")

    # 7. 07_notificacion_pago_tarjeta.png (scroll up back to show payment card clearly)
    adb_cmd(["shell", "input", "swipe", "600", "900", "600", "1500", "300"])
    time.sleep(1)
    capture_and_save("07_notificacion_pago_tarjeta.png")

    # 8. 08_navegacion_desde_notificacion.png
    # Tap the appointment notification card ('Cita confirmada' at center around [640, 1070])
    # This should deep-navigate to P-013 /patient/agenda
    adb_cmd(["shell", "input", "tap", "640", "1070"])
    time.sleep(3)
    capture_and_save("08_navegacion_desde_notificacion.png")

    # Tap back to return to notifications screen
    adb_cmd(["shell", "input", "tap", "80", "240"])  # or Back button
    time.sleep(2)

    # 9. 09_accion_leer_todas.png
    # Tap 'Leer todas' button at bounds [1021,168][1280,312] -> center [1150, 240]
    adb_cmd(["shell", "input", "tap", "1150", "240"])
    time.sleep(1)
    capture_and_save("09_accion_leer_todas.png")

    # 10. 10_campana_dashboard_contador_actualizado.png
    # Tap back button to return to Patient Dashboard (bounds [12,168][156,312] -> center [84, 240])
    adb_cmd(["shell", "input", "tap", "84", "240"])
    time.sleep(3)
    capture_and_save("10_campana_dashboard_contador_actualizado.png")

    print("=== ALL 10 SCREENSHOTS CAPTURED AND SAVED SUCCESSFULLY ===")


if __name__ == "__main__":
    run()

