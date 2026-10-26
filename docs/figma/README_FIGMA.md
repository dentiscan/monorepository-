# Figma DentiScan — página correcta: EXPORTACIONES

**Figma nuevo / principal:** https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-292

El nodo `1984:292` corresponde a la **página `EXPORTACIONES`**. Es la referencia visual y de conexiones solicitada por el usuario. No confundirlo con la página separada `PROTOTIPO` (`1756:2`).

## Verificación directa de EXPORTACIONES

- Se identificaron **404 marcos tipo FRAME** en esta página; los títulos utilizan variantes con sufijos numerados (`1`, `2`, ..., etc.), separados espacialmente para visualizar distintos recorridos.
- La página contiene pantallas **P-** (paciente) y **O-** (odontólogo), y algunas variantes cruzan grupos al navegar.
- Las reacciones `ON_CLICK` de botones del flujo de alta están configuradas y se pudieron consultar directamente.
- No se debe asumir que el número final del título corresponde a HU o sprint. Distintos marcos con el mismo código de pantalla pueden ser **variantes**.

## HU0002 — pantallas y nodos que sí se inspeccionaron en EXPORTACIONES

| Nombre | Nodo | Observación |
|---|---|---|
| O-001 · Acceso del odontólogo 1 | [1984:54726](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-54726) | Botón de registro al nodo O-015 versión 2 |
| O-015 · Registra tu Clínica 2 | [1984:54826](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-54826) | Formulario; consentimiento hacia variante 1 |
| O-015 · Registra tu Clínica 1 | [1984:54933](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-54933) | Formulario; cuenta, mapa, horarios |
| O-029 · Consultorio Toñodent 1 | [1984:55199](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-55199) | Ubicación/consultorio; retorno a registro versión 2 |
| Horarios de Atención · Mobile 1 | [1984:55333](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-55333) | Guardar horarios retorna a registro versión 2 |
| O-046 · Validación profesional 1 | [1984:55225](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-55225) | Estado de COP inválido; «Corregir COP» retorna al registro |
| O-047 · Datos de la clínica 1 | [1984:55269](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-55269) | Estado de clínica incompleta; «Completar clínica» retorna al registro |
| O-126 · Periodo de prueba 1 | [1984:55322](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-55322) | Cuenta creada (prototipo), botón navega a panel |
| O-005 · Panel clínico 1 | [1984:49495](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-49495) | Panel de destino |

## Regla para Antigravity

1. Iniciar en **EXPORTACIONES**, seguir los destinos reales de los botones por `nodeId`, aunque haya saltos entre subgrupos.
2. Leer por separado todas las variantes de una misma pantalla, sobre todo en registro.
3. Tomar el **Excel HU0002** para validaciones, persistencia y criterios; el Figma no ejecuta el backend.
4. No confundir `PROTOTIPO`, `EXPORTACIONES`, `User Flow` ni `Mockups`.
5. Usar el archivo original como fuente de verdad vigente; si cambia una reacción, actualizar estos documentos.

Fuente de contexto: `enlaces_nodos_exportaciones.txt` proporciona enlaces de referencia compartidos; no indica que se hayan auditado todos los nodos.
