import subprocess
import time
import openpyxl
import sys
import xml.etree.ElementTree as ET

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def safe_login():
    target_email = "dr.controlled.qa@dentiscan.pe"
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

    print("Authenticating dentist via secure credentials vault...")

    # Tap email field (640, 1180)
    adb_shell("input tap 640 1180")
    time.sleep(0.5)
    # Select all and replace with target_email
    adb_shell("input keyevent 29 --meta_ctrl_on") # Ctrl+A
    adb_shell(f"input text {target_email}")
    time.sleep(0.5)

    # Tap password field center (640, 1490)
    adb_shell("input tap 640 1490")
    time.sleep(0.5)
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    # Hide keyboard
    adb_shell("input keyevent 111")
    time.sleep(0.5)

    # Tap Log In button center (640, 1851)
    adb_shell("input tap 640 1851")
    time.sleep(4.0)
    print("Login request sent.")

if __name__ == "__main__":
    safe_login()

