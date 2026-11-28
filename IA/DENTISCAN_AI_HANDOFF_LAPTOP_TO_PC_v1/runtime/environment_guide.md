# GUÍA DE CONFIGURACIÓN DEL ENTORNO DE EJECUCIÓN (RUNTIME) - PC DESTINO

> **Destino:** PC Oficial (`C:\Project\Proyecto_de_tesis_TP1`)  
> **Sistema Operativo:** Windows 10 / 11 (64-bit)  
> **Python Recomendado:** 3.11.x o 3.12.x (compatible también con 3.10 y 3.14)

---

## 1. INSTALACIÓN DE DEPENDENCIAS EN WINDOWS

### Opción A — Con GPU NVIDIA (Recomendado si la PC tiene GeForce RTX / GTX)

1. **Verificar controlador NVIDIA:**
   ```powershell
   nvidia-smi
   ```

2. **Crear y activar entorno virtual:**
   ```powershell
   python -m venv .venv_dentiscan_ai
   .\.venv_dentiscan_ai\Scripts\Activate.ps1
   ```

3. **Instalar PyTorch con aceleración CUDA (CUDA 12.4 / 12.8):**
   ```powershell
   pip install torch torchvision --index-url https://download.pytorch.org/whl/cu124
   ```

4. **Instalar librerías de inferencia DentiScan:**
   ```powershell
   pip install -r runtime\requirements.txt
   ```

---

### Opción B — Modo CPU Fallback (Si la PC no tiene GPU dedicada)

Todos los 10 modelos de DentiScan fueron diseñados para soportar inferencia sobre CPU sin ninguna modificación en el código.

1. **Crear y activar entorno virtual:**
   ```powershell
   python -m venv .venv_dentiscan_ai
   .\.venv_dentiscan_ai\Scripts\Activate.ps1
   ```

2. **Instalar PyTorch optimizado para CPU:**
   ```powershell
   pip install torch torchvision --index-url https://download.pytorch.org/whl/cpu
   ```

3. **Instalar el resto de dependencias:**
   ```powershell
   pip install -r runtime\requirements.txt
   ```

---

## 2. LATENCIAS ESTIMADAS SEGÚN HARDWARE

| Pipeline | Hardware | Latencia Estimada por Imagen |
| :--- | :--- | :--- |
| **Panorámica (Dentist)** | NVIDIA RTX (GPU) | ~300 ms – 850 ms |
| **Panorámica (Dentist)** | Intel Core i7 / AMD Ryzen (CPU) | ~1.5 s – 3.2 s |
| **Intraoral (Patient)** | NVIDIA RTX (GPU) | ~70 ms – 180 ms |
| **Intraoral (Patient)** | Intel Core i7 / AMD Ryzen (CPU) | ~400 ms – 900 ms |

---

## 3. VERIFICACIÓN INMEDIATA POST-INSTALACIÓN

Ejecutar el script de verificación integral incluido en el paquete:

```powershell
python scripts\verify_pc_installation.py
```

Este script comprobará:
- Hashes SHA-256 de los 10 checkpoints.
- Carga de los 10 modelos en memoria.
- Disponibilidad de aceleración GPU (o confirmación de modo CPU fallback).
- Inferencia de prueba de calentamiento sobre tensores sintéticos.
- Validación de contratos JSON de paciente y odontólogo.
