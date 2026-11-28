import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import '../data/account_repository.dart';

class O089PreferencesScreen extends StatefulWidget {
  const O089PreferencesScreen({super.key});

  @override
  State<O089PreferencesScreen> createState() => _O089PreferencesScreenState();
}

class _O089PreferencesScreenState extends State<O089PreferencesScreen> {
  final _repository = AccountRepository();

  String _themeMode = 'SYSTEM';
  bool _pushEnabled = true;
  bool _emailEnabled = true;
  bool _remindersEnabled = true;
  bool _telemetryEnabled = false;

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    setState(() => _isLoading = true);
    try {
      final p = await _repository.getPreferences();
      if (mounted) {
        setState(() {
          _themeMode = p['theme_mode'] ?? 'SYSTEM';
          _pushEnabled = p['push_notifications_enabled'] ?? true;
          _emailEnabled = p['email_notifications_enabled'] ?? true;
          _remindersEnabled = p['appointment_reminders_enabled'] ?? true;
          _telemetryEnabled = p['share_anonymous_telemetry'] ?? false;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updatePreference(String key, dynamic value) async {
    setState(() => _isSaving = true);
    try {
      await _repository.updatePreferences({key: value});
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Preferencia guardada'),
            duration: Duration(seconds: 1),
            backgroundColor: Color(0xFF0D9488),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _resetToDefaults() async {
    setState(() => _isSaving = true);
    try {
      final p = await _repository.resetPreferences();
      if (mounted) {
        setState(() {
          _themeMode = p['theme_mode'] ?? 'SYSTEM';
          _pushEnabled = p['push_notifications_enabled'] ?? true;
          _emailEnabled = p['email_notifications_enabled'] ?? true;
          _remindersEnabled = p['appointment_reminders_enabled'] ?? true;
          _telemetryEnabled = p['share_anonymous_telemetry'] ?? false;
          _isSaving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Preferencias restablecidas a los valores por defecto'),
            backgroundColor: Color(0xFF0D9488),
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showPrivacyPolicyModal() {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        title: Text(
          'Protocolo de Privacidad y Protección de Datos',
          style: TextStyle(color: textPrimary, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Text(
              'En DentiScan, la confidencialidad de la historia clínica y los datos personales se rige estrictamente por la Ley N° 29733 (Ley de Protección de Datos Personales del Perú) y las normas del Ministerio de Salud (MINSA).\n\n'
              '1. Cifrado en tránsito y en reposo para todos los registros de pacientes.\n'
              '2. Control estricto de acceso basado en roles profesionales (Odontólogo/Paciente).\n'
              '3. Las radiografías panorámicas se almacenan anonimizadas criptográficamente.\n'
              '4. Usted puede revocar consentimientos o solicitar la eliminación de su cuenta en cualquier momento.',
              style: TextStyle(fontSize: 13, height: 1.5, color: textSecondary),
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
            child: const Text('Entendido', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderCol = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final chipInactiveBg = isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9);
    final chipInactiveText = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text('Preferencias y Configuración', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: textPrimary)),
        backgroundColor: cardBg,
        foregroundColor: textPrimary,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tema Visual (HU0064 CA2)
                  Text('Tema Visual de la Aplicación', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textPrimary)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderCol),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Elija el modo visual preferido para el panel clínico:',
                          style: TextStyle(fontSize: 13, color: textSecondary),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _buildThemeChip('SYSTEM', 'Sistema', Icons.settings_brightness, chipInactiveBg, chipInactiveText, borderCol),
                            const SizedBox(width: 8),
                            _buildThemeChip('LIGHT', 'Claro', Icons.light_mode, chipInactiveBg, chipInactiveText, borderCol),
                            const SizedBox(width: 8),
                            _buildThemeChip('DARK', 'Oscuro', Icons.dark_mode, chipInactiveBg, chipInactiveText, borderCol),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Notificaciones (HU0064 CA1)
                  Text('Notificaciones y Recordatorios', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textPrimary)),
                  const SizedBox(height: 8),
                  Material(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderCol),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            title: Text('Notificaciones Push en Dispositivo', style: TextStyle(fontSize: 14, color: textPrimary)),
                            subtitle: Text('Alertas de nuevos mensajes y solicitudes de citas', style: TextStyle(fontSize: 12, color: textSecondary)),
                            value: _pushEnabled,
                            activeThumbColor: const Color(0xFF0D9488),
                            onChanged: (v) {
                              setState(() => _pushEnabled = v);
                              _updatePreference('push_notifications_enabled', v);
                            },
                          ),
                          Divider(height: 1, color: borderCol),
                          SwitchListTile(
                            title: Text('Notificaciones por Correo Electrónico', style: TextStyle(fontSize: 14, color: textPrimary)),
                            subtitle: Text('Resúmenes semanales y comprobantes de facturación', style: TextStyle(fontSize: 12, color: textSecondary)),
                            value: _emailEnabled,
                            activeThumbColor: const Color(0xFF0D9488),
                            onChanged: (v) {
                              setState(() => _emailEnabled = v);
                              _updatePreference('email_notifications_enabled', v);
                            },
                          ),
                          Divider(height: 1, color: borderCol),
                          SwitchListTile(
                            title: Text('Recordatorios Automáticos de Citas', style: TextStyle(fontSize: 14, color: textPrimary)),
                            subtitle: Text('Envío de confirmación a pacientes 24 horas antes', style: TextStyle(fontSize: 12, color: textSecondary)),
                            value: _remindersEnabled,
                            activeThumbColor: const Color(0xFF0D9488),
                            onChanged: (v) {
                              setState(() => _remindersEnabled = v);
                              _updatePreference('appointment_reminders_enabled', v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Privacidad y Seguridad (HU0064 CA3)
                  Text('Privacidad y Seguridad de Datos', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textPrimary)),
                  const SizedBox(height: 8),
                  Material(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderCol),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            title: Text('Compartir Telemetría Anónima de Uso', style: TextStyle(fontSize: 14, color: textPrimary)),
                            subtitle: Text('Ayuda a mejorar la estabilidad de la plataforma sin compartir datos clínicos', style: TextStyle(fontSize: 12, color: textSecondary)),
                            value: _telemetryEnabled,
                            activeThumbColor: const Color(0xFF0D9488),
                            onChanged: (v) {
                              setState(() => _telemetryEnabled = v);
                              _updatePreference('share_anonymous_telemetry', v);
                            },
                          ),
                          Divider(height: 1, color: borderCol),
                          ListTile(
                            leading: const Icon(Icons.privacy_tip_outlined, color: Color(0xFF0D9488)),
                            title: Text('Protocolo de Privacidad y Términos', style: TextStyle(fontSize: 14, color: textPrimary)),
                            subtitle: Text('Consulte las políticas de tratamiento de datos clínicos', style: TextStyle(fontSize: 12, color: textSecondary)),
                            trailing: Icon(Icons.chevron_right, color: textSecondary),
                            onTap: _showPrivacyPolicyModal, // HU0064 CA3
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Restablecer Valores Predeterminados (HU0064 CA4)
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _resetToDefaults,
                      icon: Icon(Icons.restore, color: textSecondary),
                      label: Text('Restablecer Valores Predeterminados', style: TextStyle(color: textSecondary, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: borderCol),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildThemeChip(String mode, String label, IconData icon, Color inactiveBg, Color inactiveText, Color borderColor) {
    final isSelected = _themeMode == mode;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _themeMode = mode);
          _updatePreference('theme_mode', mode);
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF0D9488) : inactiveBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? const Color(0xFF0D9488) : borderColor,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: isSelected ? Colors.white : inactiveText),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : inactiveText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
