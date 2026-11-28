import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def reliable_login(target_email):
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

    print(f"Step 1: Clean restart of application for {target_email}...")
    adb_shell("am force-stop com.dentiscan.frontend")
    time.sleep(1.0)
    adb_shell("monkey -p com.dentiscan.frontend -c android.intent.category.LAUNCHER 1")
    time.sleep(3.5)

    print("Step 2: Entering email into [87, 1146][1193, 1311] (center 640, 1228)...")
    adb_shell("input tap 640 1228")
    time.sleep(0.8)
    adb_shell(f"input text {target_email}")
    time.sleep(0.8)

    print("Step 3: Entering password into [87, 1449][1193, 1614] (center 640, 1531)...")
    adb_shell("input tap 640 1531")
    time.sleep(0.8)

    print("Step 4: Entering password securely...")
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.8)

    print("Step 5: Dismissing keyboard and tapping Log In [640, 1893]...")
    adb_shell("input keyevent 4")
    time.sleep(0.8)
    adb_shell("input tap 640 1893")
    time.sleep(5.0)
    print("Login sequence finished.")

if __name__ == "__main__":
    email = sys.argv[1] if len(sys.argv) > 1 else "dr.controlled.qa@dentiscan.pe"
    reliable_login(email)
