# Informe Técnico — Corrección de Navegación `/radiographs/upload` en Dashboard O-005 (DentiScan)

## 1. Resumen Ejecutivo

Al pulsar **+ Subir Radiografía Panorámica** desde el dashboard profesional **O-005** (`O005ClinicDashboardScreen`), la aplicación arrojaba `Page Not Found` / `GoException: no routes for location: /radiographs/upload`.

La causa raíz verificada en código fue que [o005_clinic_dashboard_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart) invocaba `context.push('/radiographs/upload')`, mientras que [app_router.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart) solo tenía registradas las rutas `/patients/:id/radiographs` y `/patients/:id/radiographs/new`, omitiendo la ruta `/radiographs/upload`.

Se corrigió el enrutamiento en `GoRouter` reutilizando la pantalla existente `O030UploadRadiographScreen` (`O-007 · Subir Radiografía`, alineada al nodo Figma `1984:73966`) sin duplicar vistas ni alterar modelos de IA ni lógica de pagos/suscripciones, reforzando además la protección de membresía vencida / solo lectura ante navegación por botón o acceso directo por URL.

---

## 2. Causa Raíz Exacta

1. **Botón en Dashboard O-005:** En [o005_clinic_dashboard_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart), el botón flotante `+ Subir Radiografía Panorámica` llamaba a `context.push('/radiographs/upload')`.
2. **Ausencia de ruta en GoRouter:** En [app_router.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart), aunque `o030_upload_radiograph_screen.dart` ya estaba importado, solo existían las rutas `/patients/:id/radiographs` (`O031RadiographsGalleryScreen`) y `/patients/:id/radiographs/new` (`O030UploadRadiographScreen`), sin definición para `/radiographs/upload`.
3. **Riesgos secundarios detectados en auditoría:**
   - El acceso directo por URL a `/patients/:id/radiographs/new` o por tarjeta `XRAY_PENDING` en O-005 y botón `Subir Placa` en O-031 no bloqueaba en ruta/pantalla de entrada si el usuario tenía membresía vencida (`isExpired`), dependiendo únicamente de la validación tardía al pulsar *Analizar con Inteligencia Artificial*.
   - Al navegar desde O-031 (`Subir Placa`) hacia `/patients/:id/radiographs/new`, no se reenviaba el `patientName` opcional en `extra`.

---

## 3. Cambios Implementados

### 3.1. Enrutamiento y Guardia de Membresía en `app_router.dart`
Archivo: [app_router.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart)
- Registro de la ruta:
  - `GoRoute(path: '/radiographs/upload', name: 'radiographs_upload', redirect: _guardRadiographUploadRoute, ...)`
- Preservación y unificación con rutas existentes de paciente:
  - `/patients/:id/radiographs` (`O031RadiographsGalleryScreen`) con lectura de `patientName` opcional desde `extra` / query params.
  - `/patients/:id/radiographs/new` (`O030UploadRadiographScreen`) con `redirect: _guardRadiographUploadRoute` y reenvío de `patientId` y `patientName`.
- Funciones auxiliares compartidas:
  - `_guardRadiographUploadRoute`: consulta `ProviderScope.containerOf(context, listen: false).read(subscriptionControllerProvider).isExpired` y redirige a `/subscription/expired` (`O082MembershipExpiredScreen`) cuando la membresía está vencida.
  - `_extractOptionalRouteField` y `_buildUploadRadiographRoute`: resuelven de forma uniforme `patient_id`/`patientId` y `patient_name`/`patientName` (desde parámetro de ruta, `extra` o query string) hacia `O030UploadRadiographScreen`.

### 3.2. Dashboard Profesional O-005 (`o005_clinic_dashboard_screen.dart`)
Archivo: [o005_clinic_dashboard_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart)
- Extracción del helper `_isUploadBlockedByExpiredMembership()` para mostrar `showMembershipRestrictionDialog` cuando `subState.isExpired` es verdadero.
- Aplicación del helper tanto en el botón `+ Subir Radiografía Panorámica` (etiquetado con `Key('dashboard_upload_panoramic_btn')`) como en el caso `XRAY_PENDING` dentro de `_handleStageTap`.

### 3.3. Pantalla de Subida de Radiografías (`o030_upload_radiograph_screen.dart`)
Archivo: [o030_upload_radiograph_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart)
- En `build(BuildContext context)`, observación de `subscriptionControllerProvider`: si `subState.isExpired` es verdadero, renderiza `O082MembershipExpiredScreen(initialData: subState.data)` para impedir la carga o inferencia ante cualquier apertura directa (incluso vía `MaterialPageRoute`).
- Implementación de `didUpdateWidget` para sincronizar `_currentPatientId` y `_currentPatientName` si cambian los argumentos del widget.
- Conservación intacta del diseño O-007 (Figma `1984:73966`), validaciones `O-093`, `O-056`, `O-057`, protección PHI `O-053` / `O-135` y análisis IA en segundo plano.

### 3.4. Galería Radiográfica (`o031_radiographs_gallery_screen.dart`)
Archivo: [o031_radiographs_gallery_screen.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart)
- Preservación de la consulta histórica en modo lectura.
- En el botón `Subir Placa`, verificación preventiva segura de `subscriptionControllerProvider.isExpired` con `MembershipGuard.canPerform` cuando existe `ProviderScope` activo y envío opcional de `extra: {'patient_name': widget.patientName}` hacia `/patients/${widget.patientId}/radiographs/new`.

### 3.5. Batería de Pruebas de Regresión
Archivo creado: [radiograph_upload_route_navigation_test.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/test/radiograph_upload_route_navigation_test.dart)

---

## 4. Contrastado con Figma y Puntos de Entrada

- **Referencia Figma (solo lectura):** Nodo `1984:73966` (`O-007 · Subir Radiografía 10` en archivo `mmLaP2T5yfYsRBc6Z6oshL`), compuesto por tarjeta de paciente asociado con acción `Cambiar`, zona de carga DICOM/JPG (máximo 20 MB) y CTA único `Analizar con Inteligencia Artificial`. La pantalla abierta por `/radiographs/upload` coincide estructuralmente con el diseño sin modificaciones visuales ni pantallas duplicadas.
- **Puntos de entrada auditados:**
  1. Dashboard O-005 FAB `+ Subir Radiografía Panorámica` -> `/radiographs/upload` -> `O030UploadRadiographScreen` sin paciente preseleccionado (`O-123`/`Elegir`), protegido si `isExpired`.
  2. Dashboard O-005 tarjeta `XRAY_PENDING` -> `O030UploadRadiographScreen` con `patientId` y `patientName`, protegido si `isExpired`.
  3. Perfil Clínico O-022 / Resumen O-122 -> `/patients/:id/radiographs` (`O-031`) -> `Subir Placa` -> `/patients/:id/radiographs/new` -> `O030UploadRadiographScreen`, con consulta histórica permitida y subida bloqueada si `isExpired`.
  4. Acceso directo por ruta `/radiographs/upload` o `/patients/:id/radiographs/new` con membresía vencida -> redirección a `/subscription/expired` (`O-082`) y acceso a `O-084`.

---

## 5. Pruebas Ejecutadas Tras la Última Edición

### 5.1. Análisis Estático y Tests Verificados Después del Último Cambio
1. **Análisis estático (`flutter analyze`):**
   - Archivos analizados: `app_router.dart`, `o005_clinic_dashboard_screen.dart`, `o030_upload_radiograph_screen.dart`, `o031_radiographs_gallery_screen.dart`, `radiograph_upload_route_navigation_test.dart`.
   - Resultado: **No issues found!** (`0` errores/advertencias).
2. **Suite nueva de enrutamiento y guardias ([radiograph_upload_route_navigation_test.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/test/radiograph_upload_route_navigation_test.dart)):**
   - Resultado: **15/15 aprobados** (`All tests passed!`), verificando:
     - Resolución de `/radiographs/upload` en `appRouter` sin `GoException` ni `Page Not Found`.
     - Apertura desde FAB de O-005 con membresía activa (`ACTIVE`) y prueba vigente (`TRIAL`).
     - Apertura desde caso `XRAY_PENDING` preservando `patientId` y `patientName`.
     - Apertura sin `patientId` permitiendo asociar paciente (`Elegir` / `O-123`), con parámetros en `extra`, y mediante `/patients/:id/radiographs/new`.
     - Retorno atrás desde O-007 hacia O-005 (`o030_back_btn`).
     - Bloqueo por membresía vencida en O-005 FAB, O-005 `XRAY_PENDING`, rutas directas `/radiographs/upload` y `/patients/:id/radiographs/new` (redirección a `O-082` con enlace a `O-084`), montaje directo de `O-030` y botón `Subir Placa` de `O-031` (manteniendo consulta histórica).
     - Integridad de validaciones `O-093`, `O-056`, `O-057` y modal `O-053`.
3. **Suites de membresía vencida (`o082_membership_expired_test.dart` + `membership_expired_error_handling_test.dart`):**
   - Resultado: **15/15 aprobados** (`All tests passed!`).
4. **Suite de verificación Figma O-007 (`o007_figma_flow_verification_test.dart`):**
   - Resultado: **15/16 aprobados, 1 fallo preexistente** en `Caso 16: Continuar al análisis navega a O-058 y completa hacia O-006` (el test heredado espera navegación síncrona directa a `O058ProcessingRadiographScreen`, mientras el flujo actual inicia análisis asíncrono en segundo plano desde `O-053` y retorna al Dashboard).

### 5.2. Nota sobre Suites Heredadas Observadas Durante la Revisión Previa
- En corridas exploratorias sobre suites heredadas del repositorio se observaron fallos preexistentes no atribuibles a esta corrección de rutas: `hu0007_hu0014_hu0044_hu0027_radiographs_test.dart` (2/2 pruebas de `O-031` pasaron; las 3 de `O-030` esperan etiquetas previas a la refactorización Figma O-007), `o005_o016_reproducible_flow_test.dart` (`IT-O005-03` con 2 coincidencias del texto `'1'`), y diferencias previas de UI/texto en `o016_o017_o122_navigation_filters_test.dart`, `o022_o032_o033_o034_o035_clinical_flow_test.dart` y `panoramic_ai_viewer_dentist_flow_test.dart` (58/70 aprobados).

---

## 6. Verificación Real en Emulador Android (`emulator-5554`)

- **Entorno verificado:**
  - Gateway QA en `http://localhost:8005/health` (`HTTP 200`, `healthy`, PostgreSQL QA conectado).
  - APK compilado con `flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8005` e instalado únicamente en `emulator-5554` (sin intervenir el dispositivo físico `c7cf2194`).
  - Cuenta profesional QA consultada en vivo mediante `GET /api/v1/subscriptions/status`: `dr.controlled.qa@dentiscan.pe` (`status: ACTIVE`, `plan_code: PRO_MONTHLY`, sin consumir créditos reales de inferencia ni modificar el estado de cuentas en PostgreSQL QA).
- **Flujos comprobados y capturas reales:**
  1. Dashboard O-005 con botón visible `+ Subir Radiografía Panorámica`: [o005_dashboard_subir_radiografia.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o005_dashboard_subir_radiografia.png)
  2. Al pulsar `+ Subir Radiografía Panorámica`, abre `O-007 · Subir Radiografía` mediante `/radiographs/upload` sin `Page Not Found`: [o007_desde_o005_sin_page_not_found.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o007_desde_o005_sin_page_not_found.png)
  3. Al pulsar `Elegir`, abre `O-145 · Seleccionar Paciente` cargando pacientes reales del backend QA: [o007_selector_paciente_o145.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o007_selector_paciente_o145.png)
  4. Al confirmar paciente, actualiza O-007 a `Paciente Asociado (O-145)`: [o007_paciente_asociado_o145.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o007_paciente_asociado_o145.png)
  5. Al pulsar retroceso en O-007, retorna correctamente a Dashboard O-005: [o005_retorno_desde_o007.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o005_retorno_desde_o007.png)
  6. Navegación preservada desde Perfil Clínico O-022 -> Galería O-031 (`Subir Placa`) -> O-007 (`/patients/:id/radiographs/new`): [o031_galeria_radiografias.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o031_galeria_radiografias.png) y [o007_desde_o031_galeria.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/o007_desde_o031_galeria.png).
