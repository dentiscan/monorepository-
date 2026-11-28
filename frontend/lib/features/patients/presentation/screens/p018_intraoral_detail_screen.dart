import 'package:flutter/material.dart';
import '../../data/intraoral_repository.dart';
import 'p006_intraoral_evaluation_results_screen.dart';

/// P-018 · Detalle de Evaluación Intraoral
/// Figma Node: 1984:1543
/// Visor anatómico interactivo con navegación entre 3 vistas (Frontal, Arcada Superior, Arcada Inferior),
/// zoom, pan, conmutación de capas de segmentación/cajas y desglose exhaustivo de hallazgos en español.
class P018IntraoralDetailScreen extends StatelessWidget {
  final IntraoralEvaluationModel evaluation;
  final IntraoralRepository? repository;
  final Map<String, dynamic>? localPhotoPaths;
  final String? initialView;

  const P018IntraoralDetailScreen({
    super.key,
    required this.evaluation,
    this.repository,
    this.localPhotoPaths,
    this.initialView,
  });

  @override
  Widget build(BuildContext context) {
    return P006IntraoralEvaluationResultsScreen(
      evaluation: evaluation,
      repository: repository,
      localPhotoPaths: localPhotoPaths,
      initialView: initialView,
    );
  }
}

