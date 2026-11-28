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
    # Move cursor to end, then send 60 backspaces
    for _ in range(50):
        adb_shell("input keyevent 67")
        time.sleep(0.01)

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

    print(f"Executing clean login for {target_email}...")

    # 1. Tap email field center (640, 1186)
    adb_shell("input tap 640 1186")
    time.sleep(0.3)
    clear_field()
    time.sleep(0.2)
    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.3)

    # 2. Tap password field center (640, 1490)
    adb_shell("input tap 640 1490")
    time.sleep(0.3)
    clear_field()
    time.sleep(0.2)
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.3)

    # 3. Tap Log In button center (640, 1851)
    adb_shell("input tap 640 1851")
    time.sleep(3.5)

if __name__ == "__main__":
    email = sys.argv[1] if len(sys.argv) > 1 else "dr.controlled.qa@dentiscan.pe"
    login(email)
