import subprocess
import time
import os

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
OUT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

def adb(cmd):
    full_cmd = [ADB, "-s", DEVICE] + cmd
    return subprocess.run(full_cmd, capture_output=True, text=True)

def screenshot(name):
    path_device = f"/sdcard/{name}.png"
    adb(["shell", "screencap", "-p", path_device])
    local_path = os.path.join(OUT_DIR, f"{name}.png")
    adb(["pull", path_device, local_path])
    adb(["shell", "rm", path_device])
    print(f"Captured: {local_path}")
    return local_path

def tap(x, y, wait=1.0):
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(wait)

def swipe(x1, y1, x2, y2, duration=300, wait=1.0):
    adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(wait)

def type_text(text):
    adb(["shell", "input", "text", text])
    time.sleep(0.5)

print("1. Clearing package state & launching app...")
adb(["shell", "pm", "clear", "com.dentiscan.frontend"])
time.sleep(1.0)
adb(["shell", "am", "start", "-n", "com.dentiscan.frontend/.MainActivity"])
time.sleep(4.0)

# Capture 1: P-001 Acceso del paciente / Portal de Gestión
screenshot("p001_acceso_portal_gestion_unificado")

print("2. Logging in with QA-07...")
# Tap email field
tap(450, 750)
type_text("paciente.demo.2e00@dentiscan.pe")

# Tap password field
tap(450, 860)
type_text("Password123")
# Exclamation mark
adb(["shell", "input", "keycombination", "59", "8"])
time.sleep(0.5)

# Hide keyboard
adb(["shell", "input", "keyevent", "111"])
time.sleep(1.0)

# Tap Iniciar Sesión button
tap(450, 1020, wait=4.0)

# Verify we reached P-007
print("3. Navigating to Tab 4: Mis Ajustes (P-030)...")
# Tab 4 Ajustes is at x=810, y=1940
tap(810, 1940, wait=2.0)

# Capture 2: P-030 Mis Ajustes (Top)
screenshot("p030_01_mis_ajustes_oficial_top")

print("4. Testing P-031: Editar Perfil...")
# Tap 'Editar Perfil' button (around x=450, y=430)
tap(450, 430, wait=2.0)
screenshot("p031_01_editar_perfil_paciente")

# Go back to P-030
tap(60, 120, wait=1.5)

print("5. Testing P-026: Agregar Tarjeta...")
# Tap Edit on Visa Card tile (around x=770, y=780)
tap(770, 780, wait=2.0)
screenshot("p026_01_agregar_tarjeta_paciente")

# Go back to P-030
tap(60, 120, wait=1.5)

print("6. Testing P-025: Vincular Yape...")
# Tap Edit on Yape tile (around x=770, y=855)
tap(770, 855, wait=2.0)
screenshot("p025_01_vincular_yape_paciente")

# Go back to P-030
tap(60, 120, wait=1.5)

print("7. Testing P-080: Notificaciones Desactivadas...")
# Scroll down to notifications section
swipe(450, 1200, 450, 700, wait=1.5)

# Recordatorios switch is at right side (around x=810, y=860 or y=900)
# Let's inspect where it is or tap it
tap(810, 860, wait=1.5)
screenshot("p080_01_ajustes_notificaciones_desactivadas")

print("8. Testing P-079: Modo Oscuro...")
# Modo Oscuro switch is around x=810, y=1100
tap(810, 1100, wait=2.0)
screenshot("p079_01_ajustes_modo_oscuro")

# Scroll up slightly to show top in dark mode
swipe(450, 600, 450, 1200, wait=1.5)
screenshot("p079_02_ajustes_modo_oscuro_top")

# Scroll back down
swipe(450, 1200, 450, 600, wait=1.5)

print("9. Testing P-032: Política de Privacidad...")
# Tap Política de Privacidad tile (around x=450, y=1160)
tap(450, 1160, wait=2.0)
screenshot("p032_01_politica_privacidad_desde_ajustes")

# Go back to P-030
tap(60, 120, wait=1.5)

print("10. Testing P-077: Sesión Cerrada...")
# Scroll to bottom to reveal Cerrar Sesión button
swipe(450, 1400, 450, 700, wait=1.5)
# Tap Cerrar Sesión button (around x=450, y=1580 or y=1650)
tap(450, 1600, wait=1.5)

# Confirm dialog (ElevatedButton 'Cerrar Sesión')
# Dialog button is around x=650, y=1100
tap(650, 1100, wait=3.0)

screenshot("p077_01_sesion_cerrada_acceso_protegido")

print("11. Return to P-001 from P-077...")
# Tap 'Iniciar sesión' button (around x=450, y=1250)
tap(450, 1250, wait=2.0)
screenshot("p001_02_retorno_login_tras_cierre_sesion")

print("All screenshots captured successfully!")

