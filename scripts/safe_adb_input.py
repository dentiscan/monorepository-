import os
import subprocess
import sys

ADB_PATH = r"C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe"

def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "password"
    if mode == "password":
        text = os.environ.get("DENTISCAN_TEST_PWD")
        if not text:
            print("[SECURE ADB INPUT ERROR] La variable de entorno DENTISCAN_TEST_PWD es obligatoria.", file=sys.stderr)
            sys.exit(1)
    elif mode == "email":
        text = os.environ.get("DENTISCAN_TEST_EMAIL", "dr.audit.po@dentiscan.pe")
    else:
        text = sys.argv[2] if len(sys.argv) > 2 else ""

    # Escape special characters for ADB shell input command
    escaped_text = text.replace('\\', '\\\\').replace('&', '\\&').replace('#', '\\#').replace(';', '\\;')
    result = subprocess.run(
        [ADB_PATH, "shell", "input", "text", escaped_text],
        capture_output=True
    )
    if result.returncode == 0:
        print(f"[SECURE ADB INPUT] Value injected successfully for {mode}")
    else:
        print(f"[SECURE ADB INPUT ERROR] {result.stderr.decode('utf-8', errors='ignore')}", file=sys.stderr)

if __name__ == "__main__":
    main()
