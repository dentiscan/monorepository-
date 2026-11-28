import 'package:flutter/material.dart';
import '../../data/radiograph_repository.dart';
import 'o032_ai_panoramic_viewer_screen.dart';

/// O-163 · Radiografía Ampliada (Figma Node ID: 1984:59253)
///
/// Pantalla oficial de visualización ampliada de la radiografía panorámica en modo
/// de solo lectura y consulta histórica para el odontólogo. Reutiliza el visor panorámico
/// de alta resolución con soporte para inspección detallada, zoom/pan interactivo,
/// capas de hallazgos validados y descarga del Reporte Radiográfico Oficial en formato A4.
class O163ExpandedRadiographScreen extends StatelessWidget {
  final String patientId;
  final String radiographId;
  final String? patientName;
  final String? imageUrl;
  final String? dentistName;
  final String? studyDate;
  final RadiographRepository? repository;

  const O163ExpandedRadiographScreen({
    super.key,
    required this.patientId,
    required this.radiographId,
    this.patientName,
    this.imageUrl,
    this.dentistName,
    this.studyDate,
    this.repository,
  });

  @override
  Widget build(BuildContext context) {
    return O032AiPanoramicViewerScreen(
      radiographId: radiographId,
      patientId: patientId,
      patientName: patientName ?? 'Paciente Vinculado QA',
      imageUrl: imageUrl ?? '',
      isReadOnly: true,
      customTitle: 'O-163 · Radiografía Ampliada',
      dentistName: dentistName,
      studyDate: studyDate ?? 'Estudio Validado',
      repository: repository,
    );
  }
}
