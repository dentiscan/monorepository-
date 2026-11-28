import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

wb = openpyxl.load_workbook(EXCEL_PATH)
sheet = wb.active
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == "dr.controlled.qa@dentiscan.pe":
        pwd = str(row[4]).strip()
        break

def adb(args):
    return subprocess.run([ADB, "-s", DEVICE] + args, capture_output=True, text=True)

print("Tapping email field...")
adb(["shell", "input", "tap", "640", "1228"])
time.sleep(0.5)

print("Typing email...")
adb(["shell", "input", "text", "dr.controlled.qa\\@dentiscan.pe"])
time.sleep(0.5)

print("Tapping password field...")
adb(["shell", "input", "tap", "640", "1531"])
time.sleep(0.5)

print("Typing password...")
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
adb(["shell", "input", "text", escaped_pwd])
time.sleep(0.5)

print("Hiding keyboard...")
adb(["shell", "input", "keyevent", "111"])
time.sleep(0.5)

print("Tapping Log In button...")
adb(["shell", "input", "tap", "640", "1893"])
time.sleep(5)

print("Login submitted.")
