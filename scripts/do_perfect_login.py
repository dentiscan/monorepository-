import subprocess
import time
import openpyxl
import xml.etree.ElementTree as ET
import re

adb = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"

# 1. Load password securely from Excel
wb = openpyxl.load_workbook(r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx", data_only=True)
sheet = wb.active
email = "dr.controlled.qa@dentiscan.pe"
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == email:
        pwd = str(row[4]).strip()
        break

if not pwd:
    print("Could not find password in excel.")
    exit(1)

# Escape special shell characters for Android 'input text'
escaped_pwd = ""
for char in pwd:
    if char in r"#&!$();*|<>\'\"`~ ":
        escaped_pwd += "\\" + char
    else:
        escaped_pwd += char

# 2. Select email field and ensure it has correct email
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "tap", "640", "1370"])
time.sleep(0.3)
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "keyevent", "123"]) # MOVE_END
for _ in range(50):
    subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "keyevent", "67"])
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "text", email])
time.sleep(0.5)

# 3. Tap password field and clear
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "tap", "640", "1645"])
time.sleep(0.3)
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "keyevent", "123"])
for _ in range(50):
    subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "keyevent", "67"])
time.sleep(0.3)

# 4. Type escaped password
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "text", escaped_pwd])
time.sleep(0.5)

# 5. Dismiss keyboard
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "keyevent", "111"])
time.sleep(0.5)

# 6. Locate 'Iniciar Sesión' / 'Log In' button
subprocess.run([adb, "-s", "emulator-5554", "shell", "uiautomator", "dump", "/sdcard/btn.xml"], capture_output=True)
subprocess.run([adb, "-s", "emulator-5554", "pull", "/sdcard/btn.xml", "scripts/btn.xml"], capture_output=True)

login_y = 2004
if open("scripts/btn.xml", "r", encoding="utf-8").read():
    tree = ET.parse("scripts/btn.xml")
    for node in tree.getroot().iter("node"):
        desc = node.get("content-desc", "").lower()
        text = node.get("text", "").lower()
        if "iniciar sesi" in desc or "log in" in desc or "ingresar" in desc or "iniciar sesi" in text or "log in" in text:
            m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", ""))
            if m:
                x1, y1, x2, y2 = map(int, m.groups())
                login_y = (y1 + y2) // 2
                print(f"Found login button at y={login_y}")
                break

# Tap button
subprocess.run([adb, "-s", "emulator-5554", "shell", "input", "tap", "640", str(login_y)])
print("Submitted login request. Waiting 5 seconds...")
time.sleep(5)
