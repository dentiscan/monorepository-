import subprocess
import time
import openpyxl

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEV = "emulator-5554"
EXCEL = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"

def cmd(c):
    return subprocess.run([ADB, "-s", DEV] + c, capture_output=True, text=True)

def main():
    wb = openpyxl.load_workbook(EXCEL)
    sheet = wb.active
    pwd = None
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == "prueba.11.linked.qa@dentiscan.pe":
            pwd = str(row[4]).strip()
            break

    assert pwd, "Password not found in Excel"

    print("1. Tap Email field at (640, 1228)")
    cmd(["shell", "input", "tap", "640", "1228"])
    time.sleep(0.6)

    print("2. Type Email text")
    cmd(["shell", "input", "text", "prueba.11.linked.qa@dentiscan.pe"])
    time.sleep(0.6)

    print("3. Send ENTER / NEXT keyevent (66) -> Focus jumps to Password field!")
    cmd(["shell", "input", "keyevent", "66"])
    time.sleep(0.6)

    print("4. Type Password directly into the auto-focused Password field")
    escaped_pwd = pwd.replace("#", "\\#").replace("!", "\\!").replace("&", "\\&").replace("$", "\\$")
    cmd(["shell", "input", "text", escaped_pwd])
    time.sleep(0.6)

    print("5. Send ENTER / DONE keyevent (66) -> Automatically triggers _handleLogin()!")
    cmd(["shell", "input", "keyevent", "66"])
    time.sleep(4.0)
    print("Login submission sequence completed.")

if __name__ == "__main__":
    main()

