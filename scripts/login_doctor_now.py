import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def login():
    target_email = "dr.controlled.qa@dentiscan.pe"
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

    print("Step 1: Restart app clean...")
    adb_shell("am force-stop com.dentiscan.frontend")
    time.sleep(1.0)
    adb_shell("am start -n com.dentiscan.frontend/.MainActivity")
    time.sleep(5.0)

    # Dismiss any keyboard/dialog that might be lingering
    adb_shell("input keyevent 4")
    time.sleep(0.5)

    print("Step 2: Tap email field...")
    # In uidump.xml: bounds="[87,1008][1193,1173]" -> center is (640, 1090)
    adb_shell("input tap 640 1090")
    time.sleep(0.8)

    # Type email
    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.8)

    print("Step 3: Press TAB to focus password...")
    adb_shell("input keyevent 61")
    time.sleep(0.8)

    print("Step 4: Type password...")
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.8)

    print("Step 5: Dismiss keyboard...")
    adb_shell("input keyevent 111")
    time.sleep(0.5)
    adb_shell("input keyevent 4")
    time.sleep(0.5)

    print("Step 6: Tap Log In button...")
    # In uidump.xml: Log In is bounds="[84,1677][1196,1746]" -> center is (640, 1711)
    adb_shell("input tap 640 1711")
    time.sleep(5.0)

    print("Login completed successfully.")

if __name__ == "__main__":
    login()
