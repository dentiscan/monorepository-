import subprocess, time, openpyxl, re

ADB = r'C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe'
wb = openpyxl.load_workbook(r'C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx', data_only=True)
pwd = None
for row in wb.active.iter_rows(values_only=True):
    if row and len(row) >= 5 and 'patient.linked.qa' in str(row[3]):
        pwd = str(row[4]).strip()
        break

def tap(x, y):
    subprocess.run([ADB, '-s', 'emulator-5554', 'shell', f'input tap {x} {y}'])
    time.sleep(0.3)

def clear_field():
    subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input keyevent 123'])
    for _ in range(60):
        subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input keyevent 67'])
    subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input keyevent 122'])
    for _ in range(60):
        subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input keyevent 112'])

# Tap Email field
tap(640, 1430)
clear_field()
subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input text patient.linked.qa\\@dentiscan.pe'])
time.sleep(0.5)

# Dismiss keyboard
subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input keyevent 111'])
time.sleep(0.5)

# Tap Password field
tap(640, 1732)
clear_field()
esc_pwd = pwd.replace('#', r'\#').replace('!', r'\!').replace('&', r'\&').replace('$', r'\$')
subprocess.run([ADB, '-s', 'emulator-5554', 'shell', f'input text {esc_pwd}'])
time.sleep(0.5)

# Dismiss keyboard
subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'input keyevent 111'])
time.sleep(0.5)

# Find and tap Log In
subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'uiautomator dump /sdcard/uidump_login_btn.xml'])
res = subprocess.run([ADB, '-s', 'emulator-5554', 'shell', 'cat /sdcard/uidump_login_btn.xml'], capture_output=True, text=True)
m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*text="Log In"', res.stdout)
if not m:
    m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"[^>]*content-desc="Log In"', res.stdout)
if m:
    x1, y1, x2, y2 = map(int, m.groups())
    cx, cy = (x1+x2)//2, (y1+y2)//2
    print(f'Tapping Log In at ({cx}, {cy})')
    tap(cx, cy)
else:
    print('Tapping fallback Log In at (640, 2094)')
    tap(640, 2094)

time.sleep(4)
print('Login submitted!')

