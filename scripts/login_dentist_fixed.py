import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def clear_field():
    # Move to end, then backspace 50 times
    adb_shell("input keyevent 123; for i in $(seq 1 40); do input keyevent 67; done")

def login(target_email="dr.controlled.qa@dentiscan.pe"):
    wb = openpyxl.load_workbook(EXCEL_PATH)
    sheet = wb.active
    pwd = None
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == target_email:
            pwd = str(row[4]).strip()
            break
            
    if not pwd:
        print(f"ERROR: Password not found for {target_email} in Excel")
        sys.exit(1)
        
    print(f"Starting login for {target_email}...")

    # Press BACK twice to close any keyboard and reset focus
    adb_shell("input keyevent 4")
    time.sleep(0.5)
    adb_shell("input keyevent 4")
    time.sleep(0.5)

    # 1. Tap Email field (normal layout center: 640, 1186)
    adb_shell("input tap 640 1186")
    time.sleep(0.5)
    clear_field()
    time.sleep(0.3)
    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.5)

    # 2. Press TAB to go to password field directly, or tap password field when shifted
    # With keyboard open, password field center is Y=1310
    adb_shell("input tap 640 1310")
    time.sleep(0.5)
    clear_field()
    time.sleep(0.3)
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    # 3. Dismiss keyboard by pressing Back (keyevent 4)
    adb_shell("input keyevent 4")
    time.sleep(0.8)

    # 4. Now with keyboard closed, Log In button center is Y=1851
    adb_shell("input tap 640 1851")
    time.sleep(4)
    print("Login executed successfully.")

if __name__ == "__main__":
    login()
