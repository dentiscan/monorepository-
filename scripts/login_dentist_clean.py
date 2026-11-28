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
        
    print(f"Starting clean login for {target_email}...")

    # Restart app clean
    adb_shell("am force-stop com.dentiscan.frontend")
    time.sleep(1)
    adb_shell("am start -n com.dentiscan.frontend/.MainActivity")
    time.sleep(6)

    # Tap email field
    adb_shell("input tap 640 1186")
    time.sleep(0.5)

    # Type email
    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.5)

    # Send TAB (keyevent 61) to focus password field
    adb_shell("input keyevent 61")
    time.sleep(0.5)

    # Type password securely
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    # Send ENTER (keyevent 66)
    adb_shell("input keyevent 66")
    time.sleep(1.0)

    # Also tap Log In button just in case: center 640 1851 (or with keyboard open 640 1671)
    adb_shell("input keyevent 111") # dismiss keyboard
    time.sleep(0.5)
    adb_shell("input tap 640 1851")
    time.sleep(4)
    print("Login executed.")

if __name__ == "__main__":
    login()

