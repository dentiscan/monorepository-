import 'package:flutter/material.dart';

/// Paleta cromática oficial extraída de los marcos de Figma EXPORTACIONES (1984:292)
class AppColors {
  // Tema Oscuro (O-001 Acceso del odontólogo)
  static const Color darkBg = Color(0xFF0B131E);
  static const Color darkCard = Color(0xFF131F2E);
  static const Color darkInput = Color(0xFF111C2A);
  static const Color darkBorder = Color(0xFF1E2D42);
  static const Color darkTextPrimary = Colors.white;
  static const Color darkTextSecondary = Color(0xFF94A3B8);

  // Tema Claro (O-015, O-029, Horarios, O-046, O-047, O-126, O-005)
  static const Color lightBg = Color(0xFFF8FAFC);
  static const Color lightSurface = Colors.white;
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF64748B);
  static const Color lightTextMuted = Color(0xFF94A3B8);

  // Colores de Acento y Botones
  static const Color primaryBlue = Color(0xFF00A3FF);
  static const Color primaryBlueHover = Color(0xFF0284C7);
  static const Color primaryBlueLight = Color(0xFFF0F9FF);
  static const Color primaryBlueBorder = Color(0xFFBAE6FD);

  // Estados
  static const Color successGreen = Color(0xFF10B981);
  static const Color successGreenLight = Color(0xFFECFDF5);
  static const Color tealSuccess = Color(0xFF0D9488);
  static const Color warningAmber = Color(0xFFD97706);

  static const Color warningAmberLight = Color(0xFFFEF3C7);
  static const Color warningAmberDark = Color(0xFF92400E);
  static const Color errorRed = Color(0xFFEF4444);
  static const Color errorRedLight = Color(0xFFFEE2E2);
  static const Color errorRedDark = Color(0xFF991B1B);

  // Badges y Botones Especiales
  static const Color coralFabStart = Color(0xFFFF5B79);
  static const Color coralFabEnd = Color(0xFFFF758F);
  static const Color tagClosedBg = Color(0xFFFFE4E6);
  static const Color tagClosedText = Color(0xFFE11D48);
  static const Color tagSpecialBg = Color(0xFFDCFCE7);
  static const Color tagSpecialText = Color(0xFF16A34A);
}
