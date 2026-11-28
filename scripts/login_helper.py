import subprocess
import time
import openpyxl
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def login(target_email):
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
        
    print(f"Logging in user: {target_email}...")
    
    # 1. Tap email field (bounds [87,1104][1193,1269] -> center 640 1186)
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "input tap 640 1186"])
    time.sleep(0.5)
    # Clear any existing text
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "input keyevent 123; for i in 1 2 3 4 5 6 7 8; do input keyevent 67 67 67 67 67 67 67 67 67 67; done"])
    time.sleep(0.5)
    
    # Type email
    escaped_email = target_email.replace("@", "\\@")
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", f"input text {escaped_email}"])
    time.sleep(0.8)
    
    # 2. Tap password field (bounds [87,1407][1193,1572] -> center 640 1489)
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "input tap 640 1489"])
    time.sleep(0.5)
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "input keyevent 123; for i in 1 2 3 4 5 6 7 8; do input keyevent 67 67 67 67 67 67 67 67 67 67; done"])
    time.sleep(0.5)
    
    # Type password securely without printing
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", f"input text {escaped_pwd}"])
    time.sleep(0.8)
    
    # 3. Dismiss keyboard
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "input keyevent 111"])
    time.sleep(0.5)
    
    # 4. Tap Log In button (bounds [84,1773][1196,1929] -> center 640 1851)
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", "input tap 640 1851"])
    time.sleep(4)
    print("Login command dispatched.")

if __name__ == "__main__":
    email = sys.argv[1] if len(sys.argv) > 1 else "dr.controlled.qa@dentiscan.pe"
    login(email)

