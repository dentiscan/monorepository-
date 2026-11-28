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

print("1. Tapping email at 640 1090...")
adb(["input", "tap", "640", "1090"])
time.sleep(0.5)

print("2. Clearing email...")
adb(["input", "keyevent", "123"])
for _ in range(50):
    adb(["input", "keyevent", "67"])
time.sleep(0.3)

print("3. Typing email...")
adb(["input", "text", "dr.controlled.qa\\@dentiscan.pe"])
time.sleep(0.5)

print("4. Tapping password at 640 1393...")
adb(["input", "tap", "640", "1393"])
time.sleep(0.5)

print("5. Clearing password...")
adb(["input", "keyevent", "123"])
for _ in range(50):
    adb(["input", "keyevent", "67"])
time.sleep(0.3)

print("6. Typing password...")
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
adb(["input", "text", escaped_pwd])
time.sleep(0.5)

print("7. Tapping Log In at 640 1755...")
adb(["input", "tap", "640", "1755"])
time.sleep(5.0)

print("Login executed.")
