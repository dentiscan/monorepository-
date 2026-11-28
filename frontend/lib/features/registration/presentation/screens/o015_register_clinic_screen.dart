import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';

class O015RegisterClinicScreen extends ConsumerStatefulWidget {
  const O015RegisterClinicScreen({super.key});

  @override
  ConsumerState<O015RegisterClinicScreen> createState() =>
      _O015RegisterClinicScreenState();
}

class _O015RegisterClinicScreenState
    extends ConsumerState<O015RegisterClinicScreen> {
  late final TextEditingController _firstNameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _nameController;
  late final TextEditingController _copController;
  late final TextEditingController _clinicNameController;
  late final TextEditingController _clinicAddressController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TapGestureRecognizer _termsRecognizer;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () {
        if (mounted) {
          context.push('/patient/privacy-policy');
        }
      };
    final state = ref.read(registrationControllerProvider);
    final initialFirst = state.firstName.isNotEmpty
        ? state.firstName
        : (state.fullName.split(' ').isNotEmpty ? state.fullName.split(' ').first : '');
    final initialLast = state.lastName.isNotEmpty
        ? state.lastName
        : (state.fullName.split(' ').length > 1 ? state.fullName.split(' ').sublist(1).join(' ') : '');
    _firstNameController = TextEditingController(text: initialFirst);
    _lastNameController = TextEditingController(text: initialLast);
    _nameController = TextEditingController(text: state.fullName);
    _copController = TextEditingController(text: state.copNumber);
    _clinicNameController = TextEditingController(text: state.clinicName);
    _clinicAddressController = TextEditingController(text: state.clinicAddress);
    _emailController = TextEditingController(text: state.email);
    _passwordController = TextEditingController(text: state.password);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _nameController.dispose();
    _copController.dispose();
    _clinicNameController.dispose();
    _clinicAddressController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _termsRecognizer.dispose();
    super.dispose();
  }

  Future<void> _pickCredentialDocument() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );

    if (files.isNotEmpty) {
      final file = files.first;
      final bytes = await file.readAsBytes();
      ref.read(registrationControllerProvider.notifier).setCredentialFile(
            name: file.name,
            path: file.path,
            bytes: bytes,
          );
    }
  }

  Future<void> _handleSubmit() async {
    // Sync text controllers with state
    final notifier = ref.read(registrationControllerProvider.notifier);
    notifier.updateFirstName(_firstNameController.text);
    notifier.updateLastName(_lastNameController.text);
    notifier.updateFullName('${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'.trim());
    notifier.updateCopNumber(_copController.text);
    notifier.updateClinicName(_clinicNameController.text);
    notifier.updateClinicAddress(_clinicAddressController.text);
    notifier.updateEmail(_emailController.text);
    notifier.updatePassword(_passwordController.text);

    final res = await notifier.submitRegistration();

    if (!mounted) return;

    if (res['status'] == 'success') {
      context.go('/register/trial-success');
    } else if (res['status'] == 'cop_error') {
      // Si es formato inválido, mantenemos al usuario en O-015 con su mensaje visible
      // Si es un rechazo de servidor o conflicto con navegación, permitimos ir a O-046 si no fue error de formato local
      if (res.containsKey('navigate_to_error') && res['navigate_to_error'] == true) {
        context.push('/register/cop-error');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Verifica el número de colegiatura (COP).'),
            backgroundColor: AppColors.errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } else if (res['status'] == 'clinic_error') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Verifica los datos y la ubicación de la clínica.'),
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else if (res['status'] == 'error') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message'] ?? 'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.',
          ),
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(registrationControllerProvider);

    // Sincroniza inicialmente si el controlador está vacío y el estado contiene dirección
    if (_clinicAddressController.text.isEmpty && state.clinicAddress.isNotEmpty) {
      _clinicAddressController.text = state.clinicAddress;
    }

    final hasConfirmedAtLeastOnce = state.lastConfirmedAddress != null &&
        state.lastConfirmedAddress!.trim().isNotEmpty;
    final addressModifiedAfterConfirmation = hasConfirmedAtLeastOnce &&
        state.lastConfirmedAddress!.trim().toLowerCase() !=
            _clinicAddressController.text.trim().toLowerCase();
    final isLocationConfirmed = (state.locationConfirmed || hasConfirmedAtLeastOnce) &&
        !addressModifiedAfterConfirmation;

    final isDark = AppColors.isDark(context);

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.figmaDarkCard : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
            ),
            child: IconButton(
              icon: Icon(Icons.arrow_back_ios_new, size: 16, color: isDark ? Colors.white : AppColors.lightTextPrimary),
              onPressed: () => context.pop(),
            ),
          ),
        ),
        title: Text(
          'Registra tu Clínica',
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.lightTextPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. NOMBRES Y APELLIDOS
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildFieldLabel('NOMBRES', isDark),
                            _buildTextInput(
                              controller: _firstNameController,
                              hint: 'Ej. María',
                              prefixIcon: Icons.person_outline,
                              hasError: state.nameError != null,
                              isDark: isDark,
                              onChanged: (v) {
                                ref.read(registrationControllerProvider.notifier).updateFirstName(v);
                                ref.read(registrationControllerProvider.notifier).updateFullName('$v ${_lastNameController.text}'.trim());
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildFieldLabel('APELLIDOS', isDark),
                            _buildTextInput(
                              controller: _lastNameController,
                              hint: 'Ej. Pérez López',
                              prefixIcon: Icons.badge_outlined,
                              hasError: state.nameError != null,
                              isDark: isDark,
                              onChanged: (v) {
                                ref.read(registrationControllerProvider.notifier).updateLastName(v);
                                ref.read(registrationControllerProvider.notifier).updateFullName('${_firstNameController.text} $v'.trim());
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _buildFieldError(state.nameError),
                  const SizedBox(height: 16),

                  // 2. NÚMERO DE COLEGIATURA (COP)
                  _buildFieldLabel('NÚMERO DE COLEGIATURA (COP)', isDark),
                  _buildTextInput(
                    controller: _copController,
                    hint: 'Ej. 12345',
                    prefixIcon: Icons.tag,
                    keyboardType: TextInputType.number,
                    hasError: state.copError != null,
                    isDark: isDark,
                    onChanged: (v) => ref.read(registrationControllerProvider.notifier).updateCopNumber(v),
                  ),
                  _buildFieldError(state.copError),
                  const SizedBox(height: 16),

                  // 3. NOMBRE DE LA CLÍNICA
                  _buildFieldLabel('NOMBRE DE LA CLÍNICA', isDark),
                  _buildTextInput(
                    controller: _clinicNameController,
                    hint: 'Ej. Clínica Dental Sonrisa',
                    prefixIcon: Icons.business_outlined,
                    hasError: state.clinicError != null,
                    isDark: isDark,
                    onChanged: (v) => ref.read(registrationControllerProvider.notifier).updateClinicName(v),
                  ),
                  _buildFieldError(state.clinicError),
                  const SizedBox(height: 16),

                  // 4. UBICACIÓN DE LA CLÍNICA + PREVIEW MAPA
                  _buildFieldLabel('UBICACIÓN DE LA CLÍNICA', isDark),
                  _buildTextInput(
                    controller: _clinicAddressController,
                    hint: 'Ej. Jr. Dos de Mayo 450, Huánuco',
                    prefixIcon: Icons.location_on_outlined,
                    isDark: isDark,
                    onChanged: (v) {
                      ref.read(registrationControllerProvider.notifier).updateClinicAddress(v);
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),

                  // Map Preview Card
                  Container(
                    height: 120,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkCard : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Real mini Map preview reflecting actual selected coordinates
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: FlutterMap(
                              key: ValueKey('preview_${state.selectedLatitude.toStringAsFixed(4)}_${state.selectedLongitude.toStringAsFixed(4)}'),
                              options: MapOptions(
                                initialCenter: LatLng(state.selectedLatitude, state.selectedLongitude),
                                initialZoom: 15.0,
                                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.dentiscan.frontend',
                                  tileProvider: NetworkTileProvider(
                                    headers: {
                                      'User-Agent':
                                          'DentiScan/1.0 (academic-thesis; contact@dentiscan.pe; com.dentiscan.frontend)',
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Pin Marker with ripple
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: (isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue).withValues(alpha: 0.35),
                                blurRadius: 10,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(Icons.location_on, color: Colors.white, size: 20),
                        ),
                        // "Seleccionar en Mapa" Button
                        Positioned(
                          bottom: 10,
                          left: 12,
                          child: InkWell(
                            onTap: () {
                              final address = _clinicAddressController.text.trim();
                              final notifier = ref.read(registrationControllerProvider.notifier);
                              notifier.updateClinicAddress(_clinicAddressController.text);
                              if (address.isNotEmpty) {
                                notifier.searchAndSyncAddress(address);
                              }
                              context.push('/register/map');
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: isDark ? AppColors.figmaDarkCard : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue, width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.map_outlined, size: 14, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Seleccionar en Mapa',
                                    style: TextStyle(
                                      color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Badge de estado de confirmación de coordenadas
                        Positioned(
                          top: 10,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: addressModifiedAfterConfirmation
                                  ? const Color(0xFFD97706)
                                  : (isLocationConfirmed
                                      ? const Color(0xFF059669)
                                      : Colors.black.withValues(alpha: 0.65)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  addressModifiedAfterConfirmation
                                      ? Icons.warning_amber_rounded
                                      : (isLocationConfirmed
                                          ? Icons.check_circle
                                          : Icons.help_outline),
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  addressModifiedAfterConfirmation
                                      ? 'Reconfirmar'
                                      : (isLocationConfirmed
                                          ? 'Ubicación confirmada'
                                          : 'Ubicación pendiente'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildLocationStatusMessage(
                    state,
                    addressModifiedAfterConfirmation,
                    isLocationConfirmed,
                    isDark,
                  ),
                  const SizedBox(height: 16),

                  // 5. HORARIO DE ATENCIÓN
                  _buildFieldLabel('HORARIO DE ATENCIÓN', isDark),
                  InkWell(
                    onTap: () => context.push('/register/schedules'),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.figmaDarkCard : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.access_time, color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              state.scheduleSummaryText,
                              style: TextStyle(
                                color: isDark ? Colors.white : AppColors.lightTextPrimary,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right, color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextMuted, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 6. CORREO ELECTRÓNICO
                  _buildFieldLabel('CORREO ELECTRÓNICO', isDark),
                  _buildTextInput(
                    controller: _emailController,
                    hint: 'Ej. nombre@correo.com',
                    prefixIcon: Icons.mail_outline,
                    keyboardType: TextInputType.emailAddress,
                    hasError: state.emailError != null,
                    isDark: isDark,
                    onChanged: (v) => ref.read(registrationControllerProvider.notifier).updateEmail(v),
                  ),
                  _buildFieldError(state.emailError),
                  const SizedBox(height: 16),

                  // 7. CONTRASEÑA
                  _buildFieldLabel('CONTRASEÑA', isDark),
                  _buildTextInput(
                    controller: _passwordController,
                    hint: 'Crear una contraseña',
                    prefixIcon: Icons.lock_outline,
                    obscureText: _obscurePassword,
                    hasError: state.passwordError != null,
                    isDark: isDark,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    onChanged: (v) => ref.read(registrationControllerProvider.notifier).updatePassword(v),
                  ),
                  _buildFieldError(state.passwordError),
                  const SizedBox(height: 16),

                  // 8. CREDENCIALES PROFESIONALES (UPLOAD BOX)
                  _buildFieldLabel('CREDENCIALES', isDark),
                  InkWell(
                    onTap: _pickCredentialDocument,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.figmaDarkCard : AppColors.primaryBlueLight,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? AppColors.figmaDarkBorder : AppColors.primaryBlueBorder,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            state.credentialFileName != null ? Icons.check_circle : Icons.cloud_upload_outlined,
                            size: 38,
                            color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            state.credentialFileName ?? 'Subir Credenciales Profesionales',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'PDF o JPG, máx 5MB',
                            style: TextStyle(
                              color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 9. Checkbox Consentimiento Ley 29733 (Variante 1 / 2)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            key: const Key('o015_consent_checkbox'),
                            value: state.consentAccepted,
                            onChanged: (val) {
                              ref
                                  .read(registrationControllerProvider.notifier)
                                  .toggleConsent(val ?? false);
                            },
                            activeColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                            checkColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                            side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1), width: 1.5),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              ref
                                  .read(registrationControllerProvider.notifier)
                                  .toggleConsent(!state.consentAccepted);
                            },
                            child: Text.rich(
                              TextSpan(
                                text: 'Acepto los ',
                                style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary, fontSize: 13, height: 1.4),
                                children: [
                                  TextSpan(
                                    text: 'términos y el tratamiento de mis datos personales (Ley N.° 29733).',
                                    style: TextStyle(
                                      color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    recognizer: _termsRecognizer,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  if (state.generalError != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              state.generalError!,
                              style: TextStyle(
                                color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 10. Main Submit Button
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: state.isLoading ? null : _handleSubmit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27),
                        ),
                      ),
                      child: state.isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Crear Cuenta de Odontólogo',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label, [bool isDark = false]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        label,
        style: TextStyle(
          color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildFieldError(String? error) {
    if (error == null || error.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6.0, left: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2.0),
            child: Icon(Icons.error_outline_rounded, color: AppColors.errorRed, size: 14),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              error,
              style: const TextStyle(
                color: AppColors.errorRed,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextInput({
    required TextEditingController controller,
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
    bool obscureText = false,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    bool hasError = false,
    bool isDark = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.figmaDarkSurface : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasError ? AppColors.errorRed : (isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
          width: hasError ? 1.5 : 1.0,
        ),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: TextStyle(color: isDark ? AppColors.figmaDarkText : AppColors.lightTextPrimary, fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF94A3B8), fontSize: 14),
          prefixIcon: Icon(
            prefixIcon,
            color: hasError ? AppColors.errorRed : (isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary),
            size: 20,
          ),
          suffixIcon: suffixIcon,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        ),
      ),
    );
  }
  Widget _buildLocationStatusMessage(
    RegistrationState state,
    bool addressModifiedAfterConfirmation,
    bool isLocationConfirmed, [
    bool isDark = false,
  ]) {
    if (addressModifiedAfterConfirmation) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isDark ? const Color(0xFF92400E) : const Color(0xFFFDE68A)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFD97706)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Has modificado la dirección escrita. Pulsa «Seleccionar en Mapa» para reconfirmar la ubicación exacta.',
                style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309), height: 1.3),
              ),
            ),
          ],
        ),
      );
    }

    if (isLocationConfirmed) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isDark ? const Color(0xFF047857) : const Color(0xFFA7F3D0)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF059669)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Ubicación confirmada en el mapa (${state.selectedLatitude.toStringAsFixed(4)}, ${state.selectedLongitude.toStringAsFixed(4)}). Puedes pulsar «Seleccionar en Mapa» si deseas ajustarla.',
                style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46), height: 1.3),
              ),
            ),
          ],
        ),
      );
    }

    final guideText = (state.geocodingNotice != null && state.geocodingNotice!.isNotEmpty)
        ? state.geocodingNotice!
        : 'Ingresa la dirección y pulsa «Seleccionar en Mapa» para verificar y confirmar la ubicación exacta de la clínica.';

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.figmaDarkCard : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              guideText,
              style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkText : const Color(0xFF475569), height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
