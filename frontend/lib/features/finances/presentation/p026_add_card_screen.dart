import 'package:flutter/material.dart';
import '../../subscriptions/presentation/o042_add_card_screen.dart';
import '../data/patient_payment_repository.dart';

/// Pantalla Oficial P-026 · Agregar / Editar Tarjeta (Figma Node 1984:39287)
/// Reutiliza íntegramente la implementación, componentes y validaciones de O-042 del odontólogo adaptado para el paciente.
class P026AddCardScreen extends StatelessWidget {
  final bool isEditing;
  final PatientPaymentMethod? existingCard;

  const P026AddCardScreen({
    super.key,
    this.isEditing = false,
    this.existingCard,
  });

  @override
  Widget build(BuildContext context) {
    return O042AddCardScreen(
      isPatient: true,
      isEditing: isEditing,
      existingCard: existingCard?.toJson(),
    );
  }
}
