# INFORME TÉCNICO: GESTIÓN DETERMINISTA DEL TEMA VISUAL, LOGIN SIEMPRE OSCURO Y PERSISTENCIA INDEPENDIENTE POR CUENTA — DENTISCAN

**Fecha:** 16 de Noviembre de 2026  
**Proyecto:** DentiScan — Plataforma Clínica Odontológica con Inteligencia Artificial  
**Módulos Afectados:** Backend Gateway Auth, Core Storage (`TokenStorage`), Core Theme (`ThemeProvider`), Autenticación (`AuthController`, `O-001`, `P-001`), Splash (`DentiScanSplashScreen`), Dashboard Odontólogo (`O-005`), Ajustes Profesionales (`O-038`), Dashboard Paciente (`P-007`).  
**Dispositivo de Verificación:** Android Emulator (`emulator-5554` · Android 17 / API 37)  
**Autor:** Antigravity Agent — Google DeepMind  

---

## 1. RESUMEN EJECUTIVO

Se implementó una reestructuración integral y determinista en la gestión del tema visual de la aplicación DentiScan. La intervención solucionó dos fallos críticos de experiencia de usuario y arquitectura de estado:
1. **Contaminación cruzada de temas:** Las preferencias visuales de odontólogos y pacientes colisionaban debido a una clave de persistencia global única (`pref_theme_mode`), provocando que la última cuenta en guardar su tema sobrescribiera la configuración de las demás.
2. **Inestabilidad visual y flicker (parpadeo):** Al iniciar sesión con una cuenta configurada en modo claro, la aplicación renderizaba primero el dashboard en tema oscuro residual y, tras una petición asíncrona tardía en segundo plano, mutaba bruscamente a blanco. Asimismo, la pantalla pública de inicio de sesión (`O-001` y `P-001`) se adaptaba erróneamente al tema del usuario anterior o del sistema operativo, violando el diseño corporativo de DentiScan.

La solución adoptó un esquema de **persistencia particionada por `userId`**, inyección de preferencias desde el endpoint de autenticación (`/login` y `/me`), precarga sincrónica del tema antes de la transición de rutas, Scaffolds públicos inmutables en `ThemeMode.dark`, y un protocolo de cierre de sesión atómico que restablece el tema público sin eliminar las preferencias locales de cada cuenta.

---

## 2. DIAGNÓSTICO Y CAUSA RAÍZ

### 2.1 Clave Global Compartida en Almacenamiento Local
En la implementación anterior, `TokenStorage` utilizaba una única constante:
```dart
// Implementación defectuosa previa
static const String _keyThemeMode = 'pref_theme_mode';
```
Cuando el odontólogo seleccionaba `LIGHT`, se guardaba `'pref_theme_mode' = 'LIGHT'`. Posteriormente, si un paciente iniciaba sesión en el mismo dispositivo y seleccionaba `DARK`, el valor era sobrescrito. Al cerrar sesión y volver a ingresar el odontólogo, el sistema leía el tema del paciente.

### 2.2 Dependencia del Brillo del Contexto en Pantallas Públicas
Tanto `O001LoginScreen` como `P001PatientLoginScreen` consultaban dinámicamente `AppColors.isDark(context)` o `Theme.of(context).brightness`. Dado que `MaterialApp` retenía el `ThemeMode` de la sesión anterior o del sistema Android, la pantalla de login se pintaba en fondo blanco `#F8FAFC`, perdiendo la estética oficial oscura de DentiScan (con logo brillante, azul medianoche y acentos cian).

### 2.3 Condición de Carrera Asíncrona (Causa del Flicker)
Al pulsar `Log In`, el controlador realizaba `context.go('/dashboard')` inmediatamente después de recibir el token JWT. El dashboard montaba su árbol de widgets con el tema actualmente activo en `MaterialApp` (por defecto oscuro). Milisegundos después, el `initState` del dashboard o la pantalla de ajustes ejecutaba `getPreferencesLocal()` o una llamada HTTP al microservicio de cuentas, llamando tardíamente a `setThemeMode(ThemeMode.light)`. Esto ocasionaba una transición visible y molesta de negro a blanco frente a los ojos del usuario.

---

## 3. ARQUITECTURA DE LA SOLUCIÓN TÉCNICA

```mermaid
flowchart TD
    subgraph Login Flow [Flujo de Autenticación con Cero Flicker]
        A["O-001 Login Público (Fijo ThemeMode.dark)"] -->|Submit Credenciales| B["POST /api/v1/auth/login"]
        B -->|Retorna JWT + Preferences| C["AuthController.login()"]
        C -->|1. Resuelve userId| D["TokenStorage.savePreferencesLocal(userId, theme)"]
        D -->|2. Precarga Tema Efectivo| E["ThemeProvider.loadUserTheme(userId)"]
        E -->|3. Actualiza MaterialApp| F["MaterialApp.themeMode"]
        F -->|4. Navegación Segura| G["context.go('/dashboard')"]
        G --> H["Dashboard O-005 Renderizado de Inicio en Modo Claro"]
    end
```

### 3.1 Backend Gateway (`backend/gateway/app/api/v1/auth.py`)
Los endpoints `@router.post("/login")` y `@router.get("/me")` fueron enriquecidos para consultar internamente al servicio de identidad (`identity_service`) las preferencias registradas del usuario (`theme_mode`, `push_notifications_enabled`, etc.) y retornarlas directamente en el cuerpo JSON de autenticación. Esto elimina el roundtrip secundario previo al renderizado del dashboard.

### 3.2 Almacenamiento Local Particionado (`frontend/lib/core/storage/token_storage.dart`)
Se implementó un esquema de nombres de clave con espacio de nombres por usuario:
```dart
String _userPrefKey(String? userId, String key) {
  if (userId == null || userId.trim().isEmpty) return 'u_global_$key';
  return 'u_${userId.trim()}_$key';
}
```
- `savePreferencesLocal({String? userId, String? themeMode, ...})`: Almacena las preferencias bajo `u_<userId>_theme_mode`.
- `getPreferencesLocal({String? userId})`: Recupera estrictamente las preferencias del usuario solicitado.
- `clearTokens()`: Al cerrar sesión, elimina `access_token`, `refresh_token`, `user_role` y `user_id`, pero **preserva intactas** las preferencias de los usuarios en el dispositivo.

### 3.3 Gestión de Tema Determinista (`frontend/lib/core/theme/theme_provider.dart`)
- **Estado Inicial Público:** `ThemeNotifier.build()` inicializa obligatoriamente en `ThemeMode.dark`.
- **Carga Determinista `loadUserTheme(String? userId, {String? directThemeMode})`:**
  Resuelve el modo de tema efectivo (a partir del parámetro directo del login o de la caché local vinculada al `userId`) y actualiza el estado de `themeModeProvider` de forma sincrónica con protección contra condiciones de carrera mediante `_operationId`.
- **Restablecimiento Público `resetToPublicTheme()`:** Restablece inmediatamente `state = ThemeMode.dark` y limpia el identificador de usuario activo.

### 3.4 Orquestación en `AuthController` y `DentiScanSplashScreen`
- En `AuthController.login()`:
  ```dart
  // Resuelve y aplica el tema del usuario ANTES de completar el login
  final directTheme = (preferences?['theme_mode'] ?? '').toString();
  await ref.read(themeModeProvider.notifier).loadUserTheme(userId, directThemeMode: directTheme);
  ```
- En `AuthController.logout()` y `handleSessionExpired()`:
  ```dart
  await ref.read(themeModeProvider.notifier).resetToPublicTheme();
  ```
- En `DentiScanSplashScreen`: Al restaurar una sesión activa existente, consulta el `userId` en almacenamiento seguro y ejecuta `loadUserTheme(userId)` antes de despachar `context.go(targetRoute)`. Si no hay sesión, invoca `resetToPublicTheme()`.

### 3.5 Inmutabilidad de las Pantallas Públicas (`O-001` y `P-001`)
Se envolvieron los Scaffolds de `O001LoginScreen` y `P001PatientLoginScreen` en:
```dart
return Theme(
  data: AppTheme.darkTheme,
  child: Scaffold(
    backgroundColor: AppColors.figmaDarkBg,
    ...
  ),
);
```
Todos los elementos (campos de texto, diálogos de vinculación de clínica, botones y textos secundarios) utilizan paletas oscuras fijas (`#0B132B`, `#111C44`, `#1E2D42`), garantizando que la pantalla de inicio de sesión luzca siempre idéntica e inmutable.

---

## 4. EVIDENCIA DE PRUEBAS VISUALES EN EMULADOR (ANDROID 17 · EMULATOR-5554)

Se ejecutó la batería de verificación visual sobre el emulador `emulator-5554` con cuentas reales de QA procedentes del inventario seguro `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`, sin registrar secretos en texto plano.

| ID Prueba | Descripción del Escenario | Evidencia Capturada | Resultado Técnico |
|---|---|---|---|
| **Prueba A** | Pantalla de Login `O-001` en arranque inicial limpio. | `01_login_siempre_oscuro.png` | **100% OK.** Fondo azul oscuro oficial, isotipo DentiScan iluminado, campos en `#1E2D42`. |
| **Prueba B** | Odontólogo inicia sesión y configura modo Claro en `O-038`. Dashboard `O-005` renderiza en blanco. | `02_odontologo_modo_claro.png` | **100% OK.** Dashboard claro (`#F8FAFC`), tarjetas blancas, sin parpadeo ni artefactos oscuros. |
| **Prueba C** | Odontólogo cierra sesión desde Ajustes. Retorno a `O-001`. | `03_logout_retorno_oscuro.png` | **100% OK.** `O-001` regresa de inmediato al tema oscuro oficial. Cero residuo del modo claro. |
| **Prueba D** | Paciente inicia sesión y activa modo Oscuro en `P-030`. Dashboard `P-007` renderiza en oscuro. | `04_paciente_modo_oscuro.png` | **100% OK.** Dashboard del paciente en tema oscuro completo (`#0B132B`), con contraste azul turquesa. |
| **Prueba E** | Paciente cierra sesión. Odontólogo reingresa con sus credenciales. | `05_odontologo_recupera_claro.png` | **100% OK.** El dashboard del odontólogo restaura de inmediato su Modo Claro. Cero contaminación del tema oscuro del paciente. |
| **Prueba F** | Reinicio en frío de la app (`am force-stop` + arranque fresco). | `06_reinicio_mantiene_tema_claro.png` | **100% OK.** Splash animado V3 preservado; restaura sesión y abre directamente en Modo Claro. |

---

## 5. VERIFICACIÓN DE ANÁLISIS ESTÁTICO DE CÓDIGO

Se ejecutó el analizador estático oficial de Flutter sobre el proyecto:
```bash
Set-Location frontend; flutter analyze lib
```
**Resultado:** **0 errores, 0 advertencias** en todos los archivos modificados:
- `lib/core/storage/token_storage.dart` (Limpio)
- `lib/core/theme/theme_provider.dart` (Limpio)
- `lib/features/auth/presentation/controllers/auth_controller.dart` (Limpio)
- `lib/features/splash/presentation/denti_scan_splash_screen.dart` (Limpio)
- `lib/features/auth/presentation/screens/o001_login_screen.dart` (Limpio)
- `lib/features/auth/presentation/screens/p001_patient_login_screen.dart` (Limpio)
- `lib/features/account/presentation/o038_professional_settings_screen.dart` (Limpio)
- `lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart` (Limpio)
- `lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart` (Limpio)

---

## 6. GOBERNANZA DE SEGURIDAD Y CUMPLIMIENTO

1. **Protocolo Cero Texto Plano:** Ninguna contraseña ni hash sensible fue impreso en logs, conversaciones, scripts de pruebas o documentación.
2. **Inventario QA Intacto:** No se crearon ni alteraron cuentas innecesarias en `CUENTAS_QA_DENTISCAN.xlsx`.
3. **Preservación de Recursos de Marca:** El splash nativo, el splash animado V3 con ondas y partículas, el logotipo de DentiScan y los módulos clínicos existentes se mantuvieron íntegros y operativos.
