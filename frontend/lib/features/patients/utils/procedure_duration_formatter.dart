/// Utilidad oficial para formato y normalización de duraciones en el catálogo de procedimientos
class ProcedureDurationFormatter {
  static const List<String> units = ['minutos', 'horas', 'días', 'semanas', 'meses'];

  static String normalizeUnit(String? unit) {
    if (unit == null || unit.isEmpty) return 'minutos';
    final u = unit.toLowerCase().trim();
    if (u.startsWith('minuto')) return 'minutos';
    if (u.startsWith('hora')) return 'horas';
    if (u.startsWith('dia') || u.startsWith('día')) return 'días';
    if (u.startsWith('semana')) return 'semanas';
    if (u.startsWith('mes')) return 'meses';
    return units.contains(u) ? u : 'minutos';
  }

  static String format(dynamic rawVal, dynamic rawUnit, [dynamic rawMins]) {
    final val = int.tryParse(rawVal?.toString() ?? '');
    final unit = rawUnit?.toString().toLowerCase().trim();

    if (val != null && val > 0 && unit != null && unit.isNotEmpty) {
      if (val == 1) {
        if (unit.startsWith('minuto')) return '1 minuto';
        if (unit.startsWith('hora')) return '1 hora';
        if (unit.startsWith('dia') || unit.startsWith('día')) return '1 día';
        if (unit.startsWith('semana')) return '1 semana';
        if (unit.startsWith('mes')) return '1 mes';
      }
      if (unit.startsWith('minuto')) return '$val minutos';
      if (unit.startsWith('hora')) return '$val horas';
      if (unit.startsWith('dia') || unit.startsWith('día')) return '$val días';
      if (unit.startsWith('semana')) return '$val semanas';
      if (unit.startsWith('mes')) return '$val meses';
      return '$val $unit';
    }

    final mins = int.tryParse(rawMins?.toString() ?? '');
    if (mins != null && mins > 0) {
      if (mins == 1) return '1 minuto';
      if (mins >= 60 && mins % 60 == 0) {
        final hrs = mins ~/ 60;
        return hrs == 1 ? '1 hora' : '$hrs horas';
      }
      return '$mins minutos';
    }

    return '45 minutos';
  }

  static int calculateEstimatedMinutes(int value, String unit) {
    final u = normalizeUnit(unit);
    if (u == 'minutos') return value.clamp(5, 480);
    if (u == 'horas') return (value * 60).clamp(5, 480);
    return 45;
  }
}

