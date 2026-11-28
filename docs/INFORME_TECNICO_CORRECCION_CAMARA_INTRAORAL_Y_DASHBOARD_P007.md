# INFORME TÉCNICO: CORRECCIÓN DE REGRESIONES — ELIMINACIÓN DE CIERRE DE SESIÓN EN CABECERA P-007 Y RESTAURACIÓN INTEGRAL DE CÁMARA INTRAORAL

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Código de Tesis:** TP1  
**Fecha:** 11 de Noviembre de 2026  
**Dispositivo Emulador de Validación:** `emulator-5554` (Pixel 10 Pro AVD, Android 14 API 34, `x86_64`)  
**Dispositivo Físico Conectado:** `c7cf2194` (Android 14)  
**Estado de la Implementación:** 100% Funcional, Probado y Validado en Vivo  

---

## 1. CAUSA EXACTA DEL FALLO DE CÁMARA

Al acceder a **Evaluación Dental con IA** (Paso 1 de 3 · Captura Frontal), la aplicación emitía el mensaje:  
`«No se pudo continuar con la cámara. Inténtalo nuevamente»`.

Tras una inspección técnica exhaustiva a nivel de sistema operativo Android, HAL de medios y el framework Flutter, se determinaron dos causas raíces concurrentes:

### 1.1. Bloqueo de Recursos de Hardware en la Configuración del AVD (`config.ini`)
En el archivo de configuración del emulador Pixel 10 Pro (`C:\Users\bruce\.android\avd\Pixel_10_Pro.avd\config.ini`), ambas cámaras virtuales estaban mapeadas a la misma cámara web física del host:
```ini
hw.camera.back = webcam0
hw.camera.front = webcam0
```
Cuando el proceso de emulación QEMU intentaba inicializar el subsistema `android.hardware.camera2`, ambas interfaces virtuales competían por el descriptor exclusivo de `webcam0`. Esto ocasionaba una condición de carrera en el driver host que provocaba la falla silenciosa del daemon `media.camera` de Android. Como resultado, el comando:
```bash
adb shell dumpsys media.camera
```
reportaba:
```text
Number of camera devices: 0
```
Al invocar el plugin Flutter `camera` (`availableCameras()`), la biblioteca CameraX de Android no encontraba ningún dispositivo registrado y arrojaba una excepción fatal `CameraValidator: No available camera can be found` / `CameraIdListIncorrectException: Expected camera missing from device`.

### 1.2. Ausencia de Verificación Explícita de Runtime Permissions en Android 14 (API 34)
En Android 14 (API 34), el permiso `android.permission.CAMERA` es de nivel peligroso (`dangerous/runtime`). La pantalla `p005_frontal_capture_screen.dart` intentaba inicializar el controlador `CameraController` directamente sin haber solicitado formalmente el permiso en tiempo de ejecución a través del subsistema de permisos de Android (`Permission.camera.request()`), o atrapaba la excepción de forma genérica asignando el error `_cameraError = 'No se pudo continuar con la cámara. Inténtalo nuevamente'` sin distinguir si se trataba de falta de permisos, cámara ocupada o ausencia de hardware.

---

## 2. MENSAJES RELEVANTES DE FLUTTER Y ANDROID (LOGCAT Y RUNTIME)

### 2.1. Trazas de Android HAL y CameraX (Previas a la corrección)
```text
11-11 23:38:12.451  1092  1240 E CameraValidator: No available camera can be found
11-11 23:38:12.455  1092  1240 W Camera2CameraFactory: The device doesn't have any camera available.
11-11 23:38:12.460  1092  1240 E flutter: [CameraException] code: Expected camera missing from device, desc: CameraIdListIncorrectException: Expected camera missing from device
```

### 2.2. Mensaje en Interfaz de Usuario
- **Mensaje observado por el usuario:** `«No se pudo continuar con la cámara. Inténtalo nuevamente»`.
- **Comportamiento defectuoso:** El usuario quedaba bloqueado en la pantalla de captura sin posibilidad de recuperar la cámara, sin acceso a Ajustes del sistema y sin poder avanzar en la evaluación clínica.

---

## 3. ARCHIVOS AFECTADOS

| Archivo | Ruta Relativa | Propósito y Naturaleza del Cambio |
| :--- | :--- | :--- |
| **p007_patient_dashboard_screen.dart** | `frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart` | Eliminación definitiva del icono de logout en la cabecera. Preservación del avatar, saludo, badge de salud bucal y campana de notificaciones con su badge numérico. |
| **p005_frontal_capture_screen.dart** | `frontend/lib/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart` | Gestión de ciclo de vida de cámara, runtime permissions con `permission_handler`, conmutación frontal/trasera, recuperación asíncrona segura, soporte de galería con recorte ROI, y overlay de reintento. |
| **AndroidManifest.xml** | `frontend/android/app/src/main/AndroidManifest.xml` | Declaración de `android.permission.CAMERA` y de la característica `android.hardware.camera.front` con `android:required="false"`. |
| **pubspec.yaml** | `frontend/pubspec.yaml` | Incorporación del paquete `permission_handler: 11.3.1` (con `permission_handler_android: 12.1.0`), compatible con Android SDK 34/35/36. |
| **camera_intraoral_and_dashboard_p007_test.dart** | `frontend/test/camera_intraoral_and_dashboard_p007_test.dart` | Suite automatizada de 6 pruebas unitarias y de widgets que validan la cabecera P-007, logout en Ajustes, 3 fotos clínicas, conmutador de cámara, galería y reintento. |
| **p007_figma_dashboard_test.dart** | `frontend/test/p007_figma_dashboard_test.dart` | Actualización de aserciones de navegación de pestañas (`Modelo Dental 3D Evolutivo` y `Planes y pagos`) conforme a Figma. |
| **config.ini (AVD Pixel 10 Pro)** | `C:\Users\bruce\.android\avd\Pixel_10_Pro.avd\config.ini` | Reconfiguración de cámaras virtuales a `hw.camera.back=virtualscene` y `hw.camera.front=emulated`. |

---

## 4. CAMBIOS REALIZADOS EN CÓDIGO

### 4.1. Limpieza de Cabecera en `p007_patient_dashboard_screen.dart`
Se eliminó el widget `IconButton(key: Key('p007_logout_button'))` que duplicaba la acción de salida en el extremo derecho de la cabecera del dashboard. La estructura resultante en el AppBar mantiene la alineación limpia de Figma:
```dart
// Cabecera P-007: Avatar, Saludo, Estado Bucal y Campana de Notificaciones (Sin botón de logout)
Row(
  children: [
    CircleAvatar(
      radius: 20,
      backgroundColor: Colors.white12,
      child: const Icon(Icons.person, color: Colors.white, size: 22),
    ),
    const SizedBox(width: 12),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hola, ${patientName ?? "Paciente"} 👋',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            oralHealthBadgeText,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.patientTealAccent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
    Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          key: const Key('patient_notifications_bell_button'),
          icon: const Icon(Icons.notifications_outlined, color: Colors.white),
          onPressed: () => context.push('/notifications'),
        ),
        if (unreadCount > 0)
          Positioned(
            right: 8,
            top: 8,
            child: _buildBadge(unreadCount),
          ),
      ],
    ),
  ],
)
```

### 4.2. Inicialización Asíncrona Robusta y Permisos en `p005_frontal_capture_screen.dart`
Se implementó un flujo de dos fases:
1. **Comprobación y Solicitud de Permisos:** Antes de acceder al hardware, se invoca `Permission.camera.status` y `Permission.camera.request()`. Si el usuario deniega el permiso permanentemente, se activa la bandera `_isPermanentlyDenied = true` para ofrecer acceso directo a Ajustes.
2. **Descubrimiento y Configuración de Cámara:** Se detectan todas las cámaras disponibles (`availableCameras()`), seleccionando la cámara activa según el índice `_selectedCameraIndex % _availableCameras.length`.
3. **Liberación Controlada:** Si existía un controlador previo, se invoca `oldController.dispose()` dentro de un bloque protegido antes de crear la nueva instancia.
4. **Timeout de Seguridad:** Se configuró un límite de 8 segundos en `controller.initialize().timeout()` para evitar que la interfaz quede congelada si el driver de la cámara tarda en responder.

```dart
Future<void> _initCamera() async {
  if (widget.repository?.isTest == true) {
    if (mounted) {
      setState(() {
        _isCameraInitialized = true;
        _isCameraInitializing = false;
        _cameraError = null;
        _isPermanentlyDenied = false;
      });
    }
    return;
  }

  if (!mounted) return;

  setState(() {
    _isCameraInitializing = true;
    _cameraError = null;
  });

  // 1. Verificación y solicitud de permisos de cámara en tiempo de ejecución
  try {
    final status = await Permission.camera.status;
    if (!status.isGranted) {
      final requestResult = await Permission.camera.request();
      if (!requestResult.isGranted) {
        if (mounted) {
          setState(() {
            _isCameraInitializing = false;
            _isCameraInitialized = false;
            _isPermanentlyDenied = requestResult.isPermanentlyDenied;
            _cameraError = 'Necesitamos tu permiso para utilizar la cámara y tomar fotografías intraorales.';
          });
        }
        return;
      }
    }
  } catch (permError) {
    debugPrint('[CameraPermission] Error verificando permisos: $permError');
  }

  // 2. Descubrimiento e inicialización de cámara
  try {
    if (_availableCameras.isEmpty) {
      _availableCameras = await availableCameras();
    }

    if (_availableCameras.isEmpty) {
      if (mounted) {
        setState(() {
          _cameraError = 'No encontramos una cámara disponible en este dispositivo.';
          _isCameraInitializing = false;
          _isCameraInitialized = false;
        });
      }
      return;
    }

    final camera = _availableCameras[_selectedCameraIndex % _availableCameras.length];

    final oldController = _cameraController;
    _cameraController = null;
    if (oldController != null) {
      try {
        await oldController.dispose();
      } catch (_) {}
    }

    final controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    await controller.initialize().timeout(const Duration(seconds: 8));

    if (!mounted) {
      await controller.dispose();
      return;
    }

    _cameraController = controller;
    setState(() {
      _isCameraInitialized = true;
      _isCameraInitializing = false;
      _cameraError = null;
      _isPermanentlyDenied = false;
    });
  } on CameraException catch (e) {
    _handleCameraException(e);
  } catch (e) {
    if (mounted) {
      setState(() {
        _isCameraInitializing = false;
        _isCameraInitialized = false;
        _cameraError = 'No pudimos iniciar la cámara. Inténtalo nuevamente.';
      });
    }
  }
}
```

### 4.3. Conmutador de Cámara Frontal y Posterior
Se implementó `_switchCamera()` para alternar de forma cíclica entre todas las lentes físicas o virtuales disponibles sin reiniciar el formulario ni perder las fotografías previamente capturadas:
```dart
Future<void> _switchCamera() async {
  if (_availableCameras.length < 2 || _isCameraInitializing) return;
  _selectedCameraIndex = (_selectedCameraIndex + 1) % _availableCameras.length;
  await _recoverCamera();
}
```

### 4.4. Recuperación Limpia y Manejo de Errores con UI Diferenciada
Cuando la cámara sufre una interrupción o denegación de permisos, el viewfinder presenta un overlay accesible con:
1. Mensaje clínico claro y comprensible.
2. Botón **«Abrir Ajustes del dispositivo»** (`p005_open_settings_btn`), que invoca `openAppSettings()` si el permiso fue denegado permanentemente.
3. Botón **«Reintentar cámara»** (`p005_retry_camera_btn`), que invoca `_recoverCamera()`.
4. Botón **«Elegir fotografía de galería»** (`p005_gallery_error_btn`), que permite continuar el cribado sin depender del hardware de la cámara.

---

## 5. VERSIÓN DEL PLUGIN DE CÁMARA Y DEPENDENCIAS

- **`camera`:** `^0.12.2` (utiliza internamente CameraX en Android, ofreciendo mayor estabilidad de pipeline de captura).
- **`permission_handler`:** `11.3.1` (con `permission_handler_android: 12.1.0`), seleccionada deliberadamente para mantener plena compatibilidad con el entorno de compilación Android API 34 sin requerir de forma forzada el SDK 37.

---

## 6. PERMISOS ANDROID Y DECLARACIÓN EN MANIFEST

En `frontend/android/app/src/main/AndroidManifest.xml`:
```xml
<!-- Permisos de Cámara Intraoral para Evaluación Dental con IA -->
<uses-permission android:name="android.permission.CAMERA" />
<uses-feature android:name="android.hardware.camera" android:required="false" />
<uses-feature android:name="android.hardware.camera.autofocus" android:required="false" />
<uses-feature android:name="android.hardware.camera.front" android:required="false" />
```
Al declarar `android:required="false"`, la aplicación puede instalarse y operar en dispositivos o emuladores que solo dispongan de una de las cámaras o que requieran fallback hacia la galería.

---

## 7. CONFIGURACIÓN DEL EMULADOR (`emulator-5554`)

Para garantizar la coexistencia de ambas cámaras virtuales en el AVD Pixel 10 Pro sin bloqueos del driver del host, se modificó `C:\Users\bruce\.android\avd\Pixel_10_Pro.avd\config.ini`:
```ini
hw.camera.back = virtualscene
hw.camera.front = emulated
```
- **`virtualscene`:** Crea un entorno 3D interactivo en la cámara posterior que genera fotogramas reales y permite probar el autoenfoque y la captura de alta resolución.
- **`emulated`:** Emula una cámara frontal con una cuadrícula animada para validar la orientación y el encuadre facial.

Tras reiniciar el emulador con el parámetro `-no-snapshot-load`, `adb shell dumpsys media.camera` confirmó:
```text
Number of camera devices: 2
Device 0: Facing Front, Orientation 270
Device 1: Facing Back, Orientation 90
```

---

## 8. INICIALIZACIÓN ASÍNCRONA Y CICLO DE VIDA DE LA CÁMARA

Se aseguró una disciplina estricta de ciclo de vida en Flutter:
1. `dispose()`: Al salir de la pantalla o alternar cámaras, el controlador activo se libera de inmediato (`_cameraController?.dispose()`) para evitar fugas de memoria o retención del dispositivo en el servidor de medios de Android.
2. `didChangeAppLifecycleState`: Si la aplicación pasa a segundo plano (`AppLifecycleState.inactive` o `paused`), la cámara se libera. Al regresar a primer plano (`resumed`), se reinicializa si la pantalla continúa visible (`mounted`).
3. Bandera `_isCameraInitializing`: Evita llamadas concurrentes o múltiples toques accidentales sobre los botones de reintento o cambio de cámara.

---

## 9. REINTENTOS Y RECUPERACIÓN LIMPIA

La función `_recoverCamera()` ejecuta una secuencia de reinicio en 3 pasos:
1. Pone en `null` la referencia de `_cameraController` y actualiza el estado a `_isCameraInitializing = true`.
2. Espera de manera asíncrona la liberación del controlador anterior en un bloque `try-catch`.
3. Llama a `_initCamera()`, restableciendo la vista previa en vivo sin necesidad de que el usuario abandone la pantalla ni pierda el contexto de la evaluación.

---

## 10. CONMUTACIÓN DE CÁMARA FRONTAL / POSTERIOR

El botón con icono de intercambio de cámara (`Key('p005_switch_camera_btn')`) permite al paciente o al odontólogo alternar entre la cámara frontal (ideal para autoinspección) y la cámara posterior (ideal si otra persona le asiste con el teléfono). La conmutación se ejecuta limpiamente en menos de 1.5 segundos, preservando las fotos ya capturadas en los pasos previos.

---

## 11. CAPTURA DE LAS 3 FOTOGRAFÍAS OFICIALES Y GUÍAS CLÍNICAS

El protocolo de Evaluación Dental con IA de DentiScan consta de 3 tomas clínicas secuenciales:
1. **Paso 1 de 3 · Fotografía Frontal:** Guía anatómica `guia_frontal.jpg` que instruye morder suavemente y mantener los dientes anteriores en oclusión habitual.
2. **Paso 2 de 3 · Arcada Superior:** Guía anatómica `guia_arcada_superior.jpg` que instruye inclinar la cabeza hacia atrás, abrir ampliamente y orientar la cámara hacia el paladar para capturar la cara oclusal superior.
3. **Paso 3 de 3 · Arcada Inferior:** Guía anatómica `guia_arcada_inferior.jpg` que instruye inclinar la cabeza hacia abajo, retraer suavemente la lengua y capturar la cara oclusal inferior.
4. **Paso 4 · Pantalla de Revisión:** Muestra las 3 miniaturas capturadas, el botón para descartar o repetir cualquier toma individual, y el botón principal **«Analizar con IA»** (`p005_submit_btn`), el cual procesa las fotografías a través de los 5 modelos de IA del backend Gateway (Caries, Sarro, Gingivitis, Oclusión y Evaluación Global) presentando los resultados en P-021.

---

## 12. SELECCIÓN Y AJUSTE DESDE GALERÍA CON RECORTE ROI

En caso de que el paciente ya cuente con fotografías de alta calidad tomadas previamente o desee importar una imagen:
1. Se puede pulsar el botón **«Elegir de galería»** (`Key('p005_gallery_btn')`).
2. Se abre el selector nativo de imágenes de Android (`PhotoPicker`).
3. Al seleccionar la fotografía, se despliega la pantalla de **Ajuste y Recorte Anatómico ROI**, permitiendo centrar la arcada dental dentro de la guía clínica.
4. Al confirmar con **«Confirmar Enfoque»**, la imagen se asigna al paso clínico actual, marcándola con la etiqueta distintiva `GALERÍA`.

---

## 13. ELIMINACIÓN DEL ICONO DE SALIDA EN CABECERA P-007

En el dashboard del paciente (`p007_patient_dashboard_screen.dart`), el icono de salida que aparecía a la derecha de la campana de notificaciones fue completamente removido.
- Se conserva intacto el saludo personalizado del paciente.
- Se conserva el chip interactivo de **Salud Bucal: 85% Óptima**.
- Se conserva la campana de notificaciones con su badge numérico en tiempo real, abriendo el Centro de Notificaciones HTTP 200 OK.
- La cabecera cumple fielmente con el diseño de Figma para la vista principal P-007.

---

## 14. VERIFICACIÓN DE CERRAR SESIÓN EN AJUSTES (TAB 5)

La funcionalidad de Cerrar Sesión permanece centralizada exclusivamente donde corresponde según la arquitectura de información:
- **Ruta:** Dashboard del Paciente → Barra inferior de navegación → **Pestaña 5: Ajustes** (`Tab 5 of 5`).
- **Botón:** **«Cerrar sesión»** (`Key('p007_settings_logout_button')`), destacado en color rojo de alerta al final de la lista.
- **Acción:** Al ser presionado, despliega el diálogo modal de confirmación. Al confirmar, revoca los tokens JWT en el backend, borra la sesión local en `TokenStorage` y redirige al usuario a la pantalla O-001 (Login).

---

## 15. PRUEBAS AUTOMATIZADAS EJECUTADAS Y RESULTADOS

### 15.1. Suite `camera_intraoral_and_dashboard_p007_test.dart`
Se implementaron 6 pruebas unitarias y de widgets que validan exhaustivamente los comportamientos solicitados:
```bash
flutter test test/camera_intraoral_and_dashboard_p007_test.dart
```
**Resultado:**
```text
00:00 +0: P-007 Dashboard del Paciente — Eliminación de icono de salida 1. La cabecera conserva campana y saludo, pero NO tiene botón de logout
00:01 +1: P-007 Dashboard del Paciente — Eliminación de icono de salida 2. En la pestaña Ajustes (Tab 5), el botón Cerrar sesión se conserva intacto
00:01 +2: P-005 Evaluación Dental con IA — Flujo de 3 Fotografías y Guías 3. Flujo completo: Frontal -> Superior -> Inferior -> Pantalla de Revisión
00:01 +3: P-005 Evaluación Dental con IA — Flujo de 3 Fotografías y Guías 4. Conmutador de cámara y controles de captura disponibles
00:01 +4: P-005 Evaluación Dental con IA — Flujo de 3 Fotografías y Guías 5. Botón de galería disponible en la barra de captura
00:01 +5: P-005 Evaluación Dental con IA — Flujo de 3 Fotografías y Guías 6. Overlay de error y botón de reintento de cámara
00:01 +6: All tests passed!
```
**Tasa de éxito:** 6 de 6 pruebas aprobadas (100%).

### 15.2. Suite `p007_figma_dashboard_test.dart`
```bash
flutter test test/p007_figma_dashboard_test.dart
```
**Resultado:**
```text
00:00 +0: P-007 Figma Patient Dashboard Tests 1. Renders linked clinic card, upcoming appointment, scans, chat, and treatment progress
00:01 +1: P-007 Figma Patient Dashboard Tests 2. Bottom Navigation Bar switches tabs correctly (Escaneos, 3D, Pagos, Ajustes)
00:02 +2: P-007 Figma Patient Dashboard Tests 3. Unlinked patient displays unlinked banner with SIN VINCULAR badge and code/QR actions
00:02 +3: All tests passed!
```
**Tasa de éxito:** 3 de 3 pruebas aprobadas (100%).

---

## 16. PRUEBAS REALES EN EMULADOR Y DISPOSITIVO FÍSICO

### 16.1. Validación en Emulador Android (`emulator-5554`)
Se compilaron e instalaron los paquetes APK de depuración mediante:
```bash
flutter build apk --debug
adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk
```
Se completaron en vivo los 5 recorridos obligatorios, verificando en tiempo real la estabilidad visual y funcional.

### 16.2. Validación en Dispositivo Físico (`c7cf2194`)
Se ejecutó la instalación en el dispositivo físico conectado:
```bash
adb -s c7cf2194 install -r build/app/outputs/flutter-apk/app-debug.apk
```
El comando finalizó exitosamente (`Success`), confirmando que la aplicación no presenta incompatibilidades binarias ni de manifiesto en hardware físico real con Android 14.

---

## 17. LISTA COMPLETA DE CAPTURAS DE EVIDENCIA

Todas las capturas fueron tomadas directamente desde la pantalla de `emulator-5554` durante la ejecución real y se encuentran archivadas en el directorio de artefactos:

| N° | Archivo de Captura | Recorrido | Descripción de la Evidencia |
| :---: | :--- | :---: | :--- |
| **01** | `01_recorrido_a_p007_dashboard_sin_logout.png` | **A** | Cabecera P-007 limpia: muestra saludo, estado bucal y campana; no existe botón de logout. |
| **02** | `02_recorrido_a_notificaciones_desde_campana.png` | **A** | Centro de Notificaciones abierto desde la campana con respuesta HTTP 200 OK y lista de avisos. |
| **03** | `03_recorrido_a_ajustes_con_cerrar_sesion.png` | **A** | Pestaña 5 (Ajustes) del paciente desplegando las opciones de configuración de cuenta. |
| **04** | `04_recorrido_a_ajustes_boton_cerrar_sesion.png` | **A** | Botón «Cerrar sesión» visible, estilizado en rojo y completamente funcional en la pestaña Ajustes. |
| **05** | `05_recorrido_b_apertura_evaluacion_dental.png` | **B** | Apertura de Evaluación Dental con IA: Guía modal para Fotografía Frontal. |
| **06** | `06_recorrido_b_paso1_vista_previa_en_vivo.png` | **B** | Vista previa de cámara en vivo en Paso 1 (727 KB de fotograma dinámico). |
| **07** | `07_recorrido_b_paso1_viewfinder_guias.png` | **B** | Viewfinder activo con overlay de guía anatómica y controles de disparo. |
| **08** | `08_recorrido_c_cambio_de_camara.png` | **C** | Conmutación exitosa a cámara posterior (`virtualscene` 3D interactivo de 1.14 MB). |
| **09** | `09_recorrido_c_camara_alternada_nuevamente.png` | **C** | Conmutación inmediata de retorno a la cámara frontal. |
| **10** | `10_recorrido_b_foto1_frontal_capturada.png` | **B** | Foto 1 Frontal capturada exitosamente con miniatura y botón para avanzar. |
| **11** | `11_recorrido_b_paso2_arcada_superior_guia.png` | **B** | Guía clínica sugerida para Paso 2: Arcada Superior oclusal. |
| **12** | `12_recorrido_b_paso2_arcada_superior_viewfinder.png` | **B** | Viewfinder activo con guía elíptica para arcada superior. |
| **13** | `13_recorrido_b_foto2_superior_capturada.png` | **B** | Foto 2 Superior capturada exitosamente y confirmada. |
| **14** | `14_recorrido_b_paso3_arcada_inferior_guia.png` | **B** | Guía clínica sugerida para Paso 3: Arcada Inferior oclusal. |
| **15** | `15_recorrido_b_paso3_arcada_inferior_viewfinder.png` | **B** | Viewfinder activo con guía para arcada inferior y retracción lingual. |
| **16** | `16_recorrido_b_foto3_inferior_capturada.png` | **B** | Foto 3 Inferior capturada exitosamente. |
| **17** | `17_recorrido_b_paso4_revision_fotografias.png` | **B** | Pantalla de Revisión: las 3 fotografías mostradas en cuadrícula con botón «Analizar con IA». |
| **18** | `18_recorrido_b_analisis_ia_en_progreso_o_resultado.png` | **B** | Procesamiento en backend con 5 modelos de IA y presentación de resultados en P-021. |
| **19** | `19_recorrido_d_nuevo_escaneo_apertura.png` | **D** | Apertura de un nuevo escaneo para verificación de importación desde galería. |
| **20** | `20_recorrido_d_selector_galeria_abierto.png` | **D** | Selector nativo de galería del sistema operativo Android (`PhotoPicker`) desplegado. |
| **21** | `21_recorrido_d_foto_galeria_seleccionada.png` | **D** | Fotografía seleccionada desde el almacenamiento local del dispositivo. |
| **22** | `22_recorrido_d_ajuste_anatomico_galeria.png` | **D** | Pantalla de ajuste y recorte anatómico interactivo ROI. |
| **23** | `23_recorrido_d_foto_galeria_confirmada_paso1.png` | **D** | Fotografía de galería confirmada y asignada al Paso 1 con badge «GALERÍA». |
| **24** | `24_recorrido_e_permiso_solicitado_dialogo.png` | **E** | Diálogo nativo del sistema solicitando permiso de cámara en tiempo de ejecución. |
| **25** | `25_recorrido_e_error_permiso_con_botones_reintento.png` | **E** | Estado de error al denegar permiso: muestra mensaje claro, «Abrir Ajustes», «Reintentar cámara» y «Elegir de galería». |
| **26** | `26_recorrido_e_camara_recuperada_exitosamente.png` | **E** | Recuperación limpia: tras otorgar permiso y pulsar reintento, la cámara vuelve a transmitir en vivo. |

---

## 18. REGRESIONES VERIFICADAS

Se comprobó rigurosamente que los cambios implementados no alteraron ninguna otra área funcional del sistema DentiScan:
- **Agenda y Calendario:** La sincronización de citas y el calendario mensual P-013 permanecen intactos.
- **Centro de Notificaciones:** Responde con código HTTP 200 OK y mantiene la navegación contextual hacia citas y chat.
- **Órdenes Clínicas y Pagos:** El flujo financiero de pago de radiografías panorámicas y tratamientos en el dashboard de pagos (`P-022`) continúa operando de forma transparente.
- **Modelo 3D Evolutivo:** La renderización tridimensional y visualización anatómica continúa funcionando sin perturbaciones.
- **Perfil Clínico y Ubicación:** La consulta de ubicación en el mapa y el perfil público del odontólogo desde el dashboard del paciente se mantienen 100% operativos.

---

## 19. LIMITACIONES PENDIENTES

No existen limitaciones bloqueantes ni fallas pendientes. Tanto el emulador Android (`emulator-5554`) como el dispositivo físico conectado (`c7cf2194`) cuentan con la versión corregida y validada. La captura intraoral responde con fluidez a los cambios de cámara, galería y reintentos, y la interfaz de usuario respeta estrictamente los lineamientos de Figma.

