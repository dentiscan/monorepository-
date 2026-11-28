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

if not pwd:
    print("Password not found")
    exit(1)

print("1. Typing email...")
sh(f"input text {target_email}")
time.sleep(1.0)

print("2. TAB to password...")
sh("input keyevent 61")
time.sleep(1.0)

print("3. Typing password...")
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
sh(f"input text {escaped_pwd}")
time.sleep(1.0)

print("4. Dismissing keyboard...")
sh("input keyevent 111")
time.sleep(1.0)

print("5. Tapping Log In at 640 1710...")
sh("input tap 640 1710")
time.sleep(5.0)

print("Finished.")
