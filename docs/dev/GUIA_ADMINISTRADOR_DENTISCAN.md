# GUÍA DE ADMINISTRACIÓN MANUAL DEL ENTORNO DENTISCAN

> **Proyecto de Tesis:** DentiScan — Plataforma Odontológica Inteligente  
> **Versión del Documento:** 1.1.0 (Tarea 20-PC: Emulador, Celular Físico USB y KeePassXC)  
> **Ámbito:** Administración, Inicio, Verificación y Detención Manual en Windows 11  
> **Módulo Financiero Congelado:** `DentiScan-Payments-v1.0.0-QA`  
> **Modo por Defecto:** **QA** (PostgreSQL Test :5433, Gateway QA :8005, AI Service :8008)

---

## 1. INTRODUCCIÓN Y ARQUITECTURA OPERATIVA

El sistema de administración manual de DentiScan otorga control total e independiente para **iniciar, supervisar y detener** el ecosistema de microservicios, el servicio de Inteligencia Artificial (FastAPI/PyTorch), el emulador Android, el **celular físico Android conectado por USB** y el gestor de credenciales **KeePassXC**, sin depender de Antigravity ni requerir comandos repetitivos en terminales.

### Diagrama del Entorno Orquestado

```
+--------------------------------------------------------------------------------------------------+
|                                           WINDOWS 11                                             |
|                                                                                                  |
|   [ INICIAR_DENTISCAN.cmd ]         [ ESTADO_DENTISCAN.cmd ]          [ DETENER_DENTISCAN.cmd ]  |
|               |                                |                                  |              |
|               v                                v                                  v              |
|      Start-DentiScan.ps1              Get-DentiScanStatus.ps1            Stop-DentiScan.ps1      |
|                                                |                                                 |
|   +------------------------------------------------------------------------------------------+   |
|   | DentiScanCommon.psm1 (Rutas, PIDs, estado, health checks, ADB devices, KeePassXC)        |   |
|   +------------------------------------------------------------------------------------------+   |
|          |                               |                         |                |            |
|          v                               v                         v                v            |
|   +-------------------+         +-----------------+      +------------------+  +---------------+ |
|   | DOCKER COMPOSE QA |         | PYTORCH AI      |      | ANDROID EMULATOR |  | CELULAR USB   | |
|   | docker-compose    |         | DAEMON          |      | Pixel 10 Pro     |  | c7cf2194      | |
|   | .test.yml         |         | FastAPI :8008   |      | (emulator-5554)  |  | (22101320G)   | |
|   |-------------------|         | YOLO11 +        |      |------------------|  |---------------| |
|   | PostgreSQL :5433  |         | EfficientNet-B0 |      | ADB Reverse:     |  | ADB Reverse:  | |
|   | dentiscan_test_db |         | (FAIL_CLOSED)   |      | tcp:8000 -> 8005 |  | tcp:8000->8005| |
|   |                   |         |                 |      | tcp:8005 -> 8005 |  | tcp:8005->8005| |
|   | Gateway QA :8005  |         | Logs:           |      | tcp:8008 -> 8008 |  | tcp:8008->8008| |
|   | (BFF v1.0.0)      |         | logs/ai_*.log   |      |                  |  |               | |
|   |                   |         +-----------------+      | Flutter Debug    |  | Flutter Debug | |
|   | Microservicios    |                                  +------------------+  +---------------+ |
|   | :8001 Identity    |                                                                          |
|   | :8002 Professional|                 +------------------------------------+                   |
|   | :8003 Clinic      |                 | KEEPASSXC (Gestor de Contraseñas)  |                   |
|   | :8004 Subscription|                 | C:\Program Files\KeePassXC         |                   |
|   +-------------------+                 +------------------------------------+                   |
|                                                                                                  |
+--------------------------------------------------------------------------------------------------+
```

### Principios de Seguridad y No Destructividad
1. **Preservación Total de Datos:** Ningún script ejecuta jamás `docker compose down -v`, `docker volume prune` ni comandos destructivos sobre los volúmenes de PostgreSQL (`dentiscan_test_db` y `postgres_data`).
2. **Aislamiento Estricto de Producción:** La pila principal (:8000 y :5432) permanece detenida por defecto. Solo se activa si se solicita y confirma explícitamente.
3. **Reutilización sin Duplicación:** Al iniciar Flutter en el emulador o celular físico, el administrador comprueba primero la salud de los servicios de backend e IA. Si ya están activos, los reutiliza de inmediato; nunca duplica procesos ni reinicia contenedores innecesariamente.
4. **Seguridad Absoluta de KeePassXC:** El administrador nunca almacena contraseñas maestras, nunca desbloquea automáticamente la bóveda, nunca lee credenciales ni modifica la base de datos de claves. El usuario desbloquea su bóveda personalmente.

---

## 2. INICIO RÁPIDO (ACCESOS DIRECTOS EN LA RAÍZ)

En la raíz del proyecto (`C:\Project\Proyecto_de_tesis_TP1`), encontrará tres archivos ejecutables `.cmd` que puede utilizar haciendo **doble clic** desde el Explorador de Windows:

| Archivo Ejecutable | Función Principal |
| :--- | :--- |
| **`INICIAR_DENTISCAN.cmd`** | Abre el menú interactivo para arrancar Backend QA, Emulador, Celular Físico USB, KeePassXC o Pila Principal. |
| **`ESTADO_DENTISCAN.cmd`** | Consulta de inmediato el estado detallado de todos los contenedores, puertos, microservicios, IA, emulador, celular USB y KeePassXC. |
| **`DETENER_DENTISCAN.cmd`** | Abre el menú interactivo de detención selectiva (apagar solo Flutter, solo el emulador, solo IA, QA completo o KeePassXC bajo confirmación). |

---

## 3. MENÚ INTERACTIVO DE INICIO (`INICIAR_DENTISCAN.cmd`)

Al ejecutar `INICIAR_DENTISCAN.cmd`, se presenta el siguiente menú:

```text
======================================================================
           DENTISCAN - ADMINISTRADOR DE DESARROLLO Y QA               
======================================================================
Seleccione la opcion que desea ejecutar:

  [1] Iniciar Backend QA + PostgreSQL QA + IA (Recomendado)
  [2] Ejecutar DentiScan Flutter en emulador Android (Pixel 10 Pro)
  [3] Ejecutar DentiScan Flutter en celular fisico conectado (USB)
  [4] Abrir KeePassXC (Gestor de Contrasenas)
  [5] Iniciar Pila Principal / Produccion Local (:5432 / :8000) [Requiere confirmacion]
  [6] Consultar Estado Completo de Servicios
  [7] Salir
```

### Descripción de Opciones:
- **Opción 1 (Backend QA + PostgreSQL QA + IA):**
  - Verifica Docker Engine y levanta los contenedores QA (`docker-compose.test.yml`).
  - Espera a que PostgreSQL QA (:5433) y el Gateway QA (:8005) alcancen estado saludable.
  - Inicia el servicio de IA PyTorch en background (:8008) y verifica su respuesta en `/health`.
  - Muestra la tabla de estado consolidado.
- **Opción 2 (Flutter en Emulador Android):**
  - Comprueba si el backend e IA ya están listos; si ya están activos, los reutiliza de inmediato.
  - Comprueba si el emulador está conectado; si está apagado, ofrece iniciarlo y espera al arranque.
  - Configura ADB reverse específicamente en el emulador (`tcp:8000 -> :8005`, `tcp:8005 -> :8005`, `tcp:8008 -> :8008`).
  - Pregunta si desea abrir también KeePassXC.
  - Abre una consola independiente ejecutando `flutter run -d <emulatorId>`.
- **Opción 3 (Flutter en Celular Físico USB):**
  - Comprueba y reutiliza el backend e IA.
  - Busca dispositivos físicos conectados por USB (excluyendo emuladores).
  - Verifica la autorización de depuración USB en el teléfono (alerta si aparece como `unauthorized`).
  - Configura ADB reverse específicamente en el celular físico.
  - Pregunta si desea abrir también KeePassXC.
  - Abre una consola independiente ejecutando `flutter run -d <deviceSerial> --dart-define=API_BASE_URL=http://127.0.0.1:8005`.
- **Opción 4 (Abrir KeePassXC):**
  - Detecta si KeePassXC está instalado (`C:\Program Files\KeePassXC\KeePassXC.exe`).
  - Si ya está abierto, lo informa sin duplicar instancias.
  - Si está cerrado, lo inicia para que el usuario desbloquee su base de datos.
- **Opción 5 (Pila Principal / Producción Local):**
  - Requiere confirmación explícita (S/N) antes de iniciar los puertos :8000 y :5432.
- **Opción 6:** Muestra la tabla de estado sin modificar servicios.
- **Opción 7:** Sale limpiamente sin realizar cambios.

---

## 4. MENÚ INTERACTIVO DE DETENCIÓN SELECTIVA (`DETENER_DENTISCAN.cmd`)

Al ejecutar `DETENER_DENTISCAN.cmd`, se presenta el menú de apagado selectivo y ordenado:

```text
======================================================================
           DENTISCAN - DETENCION Y ADMINISTRACION DE SERVICIOS        
======================================================================
Seleccione los componentes que desea detener:

  [1] Detener solo Flutter en el emulador
  [2] Detener solo Flutter en el celular fisico
  [3] Cerrar solamente el emulador administrado
  [4] Detener solamente el servicio de IA (:8008)
  [5] Detener Backend y PostgreSQL QA (:8005, :5433)
  [6] Detener el entorno QA completo (IA, Backend, PostgreSQL, Flutter y Emulador)
  [7] Cerrar KeePassXC [Requiere confirmacion expresa]
  [8] Consultar estado actual de los servicios
  [9] Cancelar y salir (Sin realizar cambios)
```

- **Opciones 1 y 2 (Detener Flutter selectivamente):** Finalizan exclusivamente la consola de Flutter vinculada al destino seleccionado por Process ID. **Nunca** cierran procesos de VS Code ni servidores de análisis de Dart.
- **Opción 3:** Envía la señal `adb emu kill` para apagar ordenadamente el emulador.
- **Opción 4:** Finaliza quirúrgicamente el proceso de IA en el puerto 8008.
- **Opción 5:** Ejecuta `docker compose stop` sobre los contenedores QA, preservando la base de datos intacta.
- **Opción 6:** Apaga Flutter, IA, Backend QA y emulador en un solo paso. **Nunca** cierra KeePassXC automáticamente.
- **Opción 7:** Requiere confirmación explícita previa para evitar pérdida de cambios no guardados en la bóveda de claves.

---

## 5. TABLA DE ESTADO Y MONITOREO (`ESTADO_DENTISCAN.cmd`)

Al ejecutar `ESTADO_DENTISCAN.cmd`, se presenta una tabla clara que diferencia herramientas de desarrollo, emuladores y celulares físicos:

```text
======================================================================
             DENTISCAN - ESTADO DEL ENTORNO DE DESARROLLO             
======================================================================
Fecha y Hora : 2026-11-02 06:07:23
Repositorio  : C:\Project\Proyecto_de_tesis_TP1

Componente                   Estado         Puerto         Salud     Detalle                                           
----------                   ------         ------         -----     -------                                           
Docker Engine                Activo         -              OK        Daemon respondiendo                               
PostgreSQL QA                Activo         5433           OK        Healthy (dentiscan_test_db)                       
API Gateway QA               Activo         8005           OK        v1.0.0 - BFF Activo                               
Identity Service QA          Activo         8001 (Int)     OK        Contenedor: dentiscan-identity-test               
Professional Service QA      Activo         8002 (Int)     OK        Contenedor: dentiscan-professional-test           
Clinic Service QA            Activo         8003 (Int)     OK        Contenedor: dentiscan-clinic-test                 
Subscription Service QA      Activo         8004 (Int)     OK        Contenedor: dentiscan-subscription-test           
AI Service (FastAPI)         Activo         8008           OK        YOLO11 Ready | EfficientNet Fail-Closed           
Emulador Android             Conectado      emulator-5554  OK        emulator-5554 (sdk_gphone16k_x86_64) | Reverse Ports: OK
Celular Fisico USB           Conectado      c7cf2194       OK        22101320G (redwood_global) | Reverse Ports: OK    
Flutter (Emulador)           Inactivo       -              -         Sin sesion activa                                 
Flutter (Celular USB)        Inactivo       -              -         Sin sesion activa                                 
KeePassXC                    Cerrado        -              -         Cerrado (Instalado)                               
Pila Principal (:8000/:5432) Detenido       -              -         Pila no activa (Modo QA preferente)               
```

---

## 6. CONECTIVIDAD DE RED: CELULAR FÍSICO Y EMULADOR

### ¿Por qué `10.0.2.2` no sirve para el celular físico?
- `10.0.2.2` es un alias interno del router virtual del emulador Android (QEMU).
- En el teléfono físico conectado por USB, `10.0.2.2` no resuelve a la máquina anfitrión.

### Solución mediante ADB Reverse
El administrador configura puertos inversos específicamente en cada dispositivo mediante ADB:
```powershell
# En el emulador:
adb -s emulator-5554 reverse tcp:8000 tcp:8005
adb -s emulator-5554 reverse tcp:8005 tcp:8005
adb -s emulator-5554 reverse tcp:8008 tcp:8008

# En el celular físico:
adb -s c7cf2194 reverse tcp:8000 tcp:8005
adb -s c7cf2194 reverse tcp:8005 tcp:8005
adb -s c7cf2194 reverse tcp:8008 tcp:8008
```

Con esta configuración:
- La app en el celular físico puede comunicarse con `http://127.0.0.1:8005` (Gateway QA).
- El Gateway QA actúa como BFF seguro y enruta internamente hacia Identity, Professional, Clinic, Subscription y el servicio de IA (:8008).
- **PostgreSQL y la IA no quedan expuestos a puertos públicos de la red Wi-Fi**, manteniendo la seguridad local estricta.

---

## 7. RESOLUCIÓN DE PROBLEMAS FRECUENTES (TROUBLESHOOTING)

### Caso 1: El teléfono aparece como `unauthorized`
- **Causa:** No se aceptó la huella digital RSA de la PC en la pantalla del celular.
- **Solución:** Desbloquee el teléfono y busque el diálogo *«¿Permitir depuración por USB desde esta computadora?»*. Marque la casilla *«Permitir siempre»* y presione *Aceptar*. Luego reintente desde el menú del administrador.

### Caso 2: El teléfono no aparece en la lista (`Desconectado`)
- **Causa:** Cable USB solo de carga, o modo de conexión USB en *«Solo carga»*.
- **Solución:** En el teléfono, deslice hacia abajo la barra de notificaciones, toque la notificación del sistema USB y seleccione *«Transferencia de archivos» (MTP)*. Verifique que `adb devices` liste el serial.

### Caso 3: KeePassXC no se inicia
- **Causa:** Instalación en una ruta no estándar.
- **Solución:** El administrador busca en `C:\Program Files\KeePassXC\KeePassXC.exe` y en el `PATH` del sistema. Si está instalado en otra ruta, agréguela al PATH de Windows.

### Caso 4: El Emulador Android tarda en arrancar (Timeout de inicio)
- **Causa:** En arranques en frío (cold boot) o imágenes API 37 con particiones de 6GB, QEMU puede tomar entre 120 y 240 segundos en inicializar la aceleración gráfica, el kernel y el Package Manager.
- **Solución Implementada:**
  1. El administrador dispone de un timeout ampliado a **300 segundos** (5 minutos) con comprobación cada 5 segundos.
  2. Muestra el estado exacto en tiempo real (`offline`, `boot_completed`, `Package Manager`).
  3. Si transcurren los 300s y el proceso sigue vivo, ofrece una extensión de 120s adicionales sin cancelar abruptamente.
  4. Si el emulador ya está activo, lo detecta y reutiliza en 0 segundos sin iniciar instancias duplicadas.

---

## 8. REFERENCIA DE COMANDOS CLI (POWERSHELL AVANZADO)

```powershell
# Iniciar solo Backend QA + IA
powershell -ExecutionPolicy Bypass -File scripts/dev/Start-DentiScan.ps1 -Action QA -NonInteractive

# Iniciar Flutter en el emulador
powershell -ExecutionPolicy Bypass -File scripts/dev/Start-DentiScan.ps1 -Action Emulator -NonInteractive

# Iniciar Flutter en el celular fisico
powershell -ExecutionPolicy Bypass -File scripts/dev/Start-DentiScan.ps1 -Action Device -NonInteractive

# Abrir KeePassXC
powershell -ExecutionPolicy Bypass -File scripts/dev/Start-DentiScan.ps1 -Action KeePassXC -NonInteractive

# Detener solo Flutter en el celular fisico
powershell -ExecutionPolicy Bypass -File scripts/dev/Stop-DentiScan.ps1 -Action FlutterDevice -NonInteractive

# Detener solo Flutter en el emulador
powershell -ExecutionPolicy Bypass -File scripts/dev/Stop-DentiScan.ps1 -Action FlutterEmulator -NonInteractive

# Validar sintaxis AST de todos los scripts
powershell -ExecutionPolicy Bypass -File scripts/dev/Test-DentiScanSyntax.ps1
```

---

## 9. RESUMEN DE ARCHIVOS DEL SISTEMA

| Ruta del Archivo | Tipo | Propósito |
| :--- | :--- | :--- |
| `INICIAR_DENTISCAN.cmd` | Batch / CMD | Acceso directo raíz: Menú de inicio de 7 opciones |
| `DETENER_DENTISCAN.cmd` | Batch / CMD | Acceso directo raíz: Menú de apagado selectivo de 9 opciones |
| `ESTADO_DENTISCAN.cmd` | Batch / CMD | Acceso directo raíz: Tabla consolidada de diagnóstico |
| `scripts/dev/Start-DentiScan.ps1` | PowerShell 5.1+ | Orquestador de arranque, reuso de servicios y lanzamiento Flutter |
| `scripts/dev/Stop-DentiScan.ps1` | PowerShell 5.1+ | Orquestador de detención selectiva y no destructiva |
| `scripts/dev/Get-DentiScanStatus.ps1` | PowerShell 5.1+ | Diagnóstico preciso de emulador, celular USB, IA y KeePassXC |
| `scripts/dev/Test-DentiScanSyntax.ps1` | PowerShell 5.1+ | Validador sintáctico AST de los scripts del proyecto |
| `scripts/dev/DentiScanCommon.psm1` | Módulo PowerShell | Descubrimiento de dispositivos ADB, KeePassXC, health checks y estado |
| `.dentiscan_state/state.json` | JSON (Ignorado) | Registro de PIDs gestionados de Flutter, IA y pila activa |
| `logs/ai_service*.log` | Log (Ignorado) | Salida estándar y de errores del servicio de IA |
| `docs/dev/GUIA_ADMINISTRADOR_DENTISCAN.md` | Markdown | Esta documentación oficial de administración |
