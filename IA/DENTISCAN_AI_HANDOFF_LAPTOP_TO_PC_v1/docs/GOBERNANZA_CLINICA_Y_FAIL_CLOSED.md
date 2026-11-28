# GOBERNANZA CLÍNICA, POLÍTICA FAIL-CLOSED Y SEGURIDAD BIOÉTICA

> **Tesis:** Aplicación móvil basada en Deep Learning para la automatización de la detección y apoyo en el diagnóstico de la severidad de lesiones cariosas en radiografías panorámicas en la ciudad de Huánuco.  
> **Normativa de Referencia:** Auditorías Independientes T17.2, T17.3.2 y T18.2.

---

## 1. PRINCIPIO FAIL-CLOSED (BLOQUEO POR DEFECTO ANTE INCERTIDUMBRE)

En ingeniería de software médico, un sistema **fail-closed** garantiza que si un componente no cuenta con verificación criptográfica, validación clínica o datos autorizados, el sistema **bloquea la función diagnóstica** en lugar de emitir predicciones no verificadas o fallbacks silenciosos.

### Aplicación en DentiScan:

1. **EfficientNet-B0 (Severidad de Caries):**
   - Aunque el checkpoint `best_efficientnet_b0_severity_exploratory.pt` existe y alcanza métricas en el dataset sintético/comunitario, dicho dataset carecía de calibración multi-odontólogo en Huánuco.
   - En consecuencia, el servicio `FailClosedSeverityService` se instancia con `severity_classification_enabled = False` y `model_status = 'MODEL_NOT_READY'`.
   - **Imposibilidad de Bypass Booleano:** Si un desarrollador intenta pasar `is_certified_production=True` o `allow_bypass=True`, el servicio detecta el intento, lo audita y mantiene el bloqueo.

2. **Supresión Obligatoria de Alertas de Cáncer en Fotografías de Pacientes:**
   - El modelo `YOLO11n-oral-disease` contiene la clase `cancer` proveniente de datasets públicos de patología oral.
   - La auditoría técnica demostró un recall de apenas **17.88%** en esa clase (82.12% de falsos negativos).
   - Entregar resultados sobre cáncer oral a un paciente desde una foto de celular violaría los principios bioéticos de no maleficencia y beneficencia.
   - **Regla Estricta:** Toda detección de `cancer` es suprimida del contrato entregado a la aplicación del paciente.

---

## 2. AUDITORÍA DE EQUIVALENCIAS U0–U7 (ONTOLOGÍA UNIVERSAL v3.0.2)

La ontología universal desarrollada en las Tareas 17.2 y 17.3.2 preserva definiciones científicas inmutables:

- **U0:** Sin lesión radiográfica identificada.
- **U1:** Esmalte externo.
- **U2:** Esmalte interno.
- **U3:** Unión esmalte-dentina (LAD - Límite Amelodentinario). Conservada como nivel propio e independiente.
- **U4:** Dentina externa.
- **U5:** Dentina media.
- **U6:** Dentina interna.
- **U7:** Proximidad o sombra radiográfica hacia la cámara pulpar (no diagnostica infección bacteriana ni pulpitis sin pruebas clínicas de vitalidad).

### Mapeos Bidireccionales:
- **ICDAS:** Códigos radiográficos RA1 a RA3 y clínicos c0 a c6.
- **Marthaler:** D0 a D4.
- **Pitts:** R0 a R4 (donde R3 abarca U4 y U5 con correspondencia bidireccional documentada).
- **ICCMS:** 0 a 3.

Toda clase desconocida se rechaza como `UNKNOWN_CLASS` y jamás sufre fallback automático a `U0` (Sano).
