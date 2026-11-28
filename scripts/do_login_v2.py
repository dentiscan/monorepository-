import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True)

# Read password from Excel
wb = openpyxl.load_workbook(EXCEL_PATH)
sheet = wb.active
email = "prueba.10.linked.qa@dentiscan.pe"
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == email:
        pwd = str(row[4]).strip()
        break

# Step 1: Tap right side of email field
print("Tapping email field...")
adb(["shell", "input", "tap", "1100", "1186"])
time.sleep(0.5)

# Step 2: Delete 40 chars
print("Deleting old email...")
for _ in range(5):
    adb(["shell", "input", "keyevent", "67", "67", "67", "67", "67", "67", "67", "67"])
    time.sleep(0.1)

# Step 3: Type correct email
print("Typing email...")
adb(["shell", "input", "text", email.replace("@", "\\@")])
time.sleep(0.5)

# Step 4: Dismiss keyboard
adb(["shell", "input", "keyevent", "4"])
time.sleep(0.6)

# Step 5: Tap password field
print("Tapping password field...")
adb(["shell", "input", "tap", "1100", "1500"])
time.sleep(0.5)

# Step 6: Delete 40 chars in password field
print("Deleting old password...")
for _ in range(5):
    adb(["shell", "input", "keyevent", "67", "67", "67", "67", "67", "67", "67", "67"])
    time.sleep(0.1)

# Step 7: Type password securely
print("Typing password...")
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
adb(["shell", "input", "text", escaped_pwd])
time.sleep(0.5)

# Step 8: Dismiss keyboard
adb(["shell", "input", "keyevent", "4"])
time.sleep(0.6)

# Step 9: Tap Log In
print("Tapping Log In...")
adb(["shell", "input", "tap", "640", "1851"])
time.sleep(5)
print("Finished!")

