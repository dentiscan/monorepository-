import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def accurate_login():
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

    print("Step 1: Clean restart of application...")
    adb_shell("am force-stop com.dentiscan.frontend")
    adb_shell("pm clear com.dentiscan.frontend")
    time.sleep(1.0)
    adb_shell("monkey -p com.dentiscan.frontend -c android.intent.category.LAUNCHER 1")
    time.sleep(3.5)

    print("Step 2: Entering dentist email into [87, 1104][1193, 1269]...")
    adb_shell("input tap 640 1186")
    time.sleep(0.8)
    adb_shell(f"input text {target_email}")
    time.sleep(0.8)

    print("Step 3: Entering dentist password securely into [87, 1407][1193, 1572]...")
    adb_shell("input tap 640 1490")
    time.sleep(0.8)
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.8)

    print("Step 4: Hiding keyboard and tapping Log In [640, 1851]...")
    adb_shell("input keyevent 111")
    time.sleep(1.0)
    adb_shell("input tap 640 1851")
    time.sleep(4.5)
    print("Login sequence finished.")

if __name__ == "__main__":
    accurate_login()

