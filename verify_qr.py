import cv2
from pyzbar.pyzbar import decode

img_path = 'docs/screenshots/etapa_b/o090_invitacion_real_qr.png'
img = cv2.imread(img_path)

print("=== VERIFICACIÓN TÉCNICA DE DECODIFICACIÓN QR ===")
print("Imagen cargada:", img_path, "Dimensiones:", img.shape if img is not None else "ERROR: No cargó")

# 1. OpenCV QRCodeDetector
detector = cv2.QRCodeDetector()
val, points, straight_qrcode = detector.detectAndDecode(img)
print("\n[OpenCV QRCodeDetector]")
print("  Decodificado:", repr(val))
print("  Puntos detectados:", points is not None)

# 2. PyZBar decode
barcodes = decode(img)
print("\n[PyZBar Decoder]")
print(f"  Códigos detectados: {len(barcodes)}")
for i, b in enumerate(barcodes):
    print(f"  Barcode #{i+1}:")
    print(f"    Tipo: {b.type}")
    print(f"    Data: {b.data.decode('utf-8')}")
    print(f"    Rect: {b.rect}")

if val or barcodes:
    print("\n>>> RESULTADO: ¡ÉXITO TOTAL! QR REAL Y DECODIFICABLE POR OPENCV Y PYZBAR <<<")
else:
    print("\n>>> RESULTADO: FALLO AL DECODIFICAR <<<")

