import subprocess, os, re

adb_path = os.path.expandvars(r'%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe')
subprocess.run([adb_path, '-s', 'emulator-5554', 'shell', 'uiautomator', 'dump', '/sdcard/dump.xml'])
subprocess.run([adb_path, '-s', 'emulator-5554', 'pull', '/sdcard/dump.xml', 'dump.xml'])
with open('dump.xml', 'r', encoding='utf-8') as f:
    text = f.read()

for m in re.findall(r'content-desc="([^"]*)"[^>]*bounds="([^"]*)"', text):
    if m[0]:
        print(f'DESC: {m[0]} -> {m[1]}')
for m in re.findall(r'text="([^"]*)"[^>]*bounds="([^"]*)"', text):
    if m[0]:
        print(f'TEXT: {m[0]} -> {m[1]}')
