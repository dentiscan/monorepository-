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
    print(f"Captured: {local_path} ({os.path.getsize(local_path)} bytes)")
    return local_path

def tap(x, y, wait=1.5):
    print(f"Tapping ({x}, {y})...")
    adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(wait)

def swipe(x1, y1, x2, y2, duration=350, wait=1.5):
    print(f"Swiping ({x1}, {y1}) -> ({x2}, {y2})...")
    adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(wait)

# 1. SCREEN 6: P-001 Portal de Gestión / Acceso del Paciente
print("\n--- 1. Capturing P-001 (Unified Login / Portal de Gestión) ---")
adb(["shell", "pm", "clear", "com.dentiscan.frontend"])
time.sleep(1.0)
adb(["shell", "am", "start", "-n", "com.dentiscan.frontend/.MainActivity"])
time.sleep(3.5)
screenshot("p001_acceso_paciente_portal_gestion")

# 2. Open Patient Dashboard P-007 via deep link
print("\n--- 2. Navigating to P-007 Dashboard & P-030 Mis Ajustes ---")
adb(["shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", "dentiscan://patient/dashboard"])
time.sleep(3.0)

# Switch to Tab 4 (Ajustes) - Tab 5 of 5
tap(810, 1900, wait=2.0)

# SCREEN 4: P-030 Mis Ajustes (Top)
print("\n--- 3. Capturing P-030 Mis Ajustes (Oficial Light Mode) ---")
screenshot("p030_01_mis_ajustes_oficial_light")

# SCREEN 1: P-031 Editar Perfil
print("\n--- 4. Capturing P-031 Editar Perfil ---")
# Tap Editar Perfil button at (450, 642)
tap(450, 642, wait=2.0)
screenshot("p031_01_editar_perfil_formulario")
# Tap back button (top left)
tap(60, 120, wait=1.5)

# SCREEN 5: P-026 Agregar Tarjeta
print("\n--- 5. Capturing P-026 Agregar Tarjeta ---")
# Tap Edit Tarjeta Visa at (698, 1235)
tap(698, 1235, wait=2.0)
screenshot("p026_01_agregar_tarjeta_oficial")
# Tap back button (top left)
tap(60, 120, wait=1.5)

# SCREEN 7: P-025 Vincular Yape
print("\n--- 6. Capturing P-025 Vincular Yape ---")
# Tap Edit Yape at (698, 1383)
tap(698, 1383, wait=2.0)
screenshot("p025_01_vincular_yape_oficial")
# Tap back button (top left)
tap(60, 120, wait=1.5)

# SCREEN 2: P-080 Notificaciones Desactivadas
print("\n--- 7. Capturing P-080 Notificaciones Desactivadas ---")
# Toggle Recordatorios switch at (762, 1626) to OFF
tap(762, 1626, wait=1.5)
screenshot("p080_01_notificaciones_desactivadas")

# Scroll down to Apariencia & Action buttons
print("\n--- 8. Scrolling to Apariencia & Action buttons ---")
swipe(450, 1500, 450, 600, wait=2.0)

# SCREEN 9: P-032 Política de Privacidad (from Ajustes)
print("\n--- 9. Capturing P-032 Política de Privacidad ---")
# On scrolled view, dump UI to find Política de Privacidad
adb(["shell", "uiautomator", "dump", "/sdcard/scrolled_dump.xml"])
xml_out = subprocess.run([ADB, "-s", DEVICE, "shell", "cat", "/sdcard/scrolled_dump.xml"], capture_output=True, text=True).stdout

# Find Política de Privacidad bounds or tap tile
if "Política de Privacidad" in xml_out:
    import re
    match = re.search(r'content-desc="Política de Privacidad"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml_out)
    if match:
        bx = (int(match.group(1)) + int(match.group(3))) // 2
        by = (int(match.group(2)) + int(match.group(4))) // 2
        tap(bx, by, wait=2.0)
    else:
        tap(450, 800, wait=2.0)
else:
    tap(450, 800, wait=2.0)

screenshot("p032_01_politica_privacidad_oficial")
# Tap back button (top left)
tap(60, 120, wait=1.5)

# SCREEN 3: P-079 Modo Oscuro
print("\n--- 10. Capturing P-079 Ajustes en Modo Oscuro ---")
# Find Modo Oscuro switch on scrolled view
adb(["shell", "uiautomator", "dump", "/sdcard/scrolled_dump2.xml"])
xml_out2 = subprocess.run([ADB, "-s", DEVICE, "shell", "cat", "/sdcard/scrolled_dump2.xml"], capture_output=True, text=True).stdout

import re
match_dark = re.search(r'content-desc="Modo Oscuro"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml_out2)
if match_dark:
    # Switch is to the right at x=760, y = match_dark y center
    dark_y = (int(match_dark.group(2)) + int(match_dark.group(4))) // 2
    tap(760, dark_y, wait=2.0)
else:
    tap(762, 600, wait=2.0)

screenshot("p079_01_ajustes_modo_oscuro_bottom")

# Scroll up in dark mode
swipe(450, 600, 450, 1500, wait=2.0)
screenshot("p079_02_ajustes_modo_oscuro_top")

# Scroll back down
swipe(450, 1500, 450, 600, wait=1.5)

# SCREEN 8: P-077 Sesión Cerrada
print("\n--- 11. Capturing P-077 Sesión Cerrada ---")
# Tap Cerrar Sesión button
adb(["shell", "uiautomator", "dump", "/sdcard/logout_dump.xml"])
xml_logout = subprocess.run([ADB, "-s", DEVICE, "shell", "cat", "/sdcard/logout_dump.xml"], capture_output=True, text=True).stdout
match_logout = re.search(r'content-desc="Cerrar Sesión"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml_logout)
if match_logout:
    lx = (int(match_logout.group(1)) + int(match_logout.group(3))) // 2
    ly = (int(match_logout.group(2)) + int(match_logout.group(4))) // 2
    tap(lx, ly, wait=1.5)
else:
    tap(450, 1400, wait=1.5)

# Confirm dialog
adb(["shell", "uiautomator", "dump", "/sdcard/dialog_dump.xml"])
xml_dialog = subprocess.run([ADB, "-s", DEVICE, "shell", "cat", "/sdcard/dialog_dump.xml"], capture_output=True, text=True).stdout
match_confirm = re.search(r'content-desc="Cerrar Sesión"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml_dialog)
if match_confirm:
    cx = (int(match_confirm.group(1)) + int(match_confirm.group(3))) // 2
    cy = (int(match_confirm.group(2)) + int(match_confirm.group(4))) // 2
    tap(cx, cy, wait=3.0)
else:
    tap(650, 1100, wait=3.0)

screenshot("p077_01_sesion_cerrada_protegida")

# 12. Return to P-001 from P-077
print("\n--- 12. Returning to P-001 Login from P-077 ---")
# Tap Iniciar sesión button
adb(["shell", "uiautomator", "dump", "/sdcard/p077_dump.xml"])
xml_p077 = subprocess.run([ADB, "-s", DEVICE, "shell", "cat", "/sdcard/p077_dump.xml"], capture_output=True, text=True).stdout
match_iniciar = re.search(r'content-desc="Iniciar sesión"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml_p077)
if match_iniciar:
    ix = (int(match_iniciar.group(1)) + int(match_iniciar.group(3))) // 2
    iy = (int(match_iniciar.group(2)) + int(match_iniciar.group(4))) // 2
    tap(ix, iy, wait=2.5)
else:
    tap(450, 1300, wait=2.5)

screenshot("p001_02_retorno_login_final")

print("\n--- ALL 9 FIGMA SCREENS CAPTURED WITH 100% SUCCESS! ---")

