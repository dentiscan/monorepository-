# AUDITORÍA OFICIAL DE NODE IDS Y PANTALLAS FIGMA (EXPORTACIONES)
**Proyecto:** DentiScan — Plataforma de Teledentistería y Diagnóstico Asistido por IA  
**Página Figma Auditada:** `EXPORTACIONES` (`node-id=1984-292`)  
**Fecha de Actualización:** 24 de Octubre de 2026  
**Propósito:** Registrar formalmente el mapeo fidedigno de cada pantalla del flujo del Odontólogo, contrastando el código oficial de pantalla, el nombre auténtico del frame en Figma, el Node ID verificado, sus variantes identificadas y la evidencia documental de verificación.

---

## 1. DECLARACIÓN FORMAL DE ALCANCE Y LIMITACIÓN TÉCNICA

> [!IMPORTANT]
> **POLÍTICA DE VERACIDAD DE TRAZABILIDAD FIGMA:**
> Queda terminantemente prohibido inferir, estimar o inventar Node IDs numéricos por proximidad o extrapolación secuencial. 
> 
> En este documento se distinguen estrictamente dos categorías:
> 1. **CONFIRMADA DIRECTAMENTE:** Pantallas cuyo frame exacto, código y Node ID han sido verificados visual y documentalmente sobre la página `EXPORTACIONES` de Figma por el Product Owner / Usuario o mediante auditoría de navegación previa comprobada.
> 2. **PENDIENTE DE AUDITORÍA VISUAL FIGMA:** Pantallas correspondientes a fases y checkpoints posteriores cuyos frames existen en los 404 marcos de `EXPORTACIONES`, pero cuyos Node IDs definitivos no han sido extraídos aún de forma directa. Se registran con su código funcional oficial y nombre conceptual, declarando explícitamente su estado como pendiente de verificación puntual para evitar falsas atribuciones.

---

## 2. INVENTARIO DE PANTALLAS CONFIRMADAS DIRECTAMENTE (ODONTÓLOGO)

| Código | Nombre Real del Frame en Figma | Node ID Auténtico | Variante / Recorrido | Evidencia de Verificación | Conexiones Comprobadas |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **O-001** | `O-001 · Acceso del odontólogo 1` | `1984:54726` | Variante 1 (Acceso principal) | Confirmada en `HU0002_navegacion_verificada.json` | Botón "Registrarse como Odontólogo" -> O-015 (`1984:54826`); Botón "Log In" -> O-005 (`1984:49495`); Enlaces de paciente -> P-084 / P-001. |
| **O-001** | `O-001 · Acceso del odontólogo` | `1984:82961` | Variante 2 (Subflujo de sesión) | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Reingreso / persistencia de sesión. |
| **O-005** | `O-005 · Panel clínico 1` | `1984:49495` | Variante 1 (Dashboard base) | Confirmada en `HU0002_navegacion_verificada.json` | Destino tras alta/login; botón de cierre de sesión en header superior; acceso a agenda y pacientes. |
| **O-005** | `O-005 · Panel clínico` | `1984:82357` | Variante 2 (Panel con casos) | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Vista de pacientes clasificados y alertas clínicas. |
| **O-008** | `O-008 · Notificaciones` | `1984:82704` | Principal | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Acceso desde icono de campana en O-005. Contiene recordatorios de citas y avisos. |
| **O-015** | `O-015 · Registra tu Clínica 2` | `1984:54826` | Variante 2 (Formulario inicial) | Confirmada en `HU0002_navegacion_verificada.json` | Selector de ubicación -> O-029; Selector horarios -> Horarios; Consentimiento -> Variante 1. |
| **O-015** | `O-015 · Registra tu Clínica 1` | `1984:54933` | Variante 1 (Consentimiento activo) | Confirmada en `HU0002_navegacion_verificada.json` | Botón "Crear Cuenta de Odontólogo" activo -> O-126 (`1984:55322`). |
| **O-016** | `O-016 · Directorio de pacientes` | `1984:64502` | Principal | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Acceso desde menú Pacientes; contiene tarjeta de código permanente compartido (Modalidad A, 20 usos); botón Invitar -> O-090; Filtros -> O-017. |
| **O-017** | `O-017 · Filtros de Pacientes` | `1984:64815` | Modal de filtros | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Filtrado por gravedad, prioridad y estado de atención; retorno con lista filtrada a O-016 / O-005. |
| **O-018** | `O-018 · Agenda del odontólogo` | `1984:83492` | Principal | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Calendario de citas, visualización diaria/semanal y gestión de horarios de atención. |
| **O-029** | `O-029 · Consultorio Toñodent 1` | `1984:55199` | Ubicación / Mapa | Confirmada en `HU0002_navegacion_verificada.json` | Mapa interactivo de georreferenciación clínica; "Editar ubicación" retorna a O-015. |
| **O-046** | `O-046 · Validación profesional 1` | `1984:55225` | Pantalla de Error COP | Confirmada en `HU0002_navegacion_verificada.json` | Mensaje de colegiatura inválida; "Corregir COP" retorna a O-015. |
| **O-047** | `O-047 · Datos de la clínica 1` | `1984:55269` | Pantalla de Error Clínica | Confirmada en `HU0002_navegacion_verificada.json` | Advertencia de clínica incompleta; "Completar clínica" retorna a O-015. |
| **O-084** | `O-084 · Planes mensuales` | `1984:84329` | Catálogo de Suscripciones | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Evaluación de planes básico, pro y enterprise; selección hacia pasarela de pago. |
| **O-090** | `O-090 · Invitar paciente` | `1984:52978` | Modal Invitación Individual | Confirmada por PO/Usuario (Auditoría 24/10/2026) | Generación de código o QR individual (Modalidad B, uso único, 48h de caducidad). |
| **O-126** | `O-126 · Periodo de prueba 1` | `1984:55322` | Confirmación TRIAL | Confirmada en `HU0002_navegacion_verificada.json` | Activación de período de prueba de 6 meses; botón "Continuar" navega a O-005. |
| **N/A** | `Horarios de Atención · Mobile 1` | `1984:55333` | Configuración de Horarios | Confirmada en `HU0002_navegacion_verificada.json` | Definición de turnos semanales y excepciones; "Aplicar horario" retorna a O-015. |

---

## 3. PANTALLAS DEL PACIENTE CONFIRMADAS (INTEROPERABILIDAD Y NO REGRESIÓN)

| Código | Nombre Real del Frame en Figma | Node ID Auténtico | Función en el Sistema | Evidencia de Verificación |
| :--- | :--- | :--- | :--- | :--- |
| **P-084** | `P-084 · Crear mi cuenta 2` | `1984:2816` | Registro inicial con advertencia Ley 29733 | Confirmada en HU0001 (Aprobada) |
| **P-036** | `P-036 · Registro - consentimiento aceptado 2` | `1984:2678` | Formulario con consentimiento y botón activo | Confirmada en HU0001 (Aprobada) |
| **P-033** | `P-033 · Bienvenido a DentiScan 2` | `1984:2595` | Saludo inicial e indicación de clínica pendiente | Confirmada en HU0001 (Aprobada) |
| **P-001** | `P-001 · Acceso del paciente 3` | `1984:39919` | Login unificado y enlace a registro de paciente | Confirmada en HU0003 (Aprobada) |
| **P-007** | `P-007 · Inicio del paciente 2` | `1984:2956` | Dashboard del paciente y próxima cita | Confirmada en HU0003 (Aprobada) |

---

## 4. PANTALLAS PENDIENTES DE AUDITORÍA VISUAL EN FIGMA (CHECKPOINTS 03 AL 11)

Las siguientes pantallas existen en el diseño integral de `EXPORTACIONES`, pero sus Node IDs numéricos **no se atribuyen de forma prematura ni inventada**, declarando expresamente que serán extraídos visualmente al abordar formalmente cada checkpoint:

| Código Funcional | Nombre Conceptual / Módulo | Checkpoint Asignado | Estado de Node ID en Figma |
| :--- | :--- | :--- | :--- |
| **O-010 / O-011 / O-012** | Flujo de Recuperación de Contraseña mediante OTP | Checkpoint 01-B (Seguridad) | *Pendiente de extracción visual* |
| **O-020 (Serie Perfil)** | Perfil Clínico y Antecedentes del Paciente | Checkpoint 03 (Expediente) | *Pendiente de extracción visual* |
| **O-021 (Serie Timeline)** | Línea de Tiempo de Eventos Clínicos del Paciente | Checkpoint 03 (Expediente) | *Pendiente de extracción visual* |
| **O-022 (Serie 3D)** | Visualización Evolutiva Dental y Estado de Piezas | Checkpoint 03 (Expediente) | *Pendiente de extracción visual* |
| **O-030 (Serie Radiografías)** | Carga de Radiografía Panorámica y Asociación | Checkpoint 04 (Radiografías) | *Pendiente de extracción visual* |
| **O-031 (Serie Visor)** | Historial y Galería de Radiografías Previas | Checkpoint 04 (Radiografías) | *Pendiente de extracción visual* |
| **O-040 (Serie Catálogo)** | Catálogo de Procedimientos y Tarifas de Clínica | Checkpoint 05 (Catálogo) | *Pendiente de extracción visual* |
| **O-041 (Serie Odontograma)** | Odontograma Interactivo Completo | Checkpoint 05 (Odontograma) | *Pendiente de extracción visual* |
| **O-042 (Serie Tratamientos)** | Asociación de Procedimiento a Pieza Dental | Checkpoint 05 (Tratamientos) | *Pendiente de extracción visual* |
| **O-050 (Serie Presupuesto)** | Consolidación de Costos y Presupuesto | Checkpoint 06 (Presupuestos) | *Pendiente de extracción visual* |
| **O-051 (Serie Reportes)** | Exportación de Reporte Formal de Plan y Análisis | Checkpoint 06 (Reportes) | *Pendiente de extracción visual* |
| **O-060 (Serie Citas)** | Formulario de Creación y Reprogramación de Citas | Checkpoint 07 (Agenda) | *Pendiente de extracción visual* |
| **O-061 (Serie Filtros Agenda)** | Filtros Avanzados de Agenda (Tipo, Estado, Turno) | Checkpoint 07 (Agenda) | *Pendiente de extracción visual* |
| **O-070 (Serie Chat)** | Chat Directo y Seguro con el Paciente | Checkpoint 08 (Comunicación) | *Pendiente de extracción visual* |
| **O-071 (Serie Órdenes)** | Emisión de Orden Clínica hacia el Chat | Checkpoint 08 (Comunicación) | *Pendiente de extracción visual* |
| **O-075 (Serie Cobros)** | Solicitud de Cobro y Ajuste de Tratamientos | Checkpoint 09 (Cobros) | *Pendiente de extracción visual* |
| **O-076 (Serie Finanzas)** | Estado Financiero Integral de Pacientes | Checkpoint 09 (Finanzas) | *Pendiente de extracción visual* |
| **O-085 (Serie Checkout)** | Pasarela de Pago de Suscripción Mensual | Checkpoint 10 (Suscripciones) | *Pendiente de extracción visual* |
| **O-086 (Serie Comprobante)** | Emisión de Comprobante de Pago Electrónico | Checkpoint 10 (Suscripciones) | *Pendiente de extracción visual* |
| **O-087 (Serie Read-Only)** | Modo Lectura por Suscripción Vencida | Checkpoint 10 (Suscripciones) | *Pendiente de extracción visual* |
| **O-088 (Serie Perfil Prof.)** | Edición de Perfil Profesional y Especialidad | Checkpoint 10 (Ajustes) | *Pendiente de extracción visual* |
| **O-089 (Serie Preferencias)** | Preferencias de Usuario, Tema y Privacidad | Checkpoint 10 (Ajustes) | *Pendiente de extracción visual* |
| **O-095 a O-099 (Serie IA)** | Inferencia Real de IA y Validación Clínica Humana | Checkpoint 11 (IA - Aislada) | *Pendiente de extracción visual* |

---

## 5. RECONCILIACIÓN DE CORRECCIONES REALIZADAS

En la auditoría previa se identificaron 33 asignaciones erróneas derivadas de la indexación secuencial ciega de enlaces en `enlaces_nodos_exportaciones.txt`. Las correcciones aplicadas y contrastadas son:

1. **`1984:64502`:** Corregido de pantalla genérica a **`O-016 · Directorio de pacientes`** (asociada a HU0026 y Modalidad A de HU0039).
2. **`1984:64815`:** Corregido de falsa referencia O-090 a **`O-017 · Filtros de Pacientes`** (asociada a HU0051).
3. **`1984:52978`:** Asignado a **`O-090 · Invitar paciente`** (asociada a Modalidad B de HU0039).
4. **`1984:82704`:** Corregido de falsa referencia O-022 a **`O-008 · Notificaciones`** (asociada a HU0061).
5. **`1984:83492`:** Corregido de falsa referencia O-023 a **`O-018 · Agenda del odontólogo`** (asociada a HU0030).
6. **`1984:82357`:** Reclasificado como **`O-005 · Panel clínico`** (Variante de casos para HU0050).
7. **`1984:82961`:** Reclasificado como **`O-001 · Acceso del odontólogo`** (Variante de sesión para HU0004).
8. **`1984:84329`:** Corregido de falsa referencia O-053 a **`O-084 · Planes mensuales`** (asociada a HU0035).
9. **Demás referencias no comprobadas:** Se eliminaron los falsos Node IDs de las 25 historias restantes, marcándolas explícitamente como *«Pendiente de extracción visual en Figma»* para preservar la integridad científica y técnica de la tesis.
