import 'package:flutter/material.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';

/// P-019 · Radiografía del Paciente (Figma Node ID: 1984:1616)
/// Pantalla oficial de visualización panorámica para pacientes en modo solo lectura.
/// Reutiliza el visor radiográfico profesional O-032 / O-156 / O-163, garantizando:
/// - Visualización de la placa radiográfica real y metadatos de estudio.
/// - Nombre real del odontólogo responsable y fecha del estudio.
/// - Controles interactivos de zoom (pinza, botones + / -, reset, doble toque).
/// - Control de capas O-156 (Solo radiografía, Radiografía y anotaciones, Anotaciones y mapa de calor, Solo mapa de calor).
/// - Modo horizontal ampliado O-163.
/// - Modo de solo lectura estricto (sin acciones de edición, aceptación o descarte de hallazgos).
class P019PatientRadiographScreen extends StatelessWidget {
  final String radiographId;
  final String patientId;
  final String patientName;
  final String imageUrl;
  final String? dentistName;
  final String? studyDate;
  final String? studyStatus;
  final Map<String, dynamic>? initialAnalysis;
  final RadiographRepository? repository;

  const P019PatientRadiographScreen({
    super.key,
    required this.radiographId,
    required this.patientId,
    this.patientName = 'Paciente',
    required this.imageUrl,
    this.dentistName,
    this.studyDate,
    this.studyStatus,
    this.initialAnalysis,
    this.repository,
  });

  @override
  Widget build(BuildContext context) {
    return O032AiPanoramicViewerScreen(
      key: const Key('p019_panoramic_viewer_screen'),
      radiographId: radiographId,
      patientId: patientId,
      patientName: patientName,
      imageUrl: imageUrl,
      dentistName: dentistName,
      studyDate: studyDate,
      studyStatus: studyStatus,
      initialAnalysis: initialAnalysis,
      repository: repository,
      isReadOnly: true,
    );
  }
}

