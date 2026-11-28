import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def prefilled_login(target_email="patient.linked.qa@dentiscan.pe"):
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

    print(f"Logging in as {target_email}...")

    # Focus Email field
    adb_shell("input tap 640 1186")
    time.sleep(0.5)
    adb_shell("input keyevent 123") # MOVE_END
    for _ in range(60):
        adb_shell("input keyevent 67")
    adb_shell("input keyevent 122") # MOVE_HOME
    for _ in range(60):
        adb_shell("input keyevent 112") # FORWARD_DEL
    time.sleep(0.3)

    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.5)

    # Focus Password field
    adb_shell("input tap 640 1490")
    time.sleep(0.5)
    adb_shell("input keyevent 123")
    for _ in range(50):
        adb_shell("input keyevent 67")
    adb_shell("input keyevent 122")
    for _ in range(50):
        adb_shell("input keyevent 112")
    time.sleep(0.3)

    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    adb_shell("input keyevent 111") # Hide keyboard
    time.sleep(0.5)

    adb_shell("input tap 640 1851") # Log In
    time.sleep(4.5)
    print("Login command completed.")

if __name__ == "__main__":
    email = sys.argv[1] if len(sys.argv) > 1 else "patient.linked.qa@dentiscan.pe"
    prefilled_login(email)
