/// Nomenclatura Odontológica Oficial en Español (DentiScan)
/// Centraliza todas las traducciones clínicas para garantizar consistencia bioética y terminológica.
class DentalSpanishNomenclature {
  /// Retorna el nombre anatómico completo de la pieza dental según la norma internacional FDI.
  static String getToothName(int fdi) {
    switch (fdi) {
      // Cuadrante 1: Superior Derecho
      case 18: return 'Tercer molar superior derecho';
      case 17: return 'Segundo molar superior derecho';
      case 16: return 'Primer molar superior derecho';
      case 15: return 'Segundo premolar superior derecho';
      case 14: return 'Primer premolar superior derecho';
      case 13: return 'Canino superior derecho';
      case 12: return 'Incisivo lateral superior derecho';
      case 11: return 'Incisivo central superior derecho';

      // Cuadrante 2: Superior Izquierdo
      case 21: return 'Incisivo central superior izquierdo';
      case 22: return 'Incisivo lateral superior izquierdo';
      case 23: return 'Canino superior izquierdo';
      case 24: return 'Primer premolar superior izquierdo';
      case 25: return 'Segundo premolar superior izquierdo';
      case 26: return 'Primer molar superior izquierdo';
      case 27: return 'Segundo molar superior izquierdo';
      case 28: return 'Tercer molar superior izquierdo';

      // Cuadrante 3: Inferior Izquierdo
      case 31: return 'Incisivo central inferior izquierdo';
      case 32: return 'Incisivo lateral inferior izquierdo';
      case 33: return 'Canino inferior izquierdo';
      case 34: return 'Primer premolar inferior izquierdo';
      case 35: return 'Segundo premolar inferior izquierdo';
      case 36: return 'Primer molar inferior izquierdo';
      case 37: return 'Segundo molar inferior izquierdo';
      case 38: return 'Tercer molar inferior izquierdo';

      // Cuadrante 4: Inferior Derecho
      case 41: return 'Incisivo central inferior derecho';
      case 42: return 'Incisivo lateral inferior derecho';
      case 43: return 'Canino inferior derecho';
      case 44: return 'Primer premolar inferior derecho';
      case 45: return 'Segundo premolar inferior derecho';
      case 46: return 'Primer molar inferior derecho';
      case 47: return 'Segundo molar inferior derecho';
      case 48: return 'Tercer molar inferior derecho';

      // Dientes Temporales / Deciduos
      case 51: return 'Incisivo central temporal superior derecho';
      case 52: return 'Incisivo lateral temporal superior derecho';
      case 53: return 'Canino temporal superior derecho';
      case 54: return 'Primer molar temporal superior derecho';
      case 55: return 'Segundo molar temporal superior derecho';

      case 61: return 'Incisivo central temporal superior izquierdo';
      case 62: return 'Incisivo lateral temporal superior izquierdo';
      case 63: return 'Canino temporal superior izquierdo';
      case 64: return 'Primer molar temporal superior izquierdo';
      case 65: return 'Segundo molar temporal superior izquierdo';

      case 71: return 'Incisivo central temporal inferior izquierdo';
      case 72: return 'Incisivo lateral temporal inferior izquierdo';
      case 73: return 'Canino temporal inferior izquierdo';
      case 74: return 'Primer molar temporal inferior izquierdo';
      case 75: return 'Segundo molar temporal inferior izquierdo';

      case 81: return 'Incisivo central temporal inferior derecho';
      case 82: return 'Incisivo lateral temporal inferior derecho';
      case 83: return 'Canino temporal inferior derecho';
      case 84: return 'Primer molar temporal inferior derecho';
      case 85: return 'Segundo molar temporal inferior derecho';

      default: return 'Pieza dental $fdi';
    }
  }

  /// Retorna un nombre compacto abreviado para tarjetas flotantes de zoom semántico.
  static String getCompactToothName(int fdi) {
    switch (fdi) {
      case 18: return '3er molar sup. der.';
      case 17: return '2do molar sup. der.';
      case 16: return '1er molar sup. der.';
      case 15: return '2do premolar sup. der.';
      case 14: return '1er premolar sup. der.';
      case 13: return 'Canino sup. der.';
      case 12: return 'Inc. lateral sup. der.';
      case 11: return 'Inc. central sup. der.';

      case 21: return 'Inc. central sup. izq.';
      case 22: return 'Inc. lateral sup. izq.';
      case 23: return 'Canino sup. izq.';
      case 24: return '1er premolar sup. izq.';
      case 25: return '2do premolar sup. izq.';
      case 26: return '1er molar sup. izq.';
      case 27: return '2do molar sup. izq.';
      case 28: return '3er molar sup. izq.';

      case 31: return 'Inc. central inf. izq.';
      case 32: return 'Inc. lateral inf. izq.';
      case 33: return 'Canino inf. izq.';
      case 34: return '1er premolar inf. izq.';
      case 35: return '2do premolar inf. izq.';
      case 36: return '1er molar inf. izq.';
      case 37: return '2do molar inf. izq.';
      case 38: return '3er molar inf. izq.';

      case 41: return 'Inc. central inf. der.';
      case 42: return 'Inc. lateral inf. der.';
      case 43: return 'Canino inf. der.';
      case 44: return '1er premolar inf. der.';
      case 45: return '2do premolar inf. der.';
      case 46: return '1er molar inf. der.';
      case 47: return '2do molar inf. der.';
      case 48: return '3er molar inf. der.';

      default: return 'Pieza $fdi';
    }
  }

  /// Determina si una pieza FDI corresponde al maxilar superior (Cuadrantes 1 y 2).
  static bool isUpperArch(int fdi) {
    return (fdi >= 11 && fdi <= 28) || (fdi >= 51 && fdi <= 65);
  }

  /// Traduce las 35 clases oficiales de YOLO11-Findings y caries al español clínico odontológico.
  static String translateFinding(String? raw) {
    if (raw == null || raw.isEmpty) return 'Hallazgo radiográfico';
    final key = raw.toLowerCase().trim();
    const map = <String, String>{
      'abcess': 'Absceso (abcess)',
      'ankylosed_teeth': 'Dientes anquilosados',
      'ankyolised_teeth': 'Dientes anquilosados',
      'ankyolised_tooth': 'Diente anquilosado',
      'attrited_tooth': 'Diente con atrición / desgaste',
      'bone_loss': 'Pérdida ósea',
      'broken_tooth': 'Diente fracturado / roto',
      'condyle': 'Cóndilo mandibular',
      'crown': 'Corona protésica',
      'crown_and_bridge': 'Corona y puente dental',
      'erupting_tooth': 'Diente en erupción',
      'filling': 'Obturación / restauración directa',
      'fracture': 'Fractura dental o radicular',
      'furcation_involvement': 'Compromiso de furca',
      'grossly_decayed_tooth': 'Destrucción cariosa extensa',
      'impacted': 'Elemento dentario impactado',
      'impacted_tooth': 'Pieza retenida / impactada',
      'implant': 'Implante dental',
      'inferior_alveolar_nerve_canal': 'Conducto alveolar inferior',
      'inferior_border_of_mandible': 'Borde inferior mandibular',
      'maxillary_sinus': 'Seno maxilar',
      'missing_teeth': 'Espacio edéntulo / ausencia',
      'periaphical_lesion': 'Lesión periapical',
      'periapical_lesion': 'Lesión periapical',
      'ramus_of_mandible': 'Rama mandibular',
      'residual_root': 'Resto radicular',
      'restoration': 'Restauración dental',
      'root_canal_beyond_apex': 'Sobreobturación endodóntica',
      'root_canal_treated_tooth': 'Diente con tratamiento endodóntico',
      'root_canal_treatment': 'Tratamiento de conducto radicular',
      'root_piece': 'Fragmento radicular',
      'root_stump': 'Remanente radicular',
      'shortened_rct': 'Endodoncia subobturada / acortada',
      'vertical_bone_loss': 'Pérdida ósea vertical',
      'caries': 'Posible lesión cariosa',
      'suspected_caries': 'Posible lesión cariosa',
    };
    if (map.containsKey(key)) return map[key]!;
    if (key.contains('caries')) return 'Posible lesión cariosa';
    if (key.contains('periapical') || key.contains('periaphical')) return 'Lesión periapical';
    if (key.contains('impacted') || key.contains('retained')) return 'Pieza retenida / impactada';
    if (key.contains('restoration') || key.contains('filling')) return 'Restauración dental';
    if (key.contains('implant')) return 'Implante dental';
    if (key.contains('crown')) return 'Corona protésica';
    if (key.contains('endodontic') || key.contains('root_canal') || key.contains('rct')) return 'Tratamiento de conducto';
    return raw.replaceAll('_', ' ');
  }

  /// Formatea porcentajes de confianza en español médico con coma decimal.
  static String formatConfidence(double conf) {
    final pct = (conf * 100).toStringAsFixed(1).replaceAll('.', ',');
    return '$pct %';
  }

  /// Formatea confianza con prefijo formal.
  static String formatConfidenceFull(double conf) {
    final pct = (conf * 100).toStringAsFixed(1).replaceAll('.', ',');
    return 'Confianza: $pct %';
  }

  /// Retorna la categoría de certeza bioética según umbrales de seguridad clínica.
  static String getConfidenceStatus(double conf) {
    if (conf >= 0.85) return 'Certeza alta';
    if (conf >= 0.70) return 'Certeza moderada';
    return 'Certeza insuficiente · Requiere confirmación clínica';
  }

  /// Traduce estados de validación del odontólogo.
  static String translateAction(String? action) {
    switch (action?.toUpperCase()) {
      case 'CONFIRMED': return 'Confirmado';
      case 'CORRECTED': return 'Corregido';
      case 'DISCARDED': return 'Descartado';
      case 'PENDING': return 'Pendiente';
      default: return action ?? 'Sin revisar';
    }
  }

  /// Traduce grados de severidad manual (O-061).
  static String formatSeverity(String? code) {
    switch (code?.toUpperCase()) {
      case 'D1': return 'D1: Esmalte superficial';
      case 'D2': return 'D2: Esmalte profundo';
      case 'D3': return 'D3: Compromiso de dentina';
      default: return code ?? 'Sin clasificar';
    }
  }
}

