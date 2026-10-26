# Flujos funcionales — Plataforma Odontológica con IA

> Documento de referencia del proyecto para mantener organizados los recorridos principales del **Odontólogo** y del **Paciente**.

---

## 1. Visión general

La plataforma permite gestionar el flujo odontológico desde el registro de usuarios hasta el seguimiento del tratamiento.

Los dos actores principales son:

- **Odontólogo**
- **Paciente**

Los módulos principales del sistema son:

1. Autenticación y recuperación de acceso
2. Gestión de pacientes
3. Evaluación fotográfica preliminar
4. Radiografías panorámicas
5. Análisis mediante Inteligencia Artificial
6. Validación clínica del odontólogo
7. Odontograma
8. Plan de tratamiento
9. Presupuesto
10. Historial clínico
11. Chat
12. Agenda y citas
13. Pagos
14. Suscripción del odontólogo

---

# 2. Flujo del Odontólogo

## 2.1 Registro del odontólogo

### Objetivo
Crear una cuenta profesional y asociarla a una clínica.

### Flujo

1. El odontólogo abre la aplicación.
2. Selecciona **Registrarse**.
3. Registra sus datos personales.
4. Registra su número de colegiatura / **COP**.
5. Registra los datos de su clínica.
6. Registra la ubicación de la clínica.
7. Configura información básica como horario de atención.
8. Registra correo electrónico y contraseña.
9. El sistema valida la información.
10. Se crea la cuenta profesional.
11. Se activa el periodo o plan de prueba correspondiente.
12. El odontólogo accede al panel principal.

---

## 2.2 Inicio de sesión

1. El odontólogo ingresa su correo.
2. Ingresa su contraseña.
3. El sistema valida las credenciales.
4. Si son correctas, accede al **Dashboard**.
5. Si olvidó la contraseña:
   - Solicita recuperación.
   - El sistema envía un código OTP al correo.
   - Ingresa el código OTP.
   - Define una nueva contraseña.
   - Recupera el acceso.

---

## 2.3 Dashboard del odontólogo

Desde el panel principal puede acceder a:

- Inicio
- Agenda
- Pacientes
- Pagos
- Ajustes
- Notificaciones
- Búsqueda de pacientes
- Filtros de pacientes

---

## 2.4 Gestión de pacientes

1. El odontólogo ingresa al módulo **Pacientes**.
2. Busca al paciente mediante el directorio.
3. Selecciona al paciente.
4. El sistema muestra su perfil clínico.

El perfil puede contener:

- Datos personales
- Próxima cita
- Historial clínico
- Fotografías intraorales
- Radiografías panorámicas
- Evaluaciones anteriores
- Odontograma
- Planes de tratamiento
- Presupuestos
- Pagos
- Chat
- Evolución clínica

---

## 2.5 Carga de radiografía panorámica

1. El odontólogo selecciona un paciente.
2. Ingresa al módulo de radiografías.
3. Selecciona **Subir radiografía panorámica**.
4. Selecciona el archivo desde su dispositivo.
5. El sistema asocia la radiografía al paciente.
6. Antes del procesamiento, el sistema elimina o anonimiza los metadatos sensibles.
7. La radiografía queda preparada para análisis.

---

## 2.6 Análisis de radiografía mediante IA

1. El odontólogo selecciona la radiografía.
2. Presiona **Analizar con Inteligencia Artificial**.
3. El sistema envía la imagen al modelo de IA.
4. La IA procesa la radiografía.
5. El sistema identifica posibles lesiones cariosas.
6. Para cada hallazgo puede presentar:
   - Pieza dental.
   - Localización.
   - Clasificación de severidad.
   - Porcentaje de confianza o precisión.
   - Región señalada.
7. El sistema genera un mapa de calor.
8. Se muestran los resultados al odontólogo.

---

## 2.7 Validación clínica de resultados

La IA genera una predicción, pero el odontólogo mantiene la decisión clínica final.

El odontólogo puede:

1. Revisar cada hallazgo.
2. Hacer zoom sobre la radiografía.
3. Activar o revisar el mapa de calor.
4. Revisar el porcentaje de confianza.
5. Confirmar una detección.
6. Editar una detección.
7. Descartar un falso positivo.
8. Agregar manualmente una lesión omitida por la IA.
9. Modificar la clasificación de severidad.
10. Asociar la lesión con la pieza dental correspondiente.

Después de la revisión:

11. El odontólogo confirma los hallazgos definitivos.
12. El sistema guarda:
   - Predicción original de la IA.
   - Corrección realizada por el odontólogo.
   - Resultado clínico definitivo.
13. Los hallazgos confirmados se reflejan en el odontograma.

---

## 2.8 Odontograma

1. El sistema presenta el odontograma del paciente.
2. Las lesiones detectadas y confirmadas quedan asociadas a las piezas dentales.
3. El odontólogo puede:
   - Agregar hallazgos.
   - Editar hallazgos.
   - Eliminar hallazgos incorrectos.
   - Seleccionar piezas dentales.
   - Asociar tratamientos.
4. El odontograma actualizado se guarda en el historial.

---

## 2.9 Plan de tratamiento

1. El odontólogo selecciona una lesión validada.
2. Selecciona un procedimiento clínico.
3. Asocia el procedimiento a la pieza dental.
4. Puede agregar una nota clínica.
5. Define o consulta el precio del procedimiento.
6. Repite el proceso para las demás lesiones.
7. El sistema consolida los procedimientos.
8. Se genera el plan de tratamiento.

---

## 2.10 Presupuesto

1. El sistema toma los procedimientos seleccionados.
2. Obtiene el precio de cada procedimiento.
3. Calcula el costo total.
4. El odontólogo revisa el presupuesto.
5. Puede ajustar los precios cuando corresponda.
6. Aprueba el presupuesto.
7. El sistema genera el documento correspondiente.
8. El presupuesto puede ser:
   - Enviado al paciente.
   - Compartido mediante chat.
   - Exportado.
   - Guardado en el historial clínico.

---

## 2.11 Historial clínico

El odontólogo puede revisar:

- Radiografías anteriores.
- Fotografías intraorales.
- Evaluaciones preliminares.
- Resultados de IA.
- Hallazgos confirmados.
- Odontogramas.
- Tratamientos.
- Presupuestos.
- Pagos.
- Citas.
- Evolución de lesiones.

Esto permite comparar la progresión de la salud bucal del paciente a través del tiempo.

---

## 2.12 Chat con el paciente

1. El odontólogo abre el perfil del paciente.
2. Ingresa al chat.
3. Puede enviar mensajes seguros.
4. Puede realizar seguimiento remoto.
5. Puede compartir información relacionada con:
   - Evaluaciones.
   - Radiografías.
   - Tratamientos.
   - Presupuestos.
   - Indicaciones.
   - Citas.
   - Pagos.

---

## 2.13 Agenda y citas

1. El odontólogo abre el módulo **Agenda**.
2. Selecciona una fecha.
3. Registra una nueva cita.
4. Selecciona al paciente.
5. Define fecha y hora.
6. Registra el motivo.
7. Guarda la cita.
8. La cita queda visible en el calendario.
9. El paciente puede visualizar la próxima cita.

---

## 2.14 Gestión de precios

1. El odontólogo accede a configuración o catálogo de procedimientos.
2. Consulta los procedimientos disponibles.
3. Actualiza el precio de cada procedimiento.
4. Guarda los cambios.
5. Los nuevos presupuestos utilizan las tarifas actualizadas.

---

## 2.15 Suscripción del odontólogo

El odontólogo puede:

1. Consultar el plan actual.
2. Visualizar los días restantes.
3. Revisar planes mensuales disponibles.
4. Seleccionar un plan.
5. Realizar el pago.
6. Activar o renovar la suscripción.
7. Recibir un comprobante electrónico.

Si la suscripción caduca:

8. El sistema puede restringir determinadas funciones.
9. El odontólogo mantiene acceso de lectura a sus expedientes.
10. Puede regularizar el pago para recuperar las funciones completas.

---

# 3. Flujo del Paciente

## 3.1 Registro del paciente

El paciente puede registrarse directamente o mediante una invitación/código del odontólogo.

### Registro normal

1. El paciente abre la aplicación.
2. Selecciona **Registrarse**.
3. Ingresa sus datos personales.
4. Registra correo.
5. Registra teléfono.
6. Define contraseña.
7. El sistema crea la cuenta.
8. Accede a la plataforma.

### Registro mediante código o QR

1. El paciente selecciona **Entrar con código / QR**.
2. Escanea el QR o introduce el código proporcionado por el odontólogo.
3. Registra sus datos.
4. El sistema vincula al paciente con la clínica u odontólogo correspondiente.
5. Se crea la cuenta.

---

## 3.2 Inicio de sesión

1. Ingresa correo.
2. Ingresa contraseña.
3. El sistema valida las credenciales.
4. Accede al Home del paciente.

Si olvida la contraseña:

5. Solicita recuperación.
6. Recibe un código OTP.
7. Ingresa el código.
8. Registra una nueva contraseña.

---

## 3.3 Home del paciente

El paciente puede visualizar:

- Estado general de salud bucal.
- Notificaciones.
- Acciones requeridas.
- Próximas citas.
- Mis escaneos.
- Historial.
- Chat.
- Tratamientos.
- Presupuestos.
- Pagos.

---

## 3.4 Evaluación fotográfica preliminar

1. El paciente selecciona realizar una nueva evaluación.
2. La aplicación muestra una guía.
3. El paciente sigue las instrucciones.
4. Captura fotografías intraorales.

El flujo puede incluir:

- Fotografía frontal.
- Fotografía superior.
- Fotografía inferior.

5. El sistema valida las fotografías.
6. Si alguna imagen no cumple con los requisitos, solicita repetirla.
7. Las imágenes válidas son procesadas.
8. El sistema genera una evaluación preliminar.

---

## 3.5 Resultados de la evaluación preliminar

El paciente puede visualizar:

- Posibles hallazgos.
- Indicadores de salud oral.
- Recomendaciones.
- Imágenes procesadas.
- Porcentaje o indicador de detección cuando aplique.

Después:

1. El paciente puede guardar el resultado.
2. Puede repetir las fotografías.
3. Puede enviar la evaluación a su clínica u odontólogo.
4. La evaluación queda almacenada en su historial.

> Esta evaluación es preliminar y no reemplaza el diagnóstico clínico realizado por el odontólogo.

---

## 3.6 Mis escaneos / Historial de imágenes

El paciente puede consultar:

- Evaluaciones fotográficas.
- Fotografías intraorales.
- Radiografías panorámicas.
- Resultados de análisis.
- Modelo tridimensional de la dentadura cuando esté disponible.

Esto permite observar la evolución de su salud bucal.

---

## 3.7 Modelo tridimensional

Cuando el paciente dispone de un modelo 3D:

1. Ingresa a su historial.
2. Selecciona el modelo tridimensional.
3. Puede interactuar con la representación de su dentadura.
4. Puede revisar:
   - Estado de las piezas.
   - Lesiones registradas.
   - Tratamientos realizados.
   - Evolución de las piezas dentales.

---

## 3.8 Plan de tratamiento

1. El odontólogo genera el plan.
2. El sistema lo asocia al paciente.
3. El paciente recibe una notificación.
4. Abre el plan de tratamiento.
5. Consulta:
   - Procedimientos.
   - Piezas dentales involucradas.
   - Costos.
   - Estado.
6. Puede revisar el presupuesto relacionado.

---

## 3.9 Presupuesto

1. El paciente recibe el presupuesto.
2. Puede visualizar los procedimientos.
3. Consulta el costo de cada procedimiento.
4. Consulta el costo total.
5. El presupuesto queda disponible en su historial.
6. Puede revisarlo desde el chat cuando haya sido enviado por el odontólogo.

---

## 3.10 Chat con el odontólogo

El paciente puede usar el chat para:

- Resolver dudas.
- Consultar indicaciones.
- Consultar medicamentos.
- Revisar información del presupuesto.
- Coordinar seguimiento.
- Recibir documentos.
- Revisar órdenes clínicas.
- Consultar citas.

---

## 3.11 Citas

1. El paciente consulta sus próximas citas.
2. Visualiza:
   - Fecha.
   - Hora.
   - Clínica.
   - Odontólogo.
   - Motivo de consulta.
3. Recibe notificaciones o recordatorios cuando corresponda.

---

## 3.12 Pagos

1. El paciente ingresa al módulo de pagos.
2. Consulta procedimientos y costos pendientes.
3. Selecciona un tratamiento pendiente.
4. Selecciona un método de pago.
5. Confirma la operación.
6. El sistema procesa el pago.
7. El estado del tratamiento/presupuesto se actualiza.
8. El pago queda registrado en el historial.

---

# 4. Flujo completo resumido — Odontólogo

```mermaid
flowchart TD
    A[Registro Odontólogo] --> B[Registrar COP y Clínica]
    B --> C[Activar cuenta / plan de prueba]
    C --> D[Login]
    D --> E[Dashboard]
    E --> F[Buscar / Seleccionar Paciente]
    F --> G[Subir Radiografía Panorámica]
    G --> H[Anonimizar Metadatos]
    H --> I[Analizar con IA]
    I --> J[Resultados IA]
    J --> K[Revisar Severidad / Confianza / Mapa de Calor]
    K --> L{Validación Clínica}
    L -->|Correcto| M[Confirmar Hallazgo]
    L -->|Falso Positivo| N[Descartar Hallazgo]
    L -->|IA omitió lesión| O[Agregar Lesión Manualmente]
    N --> P[Guardar Corrección]
    O --> P
    M --> P
    P --> Q[Actualizar Odontograma]
    Q --> R[Asociar Procedimientos]
    R --> S[Generar Plan de Tratamiento]
    S --> T[Calcular Presupuesto]
    T --> U[Enviar al Paciente]
    U --> V[Seguimiento / Chat / Citas]
    V --> W[Historial Clínico]
```

---

# 5. Flujo completo resumido — Paciente

```mermaid
flowchart TD
    A[Registro Paciente] --> B{Forma de Registro}
    B -->|Normal| C[Registrar Datos]
    B -->|Código / QR| D[Vincular con Odontólogo o Clínica]
    C --> E[Login]
    D --> E
    E --> F[Home Paciente]
    F --> G[Evaluación Fotográfica]
    G --> H[Capturar Foto Frontal]
    H --> I[Capturar Foto Superior]
    I --> J[Capturar Foto Inferior]
    J --> K[Procesar Evaluación]
    K --> L[Mostrar Hallazgos Preliminares]
    L --> M{Acción}
    M -->|Guardar| N[Guardar en Historial]
    M -->|Enviar| O[Enviar al Odontólogo]
    M -->|Repetir| G
    O --> P[Evaluación Clínica]
    P --> Q[Recibir Plan de Tratamiento]
    Q --> R[Consultar Presupuesto]
    R --> S[Consultar Citas]
    S --> T[Chat con Odontólogo]
    T --> U[Realizar Pago]
    U --> V[Historial / Seguimiento]
```

---

# 6. Relación entre ambos flujos

```mermaid
sequenceDiagram
    actor P as Paciente
    participant S as Sistema
    actor O as Odontólogo
    participant IA as Modelo IA

    P->>S: Registro / Login
    P->>S: Captura fotografías intraorales
    S->>P: Evaluación preliminar
    P->>S: Envía evaluación al odontólogo

    O->>S: Selecciona paciente
    O->>S: Sube radiografía panorámica
    S->>S: Anonimiza metadatos
    S->>IA: Envía radiografía
    IA->>S: Hallazgos + severidad + confianza
    S->>O: Muestra resultados y mapa de calor

    O->>S: Confirma / corrige / descarta hallazgos
    O->>S: Actualiza odontograma
    O->>S: Asocia procedimientos
    S->>S: Genera plan y presupuesto
    S->>P: Envía tratamiento y presupuesto

    P->>S: Consulta tratamiento
    P->>S: Realiza pago
    P->>O: Consulta mediante chat
    O->>P: Seguimiento clínico
```

---

# 7. Resumen por módulos

| Módulo | Odontólogo | Paciente |
|---|---|---|
| Autenticación | Registro, login, OTP | Registro, login, OTP |
| Clínica | Registra y administra datos | Consulta información vinculada |
| Pacientes | Busca y administra pacientes | Gestiona su propio perfil |
| Fotografías | Revisa evaluaciones | Captura fotografías intraorales |
| Radiografías | Sube y analiza | Consulta radiografías |
| Inteligencia Artificial | Revisa y valida resultados | Consulta resultados disponibles |
| Odontograma | Edita y confirma hallazgos | Visualiza información habilitada |
| Tratamiento | Crea el plan | Consulta el plan |
| Presupuesto | Genera y envía | Consulta costos |
| Historial | Consulta evolución clínica | Consulta su evolución |
| Chat | Seguimiento remoto | Consultas directas |
| Agenda | Registra citas | Consulta citas |
| Pagos | Consulta pagos | Realiza pagos |
| Suscripción | Gestiona plan profesional | No aplica |

---

# 8. Regla funcional importante

La **Inteligencia Artificial no reemplaza al odontólogo**.

El flujo correcto es:

**IA detecta → IA propone → Odontólogo revisa → Odontólogo corrige si es necesario → Odontólogo confirma → Sistema registra el resultado definitivo.**

Esto permite conservar tanto la predicción del modelo como la decisión clínica final.

---

# 9. Flujo principal del sistema en una línea

**Paciente se registra → realiza evaluación preliminar → odontólogo recibe/gestiona paciente → carga radiografía → IA analiza → odontólogo valida → odontograma se actualiza → se genera tratamiento → se genera presupuesto → paciente consulta/acepta → seguimiento, citas, chat y pagos.**

---

## Documento de referencia

Este archivo puede utilizarse como base para:

- Diagramas de casos de uso.
- Diagramas de actividades.
- Diagramas de secuencia.
- Diagrama de clases.
- Historias de usuario.
- Épicas.
- Criterios de aceptación.
- Diseño de pantallas.
- Documentación de tesis.
