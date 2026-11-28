import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def login(target_email="dr.controlled.qa@dentiscan.pe"):
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    sheet = wb.active
    pwd = None
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == target_email:
            pwd = str(row[4]).strip()
            break
            
    if not pwd:
        print(f"ERROR: Password not found for {target_email} in Excel")
        sys.exit(1)

    print(f"Logging in {target_email}...")
    # Tap email field
    adb_shell("input tap 640 1186")
    time.sleep(0.5)
    # Clear any text
    adb_shell("input keyevent 123")
    for _ in range(50):
        adb_shell("input keyevent 67")
    time.sleep(0.3)
    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.5)
    # Dismiss keyboard
    adb_shell("input keyevent 111")
    time.sleep(0.5)

    # Tap password field (now that keyboard is dismissed, it's at 640, 1490)
    adb_shell("input tap 640 1490")
    time.sleep(0.5)
    # Clear any text
    adb_shell("input keyevent 123")
    for _ in range(50):
        adb_shell("input keyevent 67")
    time.sleep(0.3)
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)
    # Dismiss keyboard
    adb_shell("input keyevent 111")
    time.sleep(0.5)

    # Tap Log In button at (640, 1851)
    adb_shell("input tap 640 1851")
    time.sleep(5.0)
    print("Login command complete.")

if __name__ == "__main__":
    email = sys.argv[1] if len(sys.argv) > 1 else "dr.controlled.qa@dentiscan.pe"
    login(email)

