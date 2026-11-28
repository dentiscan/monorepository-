import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def main():
    target_email = "dr.controlled.qa@dentiscan.pe"
    wb = openpyxl.load_workbook(EXCEL_PATH)
    sheet = wb.active
    pwd = None
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == target_email:
            pwd = str(row[4]).strip()
            break
            
    if not pwd:
        print(f"ERROR: Password not found for {target_email} in Excel", file=sys.stderr)
        sys.exit(1)

    print("Tapping password field [640, 1531]...")
    adb_shell("input tap 640 1531")
    time.sleep(0.5)

    print("Injecting password securely...")
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    print("Tapping Log In [640, 1893]...")
    adb_shell("input tap 640 1893")
    print("Done tapping Log In.")

if __name__ == "__main__":
    main()
