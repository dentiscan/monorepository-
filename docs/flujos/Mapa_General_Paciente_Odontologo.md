# Mapa general de flujos por rol (resumen documental)

**Importante:** mapa de alto nivel sintetizado de `Flujos_Odontologo_Paciente_Plataforma_Odontologica.md`. La secuencia visual detallada debe contrastarse con la página Figma actualizada; no implica que todos los pasos ya tengan enlaces y criterios implementados.

## Odontólogo

```mermaid
flowchart TD
    A[Registro profesional HU0002] --> B[Identidad + clínica + plan]
    B --> C[Autenticación HU0004]
    C --> D[Panel clínico]
    D --> E[Gestión de pacientes]
    E --> F[Asociar y cargar radiografía panorámica]
    F --> G[Análisis de IA / futura inferencia real]
    G --> H[Revisión y validación odontológica]
    H --> I[Odontograma y tratamientos]
    I --> J[Presupuesto / plan y reporte]
    J --> K[Chat con el paciente]
    D --> L[Agenda y citas]
    D --> M[Pagos y suscripciones]
```

## Paciente

```mermaid
flowchart TD
    A[Registro y/o vinculación a clínica] --> B[Autenticación]
    B --> C[Inicio del paciente]
    C --> D[Captura fotográfica intraoral]
    D --> E[Evaluación preliminar]
    E --> F[Compartir con odontólogo]
    C --> G[Escaneos / radiografías / historial]
    C --> H[Chat con odontólogo]
    H --> I[Recepción y aceptación de presupuesto]
    I --> J[Pagos y seguimiento]
    C --> K[Agenda / reservas]
```

## Prioridad actual

Primero HU0002. **No implementar el resto del mapa** sin avanzar de checkpoint y validar las historias con el Excel completo.
