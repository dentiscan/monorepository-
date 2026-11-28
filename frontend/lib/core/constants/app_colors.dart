import 'package:flutter/material.dart';

/// Paleta cromática oficial extraída de los marcos de Figma EXPORTACIONES (1984:292)
class AppColors {
  // Tema Oscuro (O-001 Acceso del odontólogo y O-148 Modo Oscuro Global)
  static const Color darkBg = Color(0xFF0F1A2B);
  static const Color darkCard = Color(0xFF162336);
  static const Color darkCardElevated = Color(0xFF1E2D42);
  static const Color darkInput = Color(0xFF121E2F);
  static const Color darkBorder = Color(0xFF26374D);
  static const Color darkTextPrimary = Color(0xFFE0EBFA);
  static const Color darkTextSecondary = Color(0xFF91A5C3);
  static const Color darkTextMuted = Color(0xFF64748B);

  // ========================================================================
  // Figma O-148: Ajustes Modo Oscuro (Nodo 1984:56382)
  // ========================================================================
  static const Color figmaDarkBg = Color(0xFF0F1A2B);          // Fondo principal azul marino oscuro
  static const Color figmaDarkCard = Color(0xFF162336);        // Tarjetas y bloques elevados
  static const Color figmaDarkCardElevated = Color(0xFF1E2D42);// Tarjetas secundarias y modales
  static const Color figmaDarkElevated = Color(0xFF1E2D42);    // Alias para modales y elevaciones
  static const Color figmaDarkBorder = Color(0xFF26374D);      // Separadores y bordes
  static const Color figmaDarkTextPrimary = Color(0xFFE0EBFA); // Texto principal claro
  static const Color figmaDarkTextSecondary = Color(0xFF91A5C3); // Texto secundario azul grisáceo
  static const Color figmaDarkTextMuted = Color(0xFF64748B);   // Textos tenues
  static const Color figmaDarkMutedText = Color(0xFF64748B);   // Alias para compatibilidad
  static const Color figmaDarkPrimary = Color(0xFF0AA5E9);     // Acento cian Figma O-148
  static const Color figmaPurpleButton = Color(0xFF4F3DE8);    // Botones principales violetas
  static const Color figmaPurpleHover = Color(0xFF4332D6);
  static const Color figmaCyanAccent = Color(0xFF0AA5E9);      // Interruptores activos y estados celestes
  static const Color figmaDarkInput = Color(0xFF121E2F);       // Campos de formulario oscuro
  static const Color figmaDarkSurface = Color(0xFF162336);     // Alias de superficie/tarjeta oscura
  static const Color figmaDarkText = Color(0xFFE0EBFA);        // Alias de texto principal claro oscuro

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

  // Figma Paleta Paciente Oficial (Nodos P-001 a P-084)
  static const Color patientBluePrimary = Color(0xFF04A6E8);
  static const Color patientBlueAlt = Color(0xFF109CF1);
  static const Color patientBlueBright = Color(0xFF00A5F0);
  static const Color patientBlueTeal = Color(0xFF0CA8E2);

  static const Color patientTextPrimary = Color(0xFF1A2B40);
  static const Color patientTextDark = Color(0xFF1A2945);
  static const Color patientTextDeep = Color(0xFF0C1425);
  static const Color patientTextSecondary = Color(0xFF526B8A);
  static const Color patientTextMuted = Color(0xFF5C708C);

  static const Color patientBgLight = Color(0xFFF7FAFF);
  static const Color patientBgAlt = Color(0xFFF7F9FB);
  static const Color patientBgSoft = Color(0xFFF6F9FD);

  static const Color patientBorder = Color(0xFFD4DEEB);
  static const Color patientBorderAlt = Color(0xFFDAE5F1);
  static const Color patientBorderSoft = Color(0xFFDEE5F2);

  static const Color patientSuccess = Color(0xFF12AB75);
  static const Color patientSuccessBg = Color(0xFFE5FAF0);

  static const Color patientError = Color(0xFFEB3B57);
  static const Color patientErrorAlt = Color(0xFFF0475C);
  static const Color patientErrorBg = Color(0xFFFFEEF0);

  static const Color patientWarning = Color(0xFFF0961C);
  static const Color patientWarningAlt = Color(0xFFE08F1F);
  static const Color patientWarningBg = Color(0xFFFFF7D9);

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

  // ========================================================================
  // HELPERS DINÁMICOS DEPENDIENTES DEL TEMA ACTIVO (Figma O-148 / Claro)
  // ========================================================================
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color scaffoldBg(BuildContext context) =>
      isDark(context) ? figmaDarkBg : lightBg;

  static Color cardBg(BuildContext context) =>
      isDark(context) ? figmaDarkCard : Colors.white;

  static Color elevatedBg(BuildContext context) =>
      isDark(context) ? figmaDarkCardElevated : Colors.white;

  static Color border(BuildContext context) =>
      isDark(context) ? figmaDarkBorder : lightBorder;

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? figmaDarkTextPrimary : lightTextPrimary;

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? figmaDarkTextSecondary : lightTextSecondary;

  static Color textMuted(BuildContext context) =>
      isDark(context) ? figmaDarkTextMuted : lightTextMuted;

  static Color inputBg(BuildContext context) =>
      isDark(context) ? figmaDarkInput : Colors.white;
}

