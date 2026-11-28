import os
import sys
import time
import subprocess
import xml.etree.ElementTree as ET
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
EVIDENCES_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots_3d_update"
os.makedirs(EVIDENCES_DIR, exist_ok=True)

def run_adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    res = subprocess.run(cmd, capture_output=True, text=True)
    return res

def tap(x, y, delay=1.0):
    run_adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(delay)

def swipe(x1, y1, x2, y2, duration=300, delay=1.0):
    run_adb(["shell", "input", "swipe", str(x1), str(y1), str(x2), str(y2), str(duration)])
    time.sleep(delay)

def capture_screen(filename):
    path = os.path.join(EVIDENCES_DIR, filename)
    with open(path, "wb") as f:
        subprocess.run([ADB, "-s", DEVICE, "exec-out", "screencap", "-p"], stdout=f)
    print(f"Captured evidence: {path} ({os.path.getsize(path)} bytes)")
    return path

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
            import re
            m = re.findall(r"\[(\d+),(\d+)\]", b)
            if len(m) == 2:
                x1, y1 = int(m[0][0]), int(m[0][1])
                x2, y2 = int(m[1][0]), int(m[1][1])
                nodes.append({"text": val, "bounds": (x1, y1, x2, y2), "center": ((x1+x2)//2, (y1+y2)//2), "raw": n})
    return nodes

def get_password(email):
    wb = openpyxl.load_workbook(EXCEL_PATH)
    sheet = wb.active
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == email:
            return str(row[4]).strip()
    return None

def main():
    email = "prueba.11.linked.qa@dentiscan.pe"
    pwd = get_password(email)
    assert pwd, f"Password not found for {email}"

    print(f"1. Resetting app and launching fresh...")
    run_adb(["shell", "pm", "clear", "com.dentiscan.frontend"])
    time.sleep(1)
    run_adb(["reverse", "tcp:8000", "tcp:8005"])
    run_adb(["reverse", "tcp:8005", "tcp:8005"])
    run_adb(["shell", "monkey", "-p", "com.dentiscan.frontend", "-c", "android.intent.category.LAUNCHER", "1"])
    print("Waiting 5s for splash and login...")
    time.sleep(5)

    print("2. Entering credentials for prueba11...")
    # Email field center: 640, 1228
    tap(640, 1228, 0.5)
    run_adb(["shell", "input", "text", email.replace("@", "\\@")])
    time.sleep(0.5)
    run_adb(["shell", "input", "keyevent", "111"]) # dismiss
    time.sleep(0.5)

    # Password field center: 640, 1531
    tap(640, 1531, 0.5)
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    run_adb(["shell", "input", "text", escaped_pwd])
    time.sleep(0.5)
    run_adb(["shell", "input", "keyevent", "111"]) # dismiss
    time.sleep(0.5)

    # Tap Log In: 640, 1893
    print("3. Tapping Log In...")
    tap(640, 1893, 4.0)

    nodes = get_dump()
    print("Screen nodes count:", len(nodes))
    on_dash = any("3D" in n["text"] or "Hola" in n["text"] for n in nodes)
    print("On dashboard:", on_dash)
    if not on_dash:
        # maybe button shifted
        for n in nodes:
            if "Log In" in n["text"]:
                print("Tapping Log In at", n["center"])
                tap(n["center"][0], n["center"][1], 4.0)
                break

    capture_screen("01_p007_patient_home_unlocked.png")

    # Tap 3D tab: center (640, 2700)
    print("4. Tapping 3D tab...")
    tap(640, 2700, 3.0)
    capture_screen("02_p020_3d_model_unlocked_overview.png")

    nodes = get_dump()
    print("\n--- NODES ON 3D SCREEN ---")
    for n in nodes:
        print(f"[{n['text']}] at {n['center']}")

if __name__ == "__main__":
    main()

