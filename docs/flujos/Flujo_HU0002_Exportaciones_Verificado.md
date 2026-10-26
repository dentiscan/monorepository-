# HU0002 — Navegación verificada en EXPORTACIONES (Figma)

**Fuente principal real:** https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-292

Este documento sustituye la referencia anterior a la página PROTOTIPO como fuente de navegación para HU0002. Los botones de los nodos citados **sí contienen reacciones ON_CLICK reales**, verificadas por inspección directa.

## Diagrama de las conexiones verificadas

```mermaid
flowchart TD
    A["O-001 Acceso odontólogo 1"] -->|"Registrarse como Odontólogo"| B["O-015 Registra tu Clínica 2"]
    B -->|"Consentimiento informado"| C["O-015 Registra tu Clínica 1"]
    B -->|"Seleccionar ubicación"| D["O-029 Consultorio 1"]
    B -->|"Horario de atención"| E["Horarios Mobile 1"]
    C -->|"Seleccionar ubicación"| D
    C -->|"Horario de atención"| E
    D -->|"Editar ubicación/horarios"| B
    E -->|"Guardar horarios"| B
    B -->|"Crear cuenta"| F["O-126 Periodo de prueba 1"]
    C -->|"Crear cuenta"| F
    F -->|"Botón continuar / crear cuenta"| G["O-005 Panel clínico 1"]
    A -->|"Log In"| G
    H["O-046 Validación profesional 1"] -->|"Corregir COP"| B
    I["O-047 Datos de clínica 1"] -->|"Completar clínica"| B
```

## Tabla de destinos de botones (comprobados)

| Origen | Botón | Destino |
|---|---|---|
| `1984:54726` O-001 Acceso 1 | `register-dentist-button` | `1984:54826` O-015 Registro 2 |
| `1984:54826` O-015 Registro 2 | `Consentimiento informado` | `1984:54933` O-015 Registro 1 |
| `1984:54826` O-015 Registro 2 | `selector-pill` | `1984:55199` O-029 Consultorio 1 |
| `1984:54826` O-015 Registro 2 | `input-box` | `1984:55333` Horarios 1 |
| `1984:54826` O-015 Registro 2 | `crear-cuenta-btn` | `1984:55322` O-126 Periodo de prueba 1 |
| `1984:54933` O-015 Registro 1 | `selector-pill` | `1984:55199` O-029 Consultorio 1 |
| `1984:54933` O-015 Registro 1 | `input-box` | `1984:55333` Horarios 1 |
| `1984:54933` O-015 Registro 1 | `crear-cuenta-btn` | `1984:55322` O-126 Periodo de prueba 1 |
| `1984:55199` O-029 Consultorio 1 | `Editar ubicación u horarios` | `1984:54826` Registro 2 |
| `1984:55333` Horarios 1 | `Guardar Horarios` | `1984:54826` Registro 2 |
| `1984:55322` O-126 Periodo de prueba 1 | `crear-cuenta-btn` | `1984:49495` O-005 Panel clínico 1 |
| `1984:54726` O-001 Acceso 1 | `login-button` | `1984:49495` O-005 Panel clínico 1 |
| `1984:55225` O-046 Validación COP 1 | `Corregir COP` | `1984:54826` Registro 2 |
| `1984:55269` O-047 Datos de clínica 1 | `Completar clínica` | `1984:54826` Registro 2 |

## Importante: limitaciones del prototipo y pendientes reales

- El clic de **Crear Cuenta** va directamente a «Periodo de prueba», sin condicionar el paso a que el COP/clínica sean válidos. Las pantallas de error `O-046` y `O-047` existen y poseen enlaces de retorno, pero **no se observó una rama condicional desde el botón Crear Cuenta a esos errores**. La app Flutter debe implementarla de acuerdo con el Excel.
- `O-015` versiones 1 y 2 **son variantes conectadas del mismo formulario**: no implementarlas como registros separados. Conservar el estado del formulario al navegar a mapa, horario o consentimiento.
- En `O-126`, el control que lleva al panel se identifica también como `crear-cuenta-btn`. Revisar el texto final de ese botón, pues crear el usuario por segunda vez sería un error.
- En la aplicación real, el periodo de prueba debe activarse en el backend con fechas reales, no por el mero salto visual de Figma. Los ejemplos del mockup son ilustrativos.
- No confundir el sufijo `1`, `2`, etc. de las pantallas con ID HU o sprint. La página está dividida para favorecer visualización, pero los enlaces pueden saltar de un grupo a otro.

**Estado del documento:** auditoría parcial **de HU0002** en la página EXPORTACIONES; no auditoría exhaustiva de todos los 404 marcos.
