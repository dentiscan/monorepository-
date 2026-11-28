import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def run_adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    res = subprocess.run(cmd, capture_output=True, text=True)
    return res

def tap(x, y):
    run_adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(1)

def get_dump():
    run_adb(["shell", "uiautomator", "dump", "/sdcard/dump.xml"])
    run_adb(["pull", "/sdcard/dump.xml", "dump_local.xml"])
    if not os.path.exists("dump_local.xml"):
        return []
    tree = ET.parse("dump_local.xml")
    nodes = []
    for n in tree.iter():
        cd = n.attrib.get("content-desc") or ""
        t = n.attrib.get("text") or ""
        b = n.attrib.get("bounds") or ""
        val = cd if cd else t
        if val and b:
            m = re.findall(r"\[(\d+),(\d+)\]", b)
            if len(m) == 2:
                x1, y1 = int(m[0][0]), int(m[0][1])
                x2, y2 = int(m[1][0]), int(m[1][1])
                nodes.append({"text": val, "bounds": (x1, y1, x2, y2), "center": ((x1+x2)//2, (y1+y2)//2)})
    return nodes

def capture_screen(filename):
    os.makedirs("docs/evidencias_3d", exist_ok=True)
    path = os.path.join("docs", "evidencias_3d", filename)
    with open(path, "wb") as f:
        subprocess.run([ADB, "-s", DEVICE, "exec-out", "screencap", "-p"], stdout=f)
    print(f"Captured: {path} ({os.path.getsize(path)} bytes)")
    return path

def get_password_from_excel(email):
    wb = openpyxl.load_workbook(EXCEL_PATH)
    sheet = wb.active
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == email:
            return str(row[4]).strip()
    return None

def login_patient(email="prueba.10.linked.qa@dentiscan.pe"):
    pwd = get_password_from_excel(email)
    if not pwd:
        raise ValueError(f"Password not found for {email}")

    nodes = get_dump()
    for n in nodes:
        if "3D" in n["text"] or "Hola" in n["text"] or "DentiScan 3D" in n["text"]:
            print("Already on patient dashboard!")
            return

    # Check if email is already filled
    email_filled = any(email in n["text"] for n in nodes)
    if not email_filled:
        print("1. Tap email at 640, 1186")
        tap(640, 1186)
        run_adb(["shell", "input", "keyevent", "123"])
        for _ in range(8):
            run_adb(["shell", "input", "keyevent", "67", "67", "67", "67", "67", "67", "67", "67"])
        time.sleep(0.5)
        print("2. Type email")
        run_adb(["shell", "input", "text", email.replace("@", "\\@")])
        time.sleep(0.8)

    print("3. Tap password at 640, 1489")
    tap(640, 1489)
    run_adb(["shell", "input", "keyevent", "123"])
    for _ in range(8):
        run_adb(["shell", "input", "keyevent", "67", "67", "67", "67", "67", "67", "67", "67"])
    time.sleep(0.5)

    print("4. Type password securely")
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    run_adb(["shell", "input", "text", escaped_pwd])
    time.sleep(0.8)

    print("5. Dismiss keyboard")
    run_adb(["shell", "input", "keyevent", "111"])
    time.sleep(0.5)

    print("6. Tap Log In at 640, 1851")
    tap(640, 1851)
    time.sleep(5)
    print("Login completed.")

if __name__ == "__main__":
    import sys
    action = sys.argv[1] if len(sys.argv) > 1 else "login"
    if action == "login":
        login_patient()
    elif action == "dump":
        nodes = get_dump()
        for n in nodes:
            print(f"{n['text'][:50]} | {n['bounds']} | {n['center']}")
    elif action == "cap":
        name = sys.argv[2] if len(sys.argv) > 2 else "screen.png"
        capture_screen(name)
    elif action == "tap":
        tap(int(sys.argv[2]), int(sys.argv[3]))
    elif action == "swipe":
        run_adb(["shell", "input", "swipe", sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6] if len(sys.argv) > 6 else "300"])
        time.sleep(1)

