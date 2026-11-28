import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    return subprocess.run(cmd, capture_output=True, text=True)

# Read password from Excel securely
wb = openpyxl.load_workbook(EXCEL_PATH)
sheet = wb.active
email = "prueba.10.linked.qa@dentiscan.pe"
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == email:
        pwd = str(row[4]).strip()
        break

if not pwd:
    raise ValueError("Password not found")

# Step 1: Force stop + clear app data for a completely clean slate
print("Step 1: Force stop and clear app data...")
adb(["shell", "pm", "clear", "com.dentiscan.frontend"])
time.sleep(2)

# Step 2: Launch fresh
print("Step 2: Launch app...")
adb(["shell", "am", "start", "-n", "com.dentiscan.frontend/com.dentiscan.frontend.MainActivity"])
time.sleep(5)

# Step 3: Now the login screen should be totally clean. Use uiautomator to find elements.
print("Step 3: Dump UI to find fields...")
adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
res = adb(["pull", "/sdcard/uidump.xml", "uidump.xml"])
print(f"Pull result: {res.returncode}")

import xml.etree.ElementTree as ET
import re

tree = ET.parse("uidump.xml")
nodes = []
for n in tree.iter():
    txt = n.attrib.get("text", "")
    cls = n.attrib.get("class", "")
    bounds = n.attrib.get("bounds", "")
    rid = n.attrib.get("resource-id", "")
    focused = n.attrib.get("focused", "")
    if bounds:
        m = re.findall(r"\[(\d+),(\d+)\]", bounds)
        if len(m) == 2:
            x1, y1 = int(m[0][0]), int(m[0][1])
            x2, y2 = int(m[1][0]), int(m[1][1])
            cx, cy = (x1+x2)//2, (y1+y2)//2
            nodes.append({"text": txt, "class": cls, "rid": rid, "bounds": (x1,y1,x2,y2), "center": (cx,cy), "focused": focused})

# Find EditText fields
edits = [n for n in nodes if "EditText" in n["class"]]
print(f"Found {len(edits)} EditText fields:")
for e in edits:
    print(f"  text='{e['text']}' center={e['center']} focused={e['focused']}")

# Also find buttons
buttons = [n for n in nodes if n["text"] and ("Log" in n["text"] or "Iniciar" in n["text"] or "login" in n["text"].lower())]
print(f"Found buttons: {[b['text'] for b in buttons]}")

if len(edits) >= 2:
    email_field = edits[0]
    pwd_field = edits[1]
    
    # Step 4: Tap email field and type
    print(f"Step 4: Tap email field at {email_field['center']}...")
    cx, cy = email_field["center"]
    adb(["shell", "input", "tap", str(cx), str(cy)])
    time.sleep(0.5)
    # Select all + delete
    adb(["shell", "input", "keyevent", "29", "--longpress"])  # ctrl+a
    time.sleep(0.2)
    adb(["shell", "input", "keyevent", "67"])  # delete
    time.sleep(0.3)
    # Type email
    adb(["shell", "input", "text", email.replace("@", "\\@")])
    time.sleep(0.8)
    
    # Dismiss keyboard
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(0.5)
    
    # Step 5: Tap password field and type
    print(f"Step 5: Tap password field at {pwd_field['center']}...")
    cx, cy = pwd_field["center"]
    adb(["shell", "input", "tap", str(cx), str(cy)])
    time.sleep(0.5)
    adb(["shell", "input", "keyevent", "29", "--longpress"])
    time.sleep(0.2)
    adb(["shell", "input", "keyevent", "67"])
    time.sleep(0.3)
    escaped = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    adb(["shell", "input", "text", escaped])
    time.sleep(0.8)
    
    # Dismiss keyboard
    adb(["shell", "input", "keyevent", "4"])
    time.sleep(0.5)

    # Step 6: Tap Log In button
    # Re-dump UI after typing to get current button position
    adb(["shell", "uiautomator", "dump", "/sdcard/uidump.xml"])
    adb(["pull", "/sdcard/uidump.xml", "uidump.xml"])
    tree2 = ET.parse("uidump.xml")
    for n in tree2.iter():
        txt = n.attrib.get("text", "") or n.attrib.get("content-desc", "")
        bounds = n.attrib.get("bounds", "")
        if "Log In" in txt and bounds:
            m = re.findall(r"\[(\d+),(\d+)\]", bounds)
            if len(m) == 2:
                cx = (int(m[0][0]) + int(m[1][0])) // 2
                cy = (int(m[0][1]) + int(m[1][1])) // 2
                print(f"Step 6: Tap Log In at ({cx}, {cy})...")
                adb(["shell", "input", "tap", str(cx), str(cy)])
                break
    else:
        print("Tapping fallback Log In at (640, 1851)...")
        adb(["shell", "input", "tap", "640", "1851"])
    
    time.sleep(6)
    print("Login completed!")
else:
    print(f"ERROR: Expected 2 EditText fields, found {len(edits)}")
    for n in nodes:
        if n["text"]:
            print(f"  '{n['text']}' class={n['class']} center={n['center']}")

