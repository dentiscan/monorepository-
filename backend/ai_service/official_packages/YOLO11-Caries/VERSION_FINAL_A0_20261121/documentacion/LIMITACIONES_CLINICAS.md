# DENTISCAN — YOLO11-CARIES
## DECLARACIÓN FORMAL DE LIMITACIONES CLÍNICAS Y EVIDENCIA TÉCNICA OFICIAL
### Modelo: DentiScan — YOLO11-Caries | Rol: Modelo oficial de detección de posibles lesiones cariosas
### Versión de Entrenamiento: V26.1 | Checkpoint: best.pt, época 51
### Estado de Selección: MODELO_OFICIAL_DENTISCAN | Estado de Entrega: LISTO_PARA_INTEGRACION_DENTISCAN
### Estado de Implementación: PENDIENTE_INTEGRACION_CONJUNTA

> [!CAUTION]
> **MODELO OFICIAL PARA APLICACIÓN DE TESIS DENTISCAN — GOBERNANZA CLÍNICA Y ALCANCE:**
> YOLO11-Caries es el MODELO OFICIAL seleccionado para la detección de posibles lesiones cariosas dentro de DentiScan, aplicación de tesis de grado.
> 1. **TEST_NO_DISPONIBLE:** La partición de prueba independiente no está disponible en este entorno local. La ausencia de Test independiente no altera el hecho de que este es el modelo oficial seleccionado para nuestra aplicación de tesis.
> 2. **Validación Independiente Pendiente:** El modelo se encuentra formalmente pendiente de validación multicéntrica independiente.
> 3. **Supervisión Obligatoria del Odontólogo:** Toda detección debe ser validada e interpretada por un odontólogo titulado.
> 4. **No Autorizado para Diagnóstico Clínico Autónomo:** No está concebido como dispositivo autónomo de diagnóstico patológico ni reemplazo del profesional.

---

### 1. Limitaciones Metodológicas de los Datos de Entrenamiento

#### 1.1. Estado de la Partición Test (`TEST_NO_DISPONIBLE`)
- El modelo fue evaluado internamente durante el entrenamiento sobre la partición de Validación oficial de desarrollo (1,318 imágenes).
- **TEST_NO_DISPONIBLE:** La partición de evaluación Test independiente no está disponible en este entorno local. La ausencia de Test independiente no altera el hecho de que este es el modelo oficial seleccionado para nuestra aplicación de tesis.
- Validación independiente pendiente de ejecución previa a cualquier consideración de despliegue clínico real.

#### 1.2. Trazabilidad de Sujetos (`PACIENTE_ID_NO_TRAZABLE_ORIGEN`)
- En el dataset de origen transferido a esta estación PC, las radiografías fueron anonimizadas mediante identificadores de imagen sin metadatos de historia clínica ni identificación única de paciente.
- No es posible certificar de forma matemática que múltiples estudios tomados a un mismo paciente en diferentes momentos no estén distribuidos simultáneamente entre Train (10,537) y Val (1,318).

---

### 2. Limitaciones de Alcance Diagnóstico y Modalidad de Imagen

1. **Modalidad Radiográfica Exclusiva (Panorámica / Ortopantomografía):**
   - El entrenamiento se realizó sobre radiografías panorámicas completas.
   - **No está certificado para radiografías periapicales ni aletas de mordida (bitewing).** Las radiografías periapicales presentan magnificaciones, ángulos de incidencia y resoluciones locales significativamente distintas que pueden provocar tasas elevadas de falsos positivos o falsos negativos.
2. **Incapacidad de Determinar Profundidad de Lesión (Esmalte vs. Dentina vs. Pulpa):**
   - El detector produce cajas $2D$ sobre proyecciones radiográficas sumatorias. No realiza tomografía volumétrica ni mide espesor de esmalte residual.
   - No debe inferirse cercanía pulpar basándose únicamente en la caja generada.
3. **Caries Oclusales e Incipientes:**
   - La literatura odontológica establece que la radiografía panorámica presenta baja sensibilidad para la detección de caries oclusales en estadio inicial (ICDAS 1 y 2) debido a la superposición cuspídea. El modelo refleja esta limitación inherente a la modalidad diagnóstica.
4. **Artefactos Radiográficos y Restauraciones Metálicas:**
   - Presencia de coronas metálicas, amalgamas o bandas ortodónticas generan destellos (*streaking*) y zonas de sombra radiolúcida que pueden confundir al detector algorítmico.

---

### 3. Protocolo de Uso y Gobernanza Clínica

- **Rol de Soporte:** El sistema debe operar exclusivamente como una segunda mirada algorítmica (*second reader*) o filtro de alerta preliminar.
- **Validación Humana Obligatoria:** Ningún informe clínico, presupuesto ni procedimiento odontológico puede ser emitido o iniciado sin la confirmación presencial directa del odontólogo mediante inspección visual, sondaje con instrumental adecuado y correlación con la historia clínica del paciente.
