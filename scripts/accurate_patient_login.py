import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def login(target_email=None):
    if not target_email:
        target_email = sys.argv[1] if len(sys.argv) > 1 else "prueba.11.linked.qa@dentiscan.pe"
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

    # 1. Dismiss keyboard and scroll to top
    adb_shell("input keyevent 111")
    time.sleep(0.5)

    # 2. Tap email field (bounds [87,924][1193,1089] -> center 640, 1006)
    adb_shell("input tap 640 1006")
    time.sleep(0.4)
    # Select all and delete
    adb_shell("input keyevent 123") # END
    for _ in range(60):
        adb_shell("input keyevent 67")
    adb_shell("input keyevent 122") # HOME
    for _ in range(60):
        adb_shell("input keyevent 112")
    time.sleep(0.3)

    escaped_email = target_email.replace("@", "\\@")
    adb_shell(f"input text {escaped_email}")
    time.sleep(0.5)

    # 3. Dismiss keyboard so password field remains at known position
    adb_shell("input keyevent 111")
    time.sleep(0.5)

    # 4. Tap password field (bounds [87,1227][1193,1392] -> center 640, 1310)
    adb_shell("input tap 640 1310")
    time.sleep(0.4)
    adb_shell("input keyevent 123")
    for _ in range(60):
        adb_shell("input keyevent 67")
    adb_shell("input keyevent 122")
    for _ in range(60):
        adb_shell("input keyevent 112")
    time.sleep(0.3)

    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb_shell(f"input text {escaped_pwd}")
    time.sleep(0.5)

    # 5. Dismiss keyboard
    adb_shell("input keyevent 111")
    time.sleep(0.6)

    # 6. Dump to find Log In button position
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "uiautomator", "dump", "/data/local/tmp/uidump_btn.xml"], check=True)
    res = subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "cat", "/data/local/tmp/uidump_btn.xml"], capture_output=True, text=True)
    import re
    m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*content-desc="Log In"', res.stdout)
    if not m:
        m = re.search(r'content-desc="Log In"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', res.stdout)
    
    if m:
        x1, y1, x2, y2 = map(int, m.groups())
        cx = (x1 + x2) // 2
        cy = (y1 + y2) // 2
        print(f"Tapping Log In at ({cx}, {cy})")
        adb_shell(f"input tap {cx} {cy}")
    else:
        print("Fallback tap for Log In at (640, 1630)")
        adb_shell("input tap 640 1630")

    time.sleep(4.0)
    print("Done accurate login.")

if __name__ == "__main__":
    login()

