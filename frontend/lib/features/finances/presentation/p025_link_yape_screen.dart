import 'package:flutter/material.dart';
import '../../subscriptions/presentation/o041_link_yape_screen.dart';
import '../data/patient_payment_repository.dart';

/// Pantalla Oficial P-025 · Vincular Yape (Figma Node 1984:39224)
/// Reutiliza íntegramente la implementación, componentes y validaciones de O-041 del odontólogo adaptado para el paciente.
class P025LinkYapeScreen extends StatelessWidget {
  final bool isEditing;
  final PatientPaymentMethod? existingYape;

  const P025LinkYapeScreen({
    super.key,
    this.isEditing = false,
    this.existingYape,
  });

  @override
  Widget build(BuildContext context) {
    return O041LinkYapeScreen(
      isPatient: true,
      isEditing: isEditing,
      existingYape: existingYape?.toJson(),
    );
  }
}
