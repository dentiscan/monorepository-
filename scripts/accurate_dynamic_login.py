import subprocess
import time
import openpyxl
import sys
import xml.etree.ElementTree as ET
import re

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def dump_ui():
    adb_shell("uiautomator dump /sdcard/uidump.xml")
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "pull", "/sdcard/uidump.xml", "scratch_uidump.xml"], capture_output=True)
    return ET.parse("scratch_uidump.xml")

def get_bounds_center(bounds_str):
    # bounds="[87,924][1193,1089]"
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds_str)
    if m:
        x1, y1, x2, y2 = map(int, m.groups())
        return (x1 + x2) // 2, (y1 + y2) // 2
    return None

def login():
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

    print("Checking current screen...")
    tree = dump_ui()
    
    # Find email field
    email_edit = None
    pwd_edit = None
    login_btn = None
    
    for n in tree.iter():
        cls = n.attrib.get('class', '')
        desc = n.attrib.get('content-desc', '')
        text = n.attrib.get('text', '')
        
        if cls == 'android.widget.EditText':
            if n.attrib.get('password') == 'true':
                pwd_edit = n
            else:
                email_edit = n
        elif desc == 'Log In' or text == 'Log In':
            login_btn = n

    if email_edit is not None:
        cx, cy = get_bounds_center(email_edit.attrib['bounds'])
        print(f"Tapping email edit at {cx}, {cy}...")
        adb_shell(f"input tap {cx} {cy}")
        time.sleep(0.5)
        # Select all and delete in case there's old text
        adb_shell("input keyevent KEYCODE_MOVE_END")
        for _ in range(40):
            adb_shell("input keyevent 67") # backspace
        time.sleep(0.3)
        adb_shell(f"input text {target_email}")
        time.sleep(0.5)

    # Redump for password
    tree = dump_ui()
    for n in tree.iter():
        if n.attrib.get('class') == 'android.widget.EditText' and n.attrib.get('password') == 'true':
            pwd_edit = n
            break

    if pwd_edit is not None:
        cx, cy = get_bounds_center(pwd_edit.attrib['bounds'])
        print(f"Tapping password edit at {cx}, {cy}...")
        adb_shell(f"input tap {cx} {cy}")
        time.sleep(0.5)
        adb_shell("input keyevent KEYCODE_MOVE_END")
        for _ in range(40):
            adb_shell("input keyevent 67")
        time.sleep(0.3)
        escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
        adb_shell(f"input text {escaped_pwd}")
        time.sleep(0.5)

    # Hide keyboard
    print("Hiding keyboard...")
    adb_shell("input keyevent 111")
    time.sleep(1.0)

    # Redump to find Log In button
    tree = dump_ui()
    for n in tree.iter():
        desc = n.attrib.get('content-desc', '')
        text = n.attrib.get('text', '')
        if 'Log In' in desc or 'Log In' in text:
            login_btn = n
            break

    if login_btn is not None:
        cx, cy = get_bounds_center(login_btn.attrib['bounds'])
        print(f"Tapping Log In at {cx}, {cy}...")
        adb_shell(f"input tap {cx} {cy}")
        time.sleep(3.5)
    else:
        print("Tapping default Log In coordinates 640 1851...")
        adb_shell("input tap 640 1851")
        time.sleep(3.5)

    print("Login completed.")

if __name__ == "__main__":
    login()

