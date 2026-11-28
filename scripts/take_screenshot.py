import subprocess
import os

ADB = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"

def capture(device, name):
    target = os.path.join(r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d", name)
    subprocess.run([ADB, "-s", device, "shell", "screencap", "-p", "/data/local/tmp/screen.png"], check=True)
    subprocess.run([ADB, "-s", device, "pull", "/data/local/tmp/screen.png", target], check=True)
    print(f"Captured {target}")

if __name__ == "__main__":
    import sys
    name = sys.argv[1] if len(sys.argv) > 1 else "screen.png"
    dev = sys.argv[2] if len(sys.argv) > 2 else "emulator-5554"
    capture(dev, name)

