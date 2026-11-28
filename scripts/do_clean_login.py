import subprocess
import time
import openpyxl
import os

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def logout_patient_and_login_dentist():
    print("Step 1: Tap Ajustes Tab (1152, 2700)...")
    adb_shell("input tap 1152 2700")
    time.sleep(2)

    # Scroll down to find Cerrar Sesión
    print("Step 2: Scroll down on Ajustes...")
    adb_shell("input swipe 640 2000 640 500 300")
    time.sleep(1.5)

    # Tap Cerrar Sesión button (near bottom)
    print("Step 3: Tap Cerrar Sesión...")
    adb_shell("input tap 640 2300")
    time.sleep(1.5)

    # Confirm dialog if any
    adb_shell("input tap 800 1600")
    time.sleep(2.5)

    # Now we should be on login screen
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
        return

    print("Step 4: Tap email field (640, 1186)...")
    adb_shell("input tap 640 1186")
    time.sleep(0.8)
    
    # Clear any text in email (select all and backspace)
    adb_shell("input keyevent 29 --meta_ctrl_on") # Ctrl+A
    adb_shell("input keyevent 67") # backspace
    time.sleep(0.5)

    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.8)

    print("Step 5: Press TAB for password...")
    adb_shell("input keyevent 61")
    time.sleep(0.8)

    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.8)

    print("Step 6: Dismiss keyboard and tap Log In (640, 1851)...")
    adb_shell("input keyevent 111")
    time.sleep(0.8)
    adb_shell("input tap 640 1851")
    time.sleep(4.0)
    print("Login dentist finished.")

if __name__ == "__main__":
    logout_patient_and_login_dentist()
