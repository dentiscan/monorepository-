import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
sheet = wb.active
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == "dr.controlled.qa@dentiscan.pe":
        pwd = str(row[4]).strip()
        break

def adb(cmd):
    return subprocess.run([ADB, "-s", DEVICE, "shell"] + cmd, capture_output=True, text=True)

print("1. Tap email at 640 1228...")
adb(["input", "tap", "640", "1228"])
time.sleep(0.5)

print("2. Type email...")
adb(["input", "text", "dr.controlled.qa\\@dentiscan.pe"])
time.sleep(0.5)

print("3. Dismiss keyboard...")
adb(["input", "keyevent", "111"])
time.sleep(1.0)

print("4. Tap password at 640 1531...")
adb(["input", "tap", "640", "1531"])
time.sleep(0.5)

print("5. Type password...")
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
adb(["input", "text", escaped_pwd])
time.sleep(0.5)

print("6. Dismiss keyboard...")
adb(["input", "keyevent", "111"])
time.sleep(1.0)

print("7. Tap Log In at 640 1893...")
adb(["input", "tap", "640", "1893"])
time.sleep(5.0)

print("Logged in.")
