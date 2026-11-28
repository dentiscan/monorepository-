"""
universal_caries_ontology_v3.py
Ontología Canónica Universal de Severidad de Caries Dental (Escala U0–U7 v3.0 - Inmutable).

Definiciones Oficiales Inmutables de la Tesis:
- U0: sin lesión radiográfica identificada.
- U1: esmalte externo.
- U2: esmalte interno.
- U3: unión esmalte-dentina.
- U4: dentina externa.
- U5: dentina media.
- U6: dentina interna.
- U7: extensión radiográfica hacia la pulpa.

Gobernanza científica obligatoria:
1. No desplazar niveles ni redefinir silenciosamente sus significados.
2. U3 se conserva como subdivisión anatómica propia (unión esmalte-dentina / LAD),
   representando la transición bioestructural crítica independientemente de que
   algunas escalas externas la agrupen con esmalte interno o dentina externa.
3. U7 denota exclusivamente extensión o proximidad radiográfica hacia la sombra pulpar.
   Bajo ninguna circunstancia diagnostica infección bacteriana, necrosis pulpar ni pulpitis
   en imágenes panorámicas 2D sin pruebas de vitalidad clínica.
4. Se prohíben afirmaciones métricas no calibradas (p. ej., distancias submilimétricas '< 1 mm')
   y prescripciones terapéuticas absolutas.
"""

from dataclasses import dataclass
from enum import Enum
from typing import Dict, List, Optional, Any


class UniversalCariesLevel(str, Enum):
    U0 = "U0"
    U1 = "U1"
    U2 = "U2"
    U3 = "U3"
    U4 = "U4"
    U5 = "U5"
    U6 = "U6"
    U7 = "U7"


@dataclass(frozen=True)
class CanonicalLevelDefinition:
    level: UniversalCariesLevel
    code: str
    name: str
    anatomical_tissue: str
    radiographic_appearance: str
    clinical_scope_notes: str


UNIVERSAL_REGISTRY_V3: Dict[UniversalCariesLevel, CanonicalLevelDefinition] = {
    UniversalCariesLevel.U0: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U0,
        code="U0",
        name="sin lesión radiográfica identificada",
        anatomical_tissue="Tejido dental íntegro / Sano",
        radiographic_appearance="Densidad mineral homogénea y contorno coronal continuo sin radiolucidez anómala.",
        clinical_scope_notes="Diente sin evidencia radiográfica de desmineralización. No excluye lesiones submicroscópicas ultraprecoces."
    ),
    UniversalCariesLevel.U1: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U1,
        code="U1",
        name="esmalte externo",
        anatomical_tissue="Esmalte coronario (mitad externa)",
        radiographic_appearance="Radiolucidez superficial limitada a la mitad externa del espesor adamantino.",
        clinical_scope_notes="Lesión incipiente en esmalte superficial. Susceptible a artefactos de proyección o burnout cervical."
    ),
    UniversalCariesLevel.U2: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U2,
        code="U2",
        name="esmalte interno",
        anatomical_tissue="Esmalte coronario (mitad interna hasta LAD)",
        radiographic_appearance="Radiolucidez que penetra más de la mitad del espesor del esmalte sin sobrepasar la unión esmalte-dentina.",
        clinical_scope_notes="Lesión adamantina profunda. La proyección 2D puede subestimar el volumen real de desmineralización."
    ),
    UniversalCariesLevel.U3: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U3,
        code="U3",
        name="unión esmalte-dentina",
        anatomical_tissue="Límite amelodentinario (LAD) / Unión esmalte-dentina",
        radiographic_appearance="Radiolucidez en contacto tangible y preciso con la línea de demarcación amelodentinaria.",
        clinical_scope_notes=(
            "Subdivisión anatómica propia de la escala universal. Representa la transición crítica "
            "hacia los túbulos dentinarios, con aceleración potencial del proceso carioso."
        )
    ),
    UniversalCariesLevel.U4: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U4,
        code="U4",
        name="dentina externa",
        anatomical_tissue="Dentina coronaria (tercio externo)",
        radiographic_appearance="Radiolucidez que sobrepasa la unión esmalte-dentina y se extiende en el tercio exterior dentinario.",
        clinical_scope_notes="Desmineralización dentinaria superficial con invasión inicial de túbulos dentinarios."
    ),
    UniversalCariesLevel.U5: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U5,
        code="U5",
        name="dentina media",
        anatomical_tissue="Dentina coronaria (tercio medio)",
        radiographic_appearance="Radiolucidez evidente en el tercio medio dentinario, con remanente dentinario visible separándola de la pulpa.",
        clinical_scope_notes="Lesión dentinaria franca sin invasión del tercio pulpar profundo."
    ),
    UniversalCariesLevel.U6: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U6,
        code="U6",
        name="dentina interna",
        anatomical_tissue="Dentina coronaria (tercio interno)",
        radiographic_appearance="Radiolucidez profunda en el tercio interno dentinario en proximidad estrecha a la sombra pulpar.",
        clinical_scope_notes="Proximidad radiográfica a la cámara pulpar. Exige precaución operativa para preservación pulpar."
    ),
    UniversalCariesLevel.U7: CanonicalLevelDefinition(
        level=UniversalCariesLevel.U7,
        code="U7",
        name="extensión radiográfica hacia la pulpa",
        anatomical_tissue="Espacio o contorno pulpar radiográfico",
        radiographic_appearance="Radiolucidez patológica con contigüidad, superposición o interrupción visual de la pared de la cámara pulpar.",
        clinical_scope_notes=(
            "RESTRICCIÓN CLÍNICA OBLIGATORIA: Hallazgo estrictamente morfológico y radiográfico. "
            "La radiografía panorámica NO diagnostica infección bacteriana activa, necrosis pulpar ni pulpitis irreversible. "
            "La determinación del estado biológico exige evaluación clínica directa (vitalometría, percusión, palpación y sintomatología)."
        )
    )
}

