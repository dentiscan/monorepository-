# PROTOCOLO PERMANENTE DE GOBERNANZA Y GESTIÓN DE CREDENCIALES — DENTISCAN

## 1. MANDATO SUPREMO DE SEGURIDAD (CERO TEXTO PLANO)
- NUNCA imprimir, registrar, sugerir ni solicitar contraseñas o secretos en texto plano dentro de conversaciones, archivos Markdown, código fuente, scripts de prueba, logs o commits de Git.
- **Bóveda oficial exclusiva de DentiScan:** C:\Project\DentiScan_Secure\DentiScan_Credenciales.kdbx.
- KeePassXC es el ÚNICO almacén y gestor soberano de contraseñas, tokens y secretos del proyecto DentiScan.
- La bóveda cifrada pertenece exclusivamente al usuario, quien la desbloquea y administra personalmente. Antigravity NUNCA intentará abrirla, desbloquearla, leerla por fuerza bruta ni acceder a la contraseña maestra.

## 2. INVENTARIO CENTRALIZADO PERSISTENTE (EXCEL EXTERNO)
- **Ubicación oficial:** C:\Project\DentiScan_Secure\INVENTARIO_CREDENCIALES_DENTISCAN.xlsx
- **Herramientas de gestión:** C:\Project\DentiScan_Secure\manage_credentials_inventory.py y lanzador INVENTARIO_CREDENCIALES.cmd.
- La carpeta C:\Project\DentiScan_Secure\ permanece estrictamente FUERA del repositorio Git.
- Estructura obligatoria de 4 hojas:
  1. Inventario de Credenciales: Registro de todas las cuentas y servicios (IDs CRED-XXX, entorno, fechas, estado KeePassXC).
  2. Historial de Cambios: Auditoría cronológica de altas, modificaciones, reseteos y bajas con responsables.
  3. Pendientes de KeePassXC: Registro de elementos pendientes de creación, actualización o rotación en la bóveda.
  4. Verificación de Accesos: Evidencia objetiva de pruebas de conectividad y endpoints de salud sin secretos.

## 3. LOS 10 PRINCIPIOS DE OPERACIÓN SOBRE CREDENCIALES
1. **Historial sin texto plano:** Mantener el Excel de inventario como historial de auditoría, sin contraseñas en texto plano.
2. **Bóveda cifrada exclusiva:** Utilizar DentiScan_Credenciales.kdbx para las credenciales reales de odontólogos, pacientes, PostgreSQL, FastAPI, JWT, Firebase, Culqi, Mercado Pago y microservicios.
3. **Guía en alta de cuentas:** Al crear una cuenta, guiar al usuario para guardar su usuario y contraseña real en KeePassXC.
4. **Actualización con historial:** Al cambiar una contraseña, actualizar con el usuario la entrada correspondiente, conservando el historial en KeePassXC (pestaña Historial).
5. **Procedimiento de baja:** Al eliminar o revocar una cuenta, registrar el evento en Excel y solicitar autorización previa antes de archivar su entrada en KeePassXC. NUNCA eliminar entradas de la bóveda sin autorización expresa.
6. **Contraseña maestra inaccesible:** Nunca solicitar, almacenar ni conocer la contraseña maestra de la bóveda.
7. **No modificación automática:** No modificar automáticamente el archivo .kdbx sin autorización y supervisión directa del usuario.
8. **Cero fugas de secretos:** No guardar secretos en logs, scripts, archivos temporales ni Git.
9. **Trazabilidad estricta:** Mantener la referencia bidireccional entre cada ID del Excel (CRED-XXX) y el título de su entrada correspondiente en KeePassXC ([CRED-XXX] ...).
10. **Confirmación obligatoria:** No declarar una credencial como guardada hasta que el usuario confirme explícitamente que la bóveda cifrada fue guardada en disco (Ctrl+S).

## 4. PROCEDIMIENTO OBLIGATORIO DE 9 PASOS ANTE CUALQUIER OPERACIÓN
Cada vez que el agente cree, modifique, restablezca, desactive o audite una credencial en DentiScan:
1. **Verificar:** Comprobar la existencia previa en el inventario Excel antes de actuar (INVENTARIO_CREDENCIALES.cmd status).
2. **Autorización:** Solicitar autorización previa y explícita al usuario indicando el impacto y la cuenta objetivo.
3. **Ejecutar cambio mínimo:** Aplicar únicamente la operación autorizada (nunca modificar otras cuentas ni bases no solicitadas).
4. **Actualizar Excel:** Registrar la credencial en Inventario de Credenciales y/o actualizar fechas de modificación.
5. **Registrar Historial:** Agregar el evento correspondiente en Historial de Cambios con motivo técnico (log-change).
6. **Instruir en KeePassXC:** Indicar con precisión al usuario:
   - Nombre y ruta exacta de la entrada en el árbol DentiScan — Tesis (ej: DentiScan — Tesis / 01 — Usuarios QA / [CRED-001] ...).
   - Servicio, usuario, URL y campos correspondientes.
   - De dónde tomar el secreto de forma segura (variables .env protegidas o generador propio de contraseñas de KeePassXC).
7. **Esperar confirmación:** Solicitar al usuario que guarde la bóveda (Ctrl+S) y confirme explícitamente el guardado.
8. **Registrar estado final:** Tras la confirmación del usuario, marcar la credencial como confirmada mediante python C:\Project\DentiScan_Secure\manage_credentials_inventory.py confirm <CRED-ID>.
9. **Verificar acceso:** Probar el acceso o servicio sin exponer secretos y registrar en Verificación de Accesos (log-verif).

## 5. REGLA PERMANENTE DE MANTENIMIENTO AUTOMÁTICO DE CUENTAS QA EN EXCEL LOCAL
- **Archivo oficial y único de inventario QA:** C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx (estrictamente fuera del repositorio Git).
- **Columnas obligatorias (7):** ID | Nombre | Rol | Correo | Contraseña actual | Estado | Tipo de cuenta.
- **Alcance completo:** 100% de las cuentas registradas en PostgreSQL QA (dentiscan_test_db:5433).

### Procedimiento Permanente de Mantenimiento (12 Reglas Obligatorias):
1. **ALTA (Creación):** Al crear una cuenta ficticia QA, agregar inmediatamente una fila con su ID (CRED-XXX o USR-<UUID[:8]>), nombre, rol, correo, contraseña vigente, estado (Activo (Login 200 OK)) y tipo de cuenta.
2. **CAMBIO DE CONTRASEÑA:** Al cambiar una contraseña, actualizar la celda «Contraseña actual» de esa misma cuenta sin duplicar filas.
3. **MODIFICACIÓN DE PERFIL:** Si se modifica el correo, nombre o rol, actualizar los campos correspondientes de la cuenta.
4. **BAJA O DESACTIVACIÓN:** Si se desactiva o elimina una cuenta, actualizar su estado a «Inactiva», «Revocada» o «Eliminada». Conservar el registro histórico en el Excel, pero limpiar la celda de contraseña vigente (asignar Revocada o No disponible (eliminada)) para evitar su reutilización accidental.
5. **SINCRONIZACIÓN REAL:** Toda contraseña registrada debe coincidir con la realmente vigente en el backend QA (Argon2id). Comprobar el inicio de sesión real en Gateway QA (http://localhost:8005/api/v1/auth/login) cuando corresponda.
6. **SIN CONTRASEÑAS ARBITRARIAS:** No cambiar contraseñas solo para rellenar filas. Cuando una contraseña no esté disponible (ej. fixtures), registrar No disponible (hash).
7. **PRESERVACIÓN HISTÓRICA:** Mantener el inventario completo sincronizado con PostgreSQL QA sin borrar registros históricos existentes.
8. **TRAZABILIDAD Y GOBERNANZA:** Aplicar obligatoriamente esta regla en todas las tareas futuras de Antigravity.
9. **ARCHIVO ÚNICO:** No crear otros archivos Excel ni duplicar el sistema de gestión.
10. **AISLAMIENTO ABSOLUTO Y CERO FUGA:** Nunca subir este archivo a GitHub ni incluir contraseñas personales, base de datos principal (dentiscan_db), PostgreSQL superadmin, JWT o pasarelas de pago.
11. **CONTROL DE CONCURRENCIA Y RESPALDO:** Generar una copia de seguridad fechada en C:\Project\DentiScan_Secure\backups\ antes de cualquier modificación y comprobar que el archivo no esté bloqueado por Excel GUI.
12. **INFORME DE CIERRE OBLIGATORIO:** Al finalizar cualquier tarea que afecte cuentas QA, informar explícitamente cuántas cuentas fueron creadas, modificadas, desactivadas o eliminadas, y confirmar que el Excel fue actualizado.
