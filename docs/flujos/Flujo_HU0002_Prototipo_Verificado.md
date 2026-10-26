> **DOCUMENTO HISTÓRICO / SECUNDARIO:** Esta inspección corresponde a la página `PROTOTIPO` (`1756:2`), pero la fuente principal que pide el usuario es **EXPORTACIONES** (`1984:292`). Para la implementación leer **`Flujo_HU0002_Exportaciones_Verificado.md`**.

# HU0002 — Flujo REAL observado en el prototipo Figma

**Fecha de extracción:** 22 octubre 2026 · referencia actualizada `1984:292`  
**Fuente de navegación:** página [PROTOTIPO](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-2).  
**Historia de referencia:** `HU0002` del Excel original.

## Flujo principal verificado (acciones clicables en el prototipo)

```mermaid
flowchart TD
    LOGIN["O-001 · Acceso del odontólogo"] -->|"Registrarse como Odontólogo"| REG["O-015 · Registra tu Clínica"]
    REG -->|"Crear Cuenta de Odontólogo"| TRIAL["O-126 · Periodo de prueba"]
    REG -->|"Selector de ubicación / clínica"| CONF["O-103 · Configurar clínica"]
    CONF -->|"Seleccionar ubicación"| MAP["O-029 · Consultorio Toñodent / mapa"]
    CONF -->|"Editar horario"| HOURS["O-128 · Horario de atención"]
    HOURS -->|"Aplicar horario"| SAVED["O-129 · Clínica actualizada"]
    CONF -->|"Guardar configuración"| SAVED
    LOGIN -->|"Log In"| DASH["O-005 · Panel clínico"]
```

## Conexiones de Figma confirmadas

| Origen | Acción observable | Destino | Estado |
|---|---|---|---|
| [O-001](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-9827) | Registrarse como Odontólogo | [O-015](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-10958) | Enlace de prototipo verificado |
| [O-015](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-10958) | Crear Cuenta de Odontólogo | [O-126](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24940) | Enlace de prototipo verificado |
| [O-015](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-10958) | Selector de ubicación | [O-103](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24536) | Enlace de prototipo verificado |
| [O-103](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24536) | Seleccionar ubicación | [O-029](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-19135) | Enlace de prototipo verificado |
| [O-103](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24536) | Editar horario | [O-128](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24991) | Enlace de prototipo verificado |
| [O-103](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24536) | Guardar configuración | [O-129](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-25009) | Enlace de prototipo verificado |
| [O-128](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-24991) | Aplicar horario | [O-129](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-25009) | Enlace de prototipo verificado |
| [O-001](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-9827) | Log In | [O-005](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-10030) | Enlace de prototipo verificado; **sin autenticación real en Figma** |

## Pantallas alternativas existentes (no observadas como ramas del botón Crear Cuenta)

- [O-046 · Validación profesional](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-20675): “El número de colegiatura no es válido”; su botón **Corregir COP** retorna a O-015.
- [O-047 · Datos de la clínica](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1756-20719): advierte que falta nombre, ubicación u horario; **Completar clínica** retorna a O-015.

### Observaciones que deben resolverse en Flutter

1. El botón **Crear Cuenta** de O-015 lleva siempre a **O-126** como prototipo estático; no se observó validación condicional integrada en ese botón. El desarrollo real debe **bloquear el registro** y presentar los errores cuando falle algún criterio.
2. O-126 muestra el ejemplo “Mes 2 de 6 / 4 meses restantes”, pero una **cuenta recién creada** requiere calcular el periodo de prueba desde su fecha real de activación. No suponer que el texto del mockup representa el primer día.
3. La pantalla de mapa **O-029** representa el consultorio. Comprobar con el usuario si se necesita selección interactiva de coordenadas durante el alta; las coordenadas deben guardarse efectivamente en PostgreSQL.
4. La creación de cuenta, perfil, clínica y periodo de prueba debe ser coherente ante errores parciales entre **microservicios independientes**; un enlace de Figma no acredita que se hayan creado registros.
5. Los ejemplos de nombre, COP, correo y dirección de Figma son datos ficticios ilustrativos, nunca valores fijos a registrar.

**Criterio de completitud:** la HU0002 se considera completada solo cuando los cuatro criterios del Excel están implementados y probados en Flutter + API Gateway + microservicios + PostgreSQL, no por la navegación visual.
