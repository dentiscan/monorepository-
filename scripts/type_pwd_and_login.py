import openpyxl
import subprocess
import time

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
wb = openpyxl.load_workbook(r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx", data_only=True)
pwd = None
for row in wb.active.iter_rows(values_only=True):
    if row and len(row) >= 5 and "patient.linked.qa" in str(row[3]):
        pwd = str(row[4]).strip()
        break

# Tap password field (640, 1490)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input tap 640 1490"])
time.sleep(0.5)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input keyevent 123"])
for _ in range(50):
    subprocess.run([ADB, "-s", "emulator-5554", "shell", "input keyevent 67"])

escaped_pwd = pwd.replace("#", r"\#").replace("!", r"\!").replace("&", r"\&").replace("$", r"\$")
subprocess.run([ADB, "-s", "emulator-5554", "shell", f"input text {escaped_pwd}"])
time.sleep(0.5)

subprocess.run([ADB, "-s", "emulator-5554", "shell", "input keyevent 111"])
time.sleep(0.5)

# Tap Log In button at (640, 1851)
subprocess.run([ADB, "-s", "emulator-5554", "shell", "input tap 640 1851"])
time.sleep(5.0)
print("Login done!")
