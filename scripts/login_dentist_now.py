import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

wb = openpyxl.load_workbook(EXCEL_PATH)
sheet = wb.active
email = "dr.controlled.qa@dentiscan.pe"
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == email:
        pwd = str(row[4]).strip()
        break

if not pwd:
    print("Password not found")
    exit(1)

# Tap email field center (640, 1220)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input tap 640 1220"])
time.sleep(0.8)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "for i in 1 2 3 4 5; do input keyevent 67 67 67 67 67; done"])
time.sleep(0.5)
escaped_email = email.replace("@", "\\@")
subprocess.run([ADB, "-s", "emulator-5554", "shell", f"input text {escaped_email}"])
time.sleep(0.8)

# Tap password field center (640, 1520)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input tap 640 1520"])
time.sleep(0.8)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "for i in 1 2 3 4 5; do input keyevent 67 67 67 67 67; done"])
time.sleep(0.5)
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
subprocess.run([ADB, "-s", "emulator-5554", "shell", f"input text {escaped_pwd}"])
time.sleep(0.8)

# Dismiss keyboard
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input keyevent 111"])
time.sleep(0.8)

# Tap Log In button [84, 1815][1196, 1971] -> center (640, 1893)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input tap 640 1893"])
time.sleep(5)
print("Login completed.")
