import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def tab_login():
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

    print("Step 1: Tap password field at 640 1500...")
    adb_shell("input tap 640 1500")
    time.sleep(0.8)

    print("Step 2: Enter password securely...")
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(1.0)

    print("Step 3: Tap Log In while keyboard is open at 640 1670...")
    adb_shell("input tap 640 1670")
    time.sleep(2.0)

    # Dismiss keyboard and tap 1850 as fallback
    adb_shell("input keyevent 111")
    time.sleep(0.5)
    adb_shell("input tap 640 1850")
    time.sleep(4.0)

    # Navigate to Agenda tab at 384 2720
    print("Step 4: Navigate to Agenda tab at 384 2720...")
    adb_shell("input tap 384 2720")
    time.sleep(3.0)
    print("Login and navigation completed.")

if __name__ == "__main__":
    tab_login()
