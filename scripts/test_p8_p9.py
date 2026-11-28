import subprocess
import time
import os

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE = "emulator-5554"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

def run_adb(args):
    cmd = [ADB, "-s", DEVICE] + args
    res = subprocess.run(cmd, capture_output=True, text=True)
    return res.stdout

def tap(x, y):
    run_adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(3.0)

def press_back():
    run_adb(["shell", "input", "keyevent", "4"])
    time.sleep(2.0)

def capture_screen(filename):
    out_path = os.path.join(ARTIFACTS_DIR, filename)
    cmd = [ADB, "-s", DEVICE, "exec-out", "screencap", "-p"]
    with open(out_path, "wb") as f:
        subprocess.run(cmd, stdout=f)
    print(f"Captured: {out_path}", flush=True)
    return out_path

def main():
    # 1. Tap Radiografía Pendiente at (498, 1798)
    print("Tapping 'Radiografía Pendiente' at (498, 1798)...", flush=True)
    tap(498, 1798)
    time.sleep(2)
    capture_screen("10_nav_radiografia_pendiente_o007.png")
    press_back()

    # Wait for dashboard to settle
    time.sleep(2)

    # 2. Tap Sin proceso clínico activo at (498, 2191)
    print("Tapping 'Sin proceso clínico activo' at (498, 2191)...", flush=True)
    tap(498, 2191)
    time.sleep(2)
    capture_screen("11_nav_sin_proceso_perfil_o022.png")
    press_back()

    print("Completed testing prueba08 and prueba09!", flush=True)

if __name__ == "__main__":
    main()
