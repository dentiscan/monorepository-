# DENTISCAN — YOLO11-CARIES
## REGISTRO DE PROCEDENCIA Y TRAZABILIDAD DEL CHECKPOINT OFICIAL
### Modelo: DentiScan — YOLO11-Caries | Rol: Modelo oficial de detección de posibles lesiones cariosas
### Versión de Entrenamiento: V26.1 | Checkpoint: best.pt, época 51
### Estado de Selección: MODELO_OFICIAL_DENTISCAN | Estado de Entrega: LISTO_PARA_INTEGRACION_DENTISCAN
### Estado de Implementación: PENDIENTE_INTEGRACION_CONJUNTA

---

### 1. Ficha Técnica de la Corrida Oficial V26.1

La corrida oficial seleccionada para la integración del modelo de caries corresponde al experimento definitivo V26.1:

- **Identificador de Corrida:** `exp_caries_yolo11s_1024_definitivo_v25_1`
- **Ruta de Origen en Disco:**
  `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\YOLO11-Caries\runs\entrenamiento_200ep\exp_caries_yolo11s_1024_definitivo_v25_1`
- **Fecha de Entrenamiento:** Noviembre 2026.
- **Hardware de Ejecución:** NVIDIA GeForce RTX 4070 (12,282 MiB GDDR6X), Intel Core i9-12900F, 48 GB RAM DDR4, SSD NVMe Samsung 990 PRO.
- **Software:** Ultralytics 8.4.215, PyTorch 2.14.1+cu126, CUDA 12.6, Windows 11 Pro.

---

### 2. Configuración de Hiperparámetros (de `args.yaml`)

- **Tarea:** Detección de objetos (`task: detect`)
- **Arquitectura Base:** `yolo11s`
- **Resolución de Entrada:** $1024\times 1024$ píxeles (`imgsz: 1024`)
- **Tamaño de Lote (Batch Size):** 4
- **Optimizador:** AdamW con $\text{lr}_0 = 0.001$
- **Semilla Determinista:** 20261107
- **Clase Única:** Activada (`single_cls: true`)
- **Paciencia de Early Stopping:** 30 épocas
- **Épocas Planificadas:** 200
- **Épocas Ejecutadas:** 81 (detenido automáticamente en la época 81 al cumplirse 30 épocas sin mejora sobre la época 51)

---

### 3. Checkpoints Oficiales y Verificación Criptográfica

| Checkpoint | Rol en el Proyecto | Época | Tamaño Exacto (Bytes) | Hash Criptográfico SHA-256 |
| :--- | :--- | :---: | :---: | :--- |
| **`best.pt`** | **Modelo Seleccionado para Entrega e Integración** | **51** | **19,263,194** | `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af` |
| **`last.pt`** | Checkpoint de Parada Temprana (Histórico) | 81 | 19,263,194 | `1d32dab6c3513d8ef211b3e30fefe36f334ad73bbc272a30dbe15cd51b56114f` |

Ambos archivos fueron verificados byte a byte contra el sistema de archivos del PC. Para el paquete de inferencia de la aplicación se incluye exclusivamente la copia de `best.pt`.

---

### 4. Mapeo de Clases

- **Etiqueta en `data_absoluto.yaml`:** `['caries']`
- **Etiqueta Interna en Pesos `best.pt`:** `{0: 'item'}` (derivado de la flag `single_cls: true` de Ultralytics)
- **Interpretación del Proyecto:** Posible lesión cariosa
- **Etiqueta en Contrato de Aplicación:** `suspected_caries`
