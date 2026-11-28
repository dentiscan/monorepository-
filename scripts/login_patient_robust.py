import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_cmd(args):
    return subprocess.run([ADB, "-s", DEVICE, "shell"] + args, capture_output=True, text=True)

# Read password safely from Excel
wb = openpyxl.load_workbook(EXCEL, data_only=True)
pwd = None
for row in wb.active.iter_rows(values_only=True):
    if row and len(row) >= 5 and "patient.linked.qa" in str(row[3]):
        pwd = str(row[4]).strip()
        break

if not pwd:
    print("Password not found in Excel")
    exit(1)

# Tap email field, clear it, and type email
adb_cmd(["input", "tap", "640", "1080"])
time.sleep(0.4)
adb_cmd(["input", "keyevent", "123"]) # Move cursor to end
for _ in range(60):
    adb_cmd(["input", "keyevent", "67"]) # Backspace
time.sleep(0.2)
adb_cmd(["input", "text", "patient.linked.qa\\@dentiscan.pe"])
time.sleep(0.4)

# Tap password field, clear it, and type password
adb_cmd(["input", "tap", "640", "1380"])
time.sleep(0.4)
adb_cmd(["input", "keyevent", "123"])
for _ in range(60):
    adb_cmd(["input", "keyevent", "67"])
time.sleep(0.2)
esc_pwd = pwd.replace("#", r"\#").replace("!", r"\!").replace("&", r"\&").replace("$", r"\$")
adb_cmd(["input", "text", esc_pwd])
time.sleep(0.4)

# Close keyboard
adb_cmd(["input", "keyevent", "111"])
time.sleep(0.5)

# Tap Log In
adb_cmd(["input", "tap", "640", "1755"])
time.sleep(5.0)
print("Patient login executed successfully.")
