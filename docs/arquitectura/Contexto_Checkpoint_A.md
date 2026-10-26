# Contexto de desarrollo de DentiScan para Antigravity

## Objetivo inmediato

Iniciar proyecto nuevo **sin reutilizar el código antiguo** dentro de `C:\Project\Proyecto_de_tesis_TP1`, preservando el `frontend/` Flutter ya creado y la carpeta `base_de_datos/`. El sistema debe desarrollar inicialmente solo la **HU0002 Registro del odontólogo**.

## Restricciones arquitectónicas innegociables

- Flutter + Dart (Android, iOS y Web).
- **Microservicios reales**, no monolito: FastAPI por dominio, contenedores propios, API independiente y propiedad de datos.
- PostgreSQL en Docker Compose, esquemas o bases propiedad de cada servicio y migraciones independientes; sin consultas ni claves foráneas cruzadas.
- Primera etapa de negocio: Identity, Professional, Clinic y Subscription coordinados por un componente de registro/gateway.
- Desarrollo 100 % local ahora, con configuración portable; futura nube requerirá infraestructura específica.
- Primera entrega: **Checkpoint A**, inspección y diseño, sin programar. Esperar autorización para Checkpoint B.
- Sin IA real, pagos reales ni integración clínica externa durante el registro profesional.

## Qué fuente prevalece

1. **Excel de 64 HU y 256 criterios:** verdad funcional.
2. **Figma actualizado:** verdad visual y de navegación (ver `figma/README_FIGMA.md`).
3. **Documentos del proyecto:** contexto y procesos (algunos pueden haber quedado anteriores a Figma).
4. **Decisiones técnicas pendientes:** explícitas, no inventadas.

## Preparación actual confirmada por el usuario

- Flutter SDK 3.44.1 / Dart 3.12.1; Flutter ejecutado en Chrome y emulador Android.
- APK debug generado correctamente.
- Docker Engine 29.6.2, Docker Compose v5.3.1; `hello-world` exitoso.
- PostgreSQL aún por configurar.

## Entrega exigida en Checkpoint A

Arquitectura, límites de servicios, esquemas PostgreSQL, diagrama de secuencia del registro, contratos API, manejo de fallos/idempotencia, estructura de repositorio, configuración Compose prevista y plan de pruebas de HU0002; **no implementar** hasta aprobación.

## Advertencias de Figma

La página **EXPORTACIONES** contiene los flujos separados y botones enlazados; revisar `flujos/Flujo_HU0002_Exportaciones_Verificado.md`. Existe `O-046` para error COP y `O-047` para clínica incompleta, pero su conexión condicional con el botón Crear Cuenta no está constatada.
