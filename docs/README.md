# DentiScan — documentación actualizada para Antigravity (v2)

**Referencia prioritaria de los flujos clicables: Figma, página `EXPORTACIONES` (nodo `1984:292`), no `PROTOTIPO`.**

Archivo: https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-292

Copia **el contenido de este ZIP** en `C:\Project\Proyecto_de_tesis_TP1\docs\`.

## Prioridad de lectura

1. `figma/README_FIGMA.md` — página correcta y agrupación de flujos.
2. `flujos/Flujo_HU0002_Exportaciones_Verificado.md` — botones y destinos comprobados en EXPORTACIONES.
3. `flujos/HU0002_Figma_navegacion.png` — diagrama del subflujo de alta odontológica.
4. `historias_usuario/HU0002_Criterios_Aceptacion.md` y Excel original — **fuente de comportamiento funcional**.
5. `arquitectura/Contexto_Checkpoint_A.md` — microservicios y límites.

Los `.docx` y `.xlsx` incluidos son copias de los originales proporcionados; algunas versiones históricas pueden requerir actualización de negocio.

## Diferencias entre páginas Figma

- `EXPORTACIONES` (`1984:292`): **fuente principal solicitada por el usuario**, con **404 marcos de pantallas** y enlaces de botones; dispuesta espacialmente en subconjuntos numerados de paciente y odontólogo.
- `PROTOTIPO` (`1756:2`): otra página con índice/árbol de navegación; **no reemplaza los flujos separados en EXPORTACIONES**.
- `User Flow` (`0:1`): mapa de usuario distinto.
- `Mockups` (`1973:58523`): diseños originales.

Los sufijos numéricos de las pantallas no son IDs de historias de usuario ni garantizan que todos los saltos estén dentro del mismo bloque. Seguir las **reacciones reales** de los botones, incluso si saltan a otro bloque.

## Alcance

Primero HU0002 — registro odontólogo. Inspeccionar el Excel y las pantallas. No crear backend ni frontend hasta aprobar el Checkpoint A. El prototipo es navegación, no prueba de comportamiento funcional.
