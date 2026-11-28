import subprocess
import time
import os
import shutil
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"
DEVICE_ID = "emulator-5554"
SCREENSHOTS_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"
ARTIFACTS_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"

os.makedirs(SCREENSHOTS_DIR, exist_ok=True)
os.makedirs(ARTIFACTS_DIR, exist_ok=True)

STAGE_FILES = {
    "1": "01_o082_trial_expired_dark.png",
    "2": "02_o082_trial_expired_light.png",
    "3": "03_o082_subscription_expired_dark.png",
    "4": "04_o082_subscription_cancelled_dark.png",
    "5": "05_o084_renew_from_o082.png",
    "6": "06_dashboard_readonly_history.png",
}

def adb_shell(cmd):
    return subprocess.run([ADB_PATH, "-s", DEVICE_ID, "shell", cmd], capture_output=True, text=True)

def capture_screen(target_filename):
    temp_remote = "/sdcard/temp_screenshot_safe.png"
    adb_shell(f"screencap -p {temp_remote}")
    local_doc = os.path.join(SCREENSHOTS_DIR, target_filename)
    local_art = os.path.join(ARTIFACTS_DIR, target_filename)
    subprocess.run([ADB_PATH, "-s", DEVICE_ID, "pull", temp_remote, local_doc], capture_output=True)
    shutil.copyfile(local_doc, local_art)
    adb_shell(f"rm {temp_remote}")
    print(f"SUCCESS: Captured {target_filename} -> docs/screenshots & artifacts", flush=True)

def main():
    print("Launching flutter test integration_test/capture_o082_device_test.dart -d emulator-5554...", flush=True)
    proc = subprocess.Popen(
        ["flutter.bat", "test", "integration_test/capture_o082_device_test.dart", "-d", DEVICE_ID],
        cwd=r"C:\Project\Proyecto_de_tesis_TP1\frontend",
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        shell=True,
        bufsize=1,
    )

    for line in iter(proc.stdout.readline, ''):
        print(line, end='', flush=True)
        if ">>> START_STAGE_" in line:
            stage_num = line.strip().split(">>> START_STAGE_")[1]
            if stage_num in STAGE_FILES:
                filename = STAGE_FILES[stage_num]
                print(f"\n[ORCHESTRATOR] Detected stage {stage_num}! Waiting 1.5s for settle...", flush=True)
                time.sleep(1.5)
                capture_screen(filename)

    proc.wait()
    print("\nALL STAGES COMPLETED SUCCESSFULLY!")

if __name__ == "__main__":
    main()
