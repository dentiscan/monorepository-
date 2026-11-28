import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def sh(cmd):
    return subprocess.run([ADB, "-s", DEV, "shell", cmd], capture_output=True, text=True)

target_email = "dr.controlled.qa@dentiscan.pe"
wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
sheet = wb.active
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == target_email:
        pwd = str(row[4]).strip()
        break

print("1. Tap email field...")
sh("input tap 640 1006")
time.sleep(0.5)
sh(f"input text {target_email}")
time.sleep(0.5)

print("2. Tap password field and clear old text...")
sh("input tap 640 1310")
time.sleep(0.5)
sh("input keyevent KEYCODE_MOVE_END")
for _ in range(45):
    sh("input keyevent 67")
time.sleep(0.3)

print("3. Enter password...")
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
sh(f"input text {escaped_pwd}")
time.sleep(0.5)

print("4. Hide keyboard...")
sh("input keyevent 111")
time.sleep(1.0)

print("5. Tap Log In...")
sh("input tap 640 1851")
time.sleep(4.0)

print("Done.")

