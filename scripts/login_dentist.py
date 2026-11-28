import subprocess
import time
import openpyxl

wb = openpyxl.load_workbook(r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx")
sheet = wb.active
email = "dr.controlled.qa@dentiscan.pe"
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == email:
        pwd = str(row[4]).strip()
        break

if not pwd:
    print("Password not found in Excel")
    exit(1)

adb = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"

# 1. Email field is already focused and empty. Type email with escaped @
escaped_email = email.replace("@", "\\@")
subprocess.run([adb, "-s", "emulator-5554", "shell", f"input text {escaped_email}"])
time.sleep(1)

# 2. Clear password field
subprocess.run([adb, "-s", "emulator-5554", "shell", "input tap 1100 1732; input keyevent 123; for i in 1 2 3 4 5 6 7 8; do input keyevent 67 67 67 67 67 67 67 67 67 67; done"])
time.sleep(1)

# 3. Type password (without printing or logging it)
escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!")
subprocess.run([adb, "-s", "emulator-5554", "shell", f"input text {escaped_pwd}"])
time.sleep(1)

# 4. Dismiss keyboard
subprocess.run([adb, "-s", "emulator-5554", "shell", "input keyevent 111"])
time.sleep(1)

# 5. Tap Log In (bounds [84,2016][1196,2172]) -> tap 640 2094
subprocess.run([adb, "-s", "emulator-5554", "shell", "input tap 640 2094"])
time.sleep(4)

print("Dentist login completed.")
