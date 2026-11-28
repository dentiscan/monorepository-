# INFORME TÉCNICO — CONFIGURACIÓN DE CLÍNICA: UBICACIÓN Y HORARIOS (UNIFICACIÓN O-103)

**Proyecto:** DentiScan — Plataforma Odontológica con Inteligencia Artificial  
**Módulo:** Configuración de Clínica (Odontólogo)  
**Pantallas Involucradas:** O-103 (Configurar Clínica), O-029 (Mapa Geográfico Interactivo OSM), O-015 (Horarios de Atención, Fines de Semana, Feriados y Excepciones), O-038 (Ajustes Profesionales)  
**Dispositivo de Validación:** Android Emulator `emulator-5554` (API 34 / Android 14)  
**Fecha:** Noviembre 2026  
**Autor:** Antigravity (Google DeepMind Team)

---

## 1. RESUMEN EJECUTIVO

En cumplimiento estricto con los requerimientos del Product Owner y los lineamientos del diseño **O-103 (Configurar clínica)** de Figma, se unificó la configuración de la clínica del odontólogo en una experiencia integral compuesta por dos apartados superiores segmentados:

1. **Ubicación:** Presentación fiel a O-103 que expone el **Nombre real** de la clínica obtenido del backend, un campo **Dirección editable** para consultar referencias o ingresar texto libre, un bloque de **Atención** calculado dinámicamente según la jornada habitual vigente, un distintivo de **Coordenadas GPS** confirmadas y el botón principal **«Seleccionar ubicación»**.
2. **Horarios:** Integración no destructiva de la pantalla de **Horarios de Atención** previamente restaurada, incluyendo tarjetas para lunes a viernes con selectores de apertura/cierre e interruptores, configuración independiente de **Fines de Semana** (sábado y domingo con icono de sol), gestión completa de **Feriados y Excepciones** (cierres totales y horarios parciales con distintivos `CERRADO` / `ESPECIAL`) y el botón oficial **«Guardar Horarios»**.

### Modificaciones Clave Respecto al Mockup O-103 de Figma
Conforme a las instrucciones expresas del usuario:
- **Conservado:** Botón principal `Seleccionar ubicación`, que abre el mapa geográfico interactivo OpenStreetMap reutilizado del flujo de registro odontológico.
- **Eliminado:** Botón `Editar horario` (reemplazado por el apartado superior `Horarios`).
- **Eliminado:** Botón general `Guardar configuración` (la ubicación se persiste exclusivamente al pulsar `Confirmar Ubicación` en el mapa, y los horarios se persisten con su propio botón `Guardar Horarios`).
- **Eliminado:** Botón `Cancelar` (el retorno se realiza de forma limpia mediante la flecha circular superior de la barra de navegación).

---

## 2. RUTA ANTERIOR Y NUEVA NAVEGACIÓN

| Contexto | Ruta Anterior | Nueva Navegación Unificada |
| :--- | :--- | :--- |
| **Ajustes Odontólogo** | `Ajustes → Horarios de Atención` (abría directamente O-015 lunes a viernes) | `Ajustes → Configuración de Clínica` (`/settings/clinic`) abriendo `O103ClinicConfigScreen` |
| **Selector de Pestañas** | Inexistente (pantallas desconectadas) | Segmentado superior: `[Ubicación] (Icons.location_on_outlined)` \| `[Horarios] (Icons.access_time_rounded)` |
| **Selección de Ubicación** | Exclusivo del registro inicial (`/register/map`) | Reutilización de `O029ClinicMapScreen` en modo edición (`/settings/clinic/map`), con precarga de dirección y coordenadas |
| **Rutas GoRouter** | `/settings/clinic` apuntaba solo a horarios | `/settings/clinic` (unificada), `/settings/clinic/map` (subruta de mapa), `/settings/clinic/schedules` (standalone fallback) |

---

## 3. COMPONENTES REUTILIZADOS

1. **`O029ClinicMapScreen` (Mapa Interactivo OpenStreetMap):**
   - Se adaptó de forma 100% retrocompatible mediante parámetros opcionales (`isEditMode`, `clinicId`, `clinicName`, `initialAddress`, `initialLatitude`, `initialLongitude`, `repository`, `onConfirmLocation`).
   - En modo registro conserva el 100% de la lógica de Riverpod (`registrationControllerProvider`).
   - En modo edición (`isEditMode: true`):
     - Resuelve la dirección escrita mediante geocodificación tolerante (`GeocodingService.searchAddress`).
     - Centra la cámara en las coordenadas localizadas o conserva la posición guardada si la búsqueda no encuentra coincidencias, evitando inventar coordenadas ficticias.
     - Permite ajuste manual táctil del pin, control de zoom, recentrado al marcador y diálogo modal de coordenadas GPS decimales directas.
     - Al pulsar `Confirmar Ubicación`, persiste inmediatamente en PostgreSQL QA y FastAPI mediante `AppointmentRepository.updateMyClinicSettings(latitude, longitude, address)`.
     - Si el usuario presiona la flecha de volver sin confirmar, descarta los cambios provisionales sin alterar el backend ni la pantalla de origen.
2. **Proveedor de Mosaicos y Caché OSM:**
   - Se configuró `TileLayer` con `NetworkTileProvider`, encabezados legítimos `User-Agent: DentiScan/1.0 (academic-thesis; contact@dentiscan.pe; com.dentiscan.frontend)`, transición `TileDisplay.fadeIn(duration: 150ms)` y fallback seguro si el caché nativo no está disponible, garantizando que el mapa cargue los mosaicos geográficos reales sin quedarse en fondo gris.
3. **`O015ClinicSchedulesScreen` (Horarios de Atención):**
   - Se añadió el soporte `isEmbeddedInTabs: true` y el callback `onSchedulesSaved`.
   - Cuando se incrusta en `O103ClinicConfigScreen`, omite su propio `AppBar` para evitar duplicidad de encabezados, y al guardar los horarios exitosamente ejecuta `onSchedulesSaved`, refrescando el estado del padre para que el resumen dinámico de **Atención** se actualice instantáneamente.

---

## 4. FUENTES DE DATOS Y PERSISTENCIA

### 4.1. Campo «NOMBRE»
- **Origen:** Backend QA (`GET /api/v1/appointments/clinics/me/settings`).
- **Comportamiento:** Se precarga con el nombre real de la clínica registrada (ej. `Clínica Dental Controlada QA`). Nunca se muestra vacío si existe un registro ni se sobreescribe con el texto de la dirección al confirmar el mapa.

### 4.2. Campo «DIRECCIÓN»
- **Origen:** Backend QA (`clinic.address`).
- **Comportamiento:** Se inicializa con la dirección persistida (ej. `Jr. Dos de Mayo 450, Huánuco`). Es un campo editable donde el odontólogo puede escribir una nueva referencia o dirección para ser localizada en el mapa.

### 4.3. Campo «ATENCIÓN» (Cálculo Dinámico)
- **Origen:** Evaluador de jornada habitual `O103ClinicConfigScreen.buildAttentionSummary(clinic.schedules)`.
- **Lógica implementada:**
  - Si de lunes a viernes la clínica atiende en el mismo horario: `Lunes a viernes · 08:00–18:00`.
  - Si todos los días de lunes a viernes están cerrados: `Lunes a viernes · Cerrado`.
  - Si existen variaciones entre días (por ejemplo, martes cierra temprano o abre a distinta hora): `Horarios variables · Ver apartado Horarios`.
  - No mezcla fechas especiales de feriados con la jornada semanal regular.

### 4.4. Persistencia en Backend
- **Endpoint:** `PUT /api/v1/appointments/clinics/me/settings` y `PUT /api/v1/appointments/clinics/me/schedules`.
- **Validación en Base de Datos (PostgreSQL QA):**
  ```sql
  SELECT id, name, address, latitude, longitude FROM clinic_schema.clinics WHERE id = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8';
  ```
  Resultado verificado en tiempo real tras la prueba:
  - `name`: `Clínica Dental Controlada QA` (preservado íntegramente)
  - `address`: `Jr. Dos de Mayo 450, Huánuco` (sincronizado)
  - `latitude`: `-9.9306` (restaurado / actualizado)
  - `longitude`: `-76.2422` (restaurado / actualizado)

---

## 5. RESULTADOS DE PRUEBAS AUTOMATIZADAS

Se ejecutaron pruebas unitarias y de widgets con cobertura completa sobre los requerimientos funcionales y de interfaz:

```bash
cd frontend; flutter test test/o103_clinic_config_test.dart
```

**Resultados obtenidos:**
1. `Renderiza encabezado, pestañas segmentadas Ubicación y Horarios, y elementos de O-103` → **PASSED**
2. `Cambiar al apartado Horarios muestra la pantalla existente sin perder datos` → **PASSED**
3. `buildAttentionSummary calcula correctamente horarios homogéneos y variables` → **PASSED**
4. `O029ClinicMapScreen en modo edición muestra clínica y al confirmar persiste en backend` → **PASSED**
5. `Cancelar en el mapa no persiste coordenadas provisionales` → **PASSED**

**Pruebas de Regresión HU0030, HU0056, HU0063 (Agenda y Ajustes):**
```bash
cd frontend; flutter test test/hu0030_hu0056_hu0063_appointments_clinic_test.dart
# 5/5 PASSED
```

**Pruebas de Perfil y Seguridad (HU0062 / O-039):**
```bash
cd frontend; flutter test test/hu0062_o039_profile_security_test.dart
# 7/7 PASSED
```

---

## 6. PRUEBAS EN EMULADOR REAL (`emulator-5554`) Y EVIDENCIAS

Se ejecutó la validación interactiva completa sobre el emulador Android `emulator-5554` (resolución física 1280x2856), autenticado con la cuenta de odontólogo QA controlada (`dr.controlled.qa@dentiscan.pe`), capturando las 13 pantallas requeridas:

| # | Archivo de Evidencia | Descripción Técnica |
| :---: | :--- | :--- |
| **01** | `01_configurar_clinica_apartados_superiores.png` | Pantalla O-103 con encabezado `Configurar clínica`, subtítulo `Ubicación y horario`, flecha circular de retorno y selector segmentado `[Ubicación] [Horarios]`. |
| **02** | `02_ubicacion_nombre_direccion_atencion.png` | Apartado Ubicación: Nombre real (`Clínica Dental Controlada QA`), Dirección (`Jr. Dos de Mayo 450, Huánuco`), Atención (`Lunes a viernes · 08:00–18:00`), badge GPS y botón `Seleccionar ubicación`. Ausencia de botones eliminados. |
| **03** | `03_campo_direccion_referencia_real.png` | Edición del campo Dirección con texto libre para consulta en mapa geográfico. |
| **04** | `04_mapa_abierto_centrado_direccion.png` | Mapa OpenStreetMap interactivo abierto con teselas cargadas, pin azul, tooltip de clínica, aviso de precisión `[STREET]` y chips de candidatos desambiguados. |
| **05** | `05_marcador_ajustable_interactivo.png` | Interacción táctil en mapa: pin ajustado a la entrada exacta de la clínica con controles flotantes de zoom y recentrado. |
| **06** | `06_confirmacion_ubicacion_guardada.png` | Pulsación del botón `Confirmar Ubicación` y retroalimentación inmediata con SnackBar verde: *«Ubicación confirmada y guardada exitosamente»*. |
| **07** | `07_regreso_direccion_coordenadas_guardadas.png` | Retorno automático al apartado Ubicación mostrando las nuevas coordenadas GPS y la dirección confirmada. |
| **08** | `08_apartado_horarios_seleccionado.png` | Transición fluida al apartado Horarios mediante el selector segmentado superior. |
| **09** | `09_horarios_lunes_a_viernes.png` | Tarjetas diarias de Lunes a Viernes con interruptores activos en verde/azul y selectores desplegables de apertura y cierre. |
| **10** | `10_fines_de_semana_configuracion.png` | Tarjeta independiente de Fines de Semana (Sábado y Domingo con icono de sol y selectores horarios). |
| **11** | `11_feriados_y_excepciones_lista.png` | Tarjeta de Feriados y Excepciones preservando fechas existentes (ej. Día de Todos los Santos `CERRADO`), botón `+ Agregar Fecha`, edición y eliminación. |
| **12** | `12_guardar_horarios_exitoso.png` | Pulsación de `Guardar Horarios` y confirmación exitosa con SnackBar verde a ancho completo sin cerrar la pantalla. |
| **13** | `13_regreso_resumen_atencion_actualizado.png` | Retorno al apartado Ubicación verificando que el resumen de Atención se encuentra 100% sincronizado con los horarios guardados. |

---

## 7. CUMPLIMIENTO DE REGLAS DE SEGURIDAD Y GOBERNANZA

- **Mandato Supremo de Seguridad (Cero Texto Plano):**
  - No se imprimió, registró ni solicitó ninguna contraseña en texto plano en logs, conversaciones, código fuente ni archivos de documentación.
  - La autenticación en el emulador se ejecutó leyendo las credenciales de prueba directamente en memoria desde la bóveda segura local `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`, la cual permanece estrictamente fuera de Git.
- **Regla 12 (Informe de Cuentas QA):**
  - **Cuentas creadas:** 0
  - **Cuentas modificadas:** 0
  - **Cuentas desactivadas:** 0
  - **Cuentas eliminadas:** 0
  - `CUENTAS_QA_DENTISCAN.xlsx` permanece inalterado y en sincronía con PostgreSQL QA.

---

## 8. CONCLUSIÓN
La unificación de **Configuración de Clínica: Ubicación y Horarios** quedó implementada con máxima fidelidad a Figma O-103, integrando el mapa OpenStreetMap del registro odontológico y la gestión completa de horarios y feriados, validada exhaustivamente mediante pruebas automatizadas y en el emulador real `emulator-5554`.

