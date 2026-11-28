import subprocess
import time
import openpyxl
import sys
import xml.etree.ElementTree as ET
import re

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True)

def login_dentist(email="dr.controlled.qa@dentiscan.pe"):
    # Read password from Excel securely
    wb = openpyxl.load_workbook(EXCEL_PATH)
    sheet = wb.active
    pwd = None
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == email:
            pwd = str(row[4]).strip()
            break

    if not pwd:
        raise ValueError(f"Password not found for {email}")

    print(f"Logging in dentist: {email}...")

    # Clear app data completely so fields are 100% empty
    adb(["shell", "pm", "clear", "com.dentiscan.frontend"])
    time.sleep(1.5)
    adb(["shell", "am", "start", "-n", "com.dentiscan.frontend/com.dentiscan.frontend.MainActivity"])
    time.sleep(5)

    # Dump UI
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])

    tree = ET.parse("scratch_ui_dump.xml")
    nodes = []
    for n in tree.iter():
        txt = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
        cls = n.attrib.get("class", "")
        bounds = n.attrib.get("bounds", "")
        if bounds:
            m = re.findall(r"\[(\d+),(\d+)\]", bounds)
            if len(m) == 2:
                cx = (int(m[0][0]) + int(m[1][0])) // 2
                cy = (int(m[0][1]) + int(m[1][1])) // 2
                nodes.append({"text": txt, "class": cls, "bounds": bounds, "center": (cx, cy)})

    edits = [n for n in nodes if "EditText" in n["class"]]
    if len(edits) < 2:
        print(f"Warning: found {len(edits)} EditTexts, trying fallback coordinates")
        email_center = (640, 1186)
        pwd_center = (640, 1490)
    else:
        email_center = edits[0]["center"]
        pwd_center = edits[1]["center"]

    # Tap and type email
    print(f"Tapping email at {email_center}...")
    adb(["shell", "input", "tap", str(email_center[0]), str(email_center[1])])
    time.sleep(0.4)
    # Clear any text
    for _ in range(40):
        adb(["shell", "input", "keyevent", "67"])
    adb(["shell", "input", "text", email.replace("@", "\\@")])
    time.sleep(0.5)
    adb(["shell", "input", "keyevent", "4"])  # dismiss keyboard
    time.sleep(0.5)

    # Tap and type password
    print(f"Tapping password at {pwd_center}...")
    adb(["shell", "input", "tap", str(pwd_center[0]), str(pwd_center[1])])
    time.sleep(0.4)
    for _ in range(40):
        adb(["shell", "input", "keyevent", "67"])
    escaped = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb(["shell", "input", "text", escaped])
    time.sleep(0.5)
    adb(["shell", "input", "keyevent", "4"])  # dismiss keyboard
    time.sleep(0.5)

    # Tap Log In
    print("Tapping Log In...")
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "scratch_ui_dump.xml"])
    tree2 = ET.parse("scratch_ui_dump.xml")
    login_btn_center = (640, 1851)
    for n in tree2.iter():
        txt = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
        bounds = n.attrib.get("bounds", "")
        if "Log In" in txt and bounds:
            m = re.findall(r"\[(\d+),(\d+)\]", bounds)
            if len(m) == 2:
                login_btn_center = ((int(m[0][0]) + int(m[1][0])) // 2, (int(m[0][1]) + int(m[1][1])) // 2)
                break

    adb(["shell", "input", "tap", str(login_btn_center[0]), str(login_btn_center[1])])
    time.sleep(5)
    print("Login sequence finished!")

if __name__ == "__main__":
    email = sys.argv[1] if len(sys.argv) > 1 else "dr.controlled.qa@dentiscan.pe"
    login_dentist(email)
