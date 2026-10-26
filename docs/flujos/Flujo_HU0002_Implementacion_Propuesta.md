# HU0002 — Flujo FUNCIONAL propuesto para la aplicación real

Este documento es una **propuesta de implementación**, diferenciada del flujo de navegación observado en Figma. No se ha implementado código.

```mermaid
flowchart TD
    A["O-001 · Acceso"] -->|"Registrar odontólogo"| B["O-015 · Formulario profesional + clínica"]
    B --> C{"¿Campos y consentimiento válidos?"}
    C -->|"COP inválido"| X["O-046 · Mensaje COP inválido"]
    X --> B
    C -->|"Clínica, ubicación u horario incompletos"| Y["O-047 · Datos de clínica faltantes"]
    Y --> B
    C -->|"Otros errores (correo duplicado, formato, archivo)"| Z["Errores específicos en formulario"]
    Z --> B
    C -->|"Correcto"| D["Gateway · Solicitud idempotente de registro"]
    D --> E["Identity Service · Cuenta pendiente"]
    E --> F["Professional Service · Perfil y COP"]
    F --> G["Clinic Service · Clínica, ubicación, horarios"]
    G --> H["Subscription Service · Prueba configurada"]
    H --> I{"¿Proceso completo y consistente?"}
    I -->|"No"| J["Recuperación / compensación / reintento seguro"]
    J --> D
    I -->|"Sí"| K["Cuenta activa + O-126 · Prueba (datos reales)"]
    K --> L["Inicio de sesión mínimo del odontólogo"]
    L --> M["O-005 · Dashboard profesional mínimo"]
```

## Servicios participantes para esta primera entrega

| Servicio | Propiedad exclusiva de datos | Responsabilidad |
|---|---|---|
| Identity | `identity` (PostgreSQL) | Email único, hash contraseña, cuenta pendiente/activa, autenticación |
| Professional | `professional` | Identidad profesional, COP, credenciales y estado de verificación |
| Clinic | `clinic` | Clínica, dirección, ubicación, días y horarios, relación lógica con profesional |
| Subscription | `subscription` | Fecha de inicio y fin, estado y plan de prueba configurable |
| Gateway / registro | Sin acceso SQL cruzado | Exposición de API y coordinación fiable del alta (idempotencia, compensación) |

**Arquitectura requerida por el usuario:** microservicios reales (cada uno en contenedor propio) con esquemas PostgreSQL bajo propiedad exclusiva. No monolito. Inicialmente Docker Compose local; portabilidad de imágenes a la nube con configuración de infraestructura aparte.

## Pruebas mínimas por los cuatro criterios

1. Alta completa: crea cuenta, perfil, clínica y suscripción de prueba; permite acceder después.
2. COP inválido: bloquea el alta y muestra el error; la cuenta no se activa.
3. Nombre, dirección, latitud/longitud y horarios de clínica se guardan y se recuperan desde Clinic Service.
4. Odontólogo recién registrado inicia sesión y ve dashboard mínimo y funcionalidades acordes al plan.
5. Pruebas adicionales: correo duplicado, fallo parcial entre servicios, idempotencia, reinicio Docker, seguridad de contraseñas, archivos de credenciales permitidos.

**Pendiente de acuerdo:** formato COP, método de validación profesional, duración del plan de prueba, reglas de carga de credenciales y estrategia de ubicación en mapa. Esas decisiones deben confirmarse antes de programar.
