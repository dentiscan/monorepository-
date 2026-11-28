import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/storage/token_storage.dart';
import '../../auth/presentation/controllers/auth_controller.dart';

/// Pantalla Oficial P-031 · Editar Perfil del Paciente (Figma Node 1984:39501)
/// Permite al paciente actualizar sus datos de contacto y gestionar opcionalmente su contraseña.
class P031PatientEditProfileScreen extends ConsumerStatefulWidget {
  const P031PatientEditProfileScreen({super.key});

  @override
  ConsumerState<P031PatientEditProfileScreen> createState() =>
      _P031PatientEditProfileScreenState();
}

class _P031PatientEditProfileScreenState
    extends ConsumerState<P031PatientEditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _firstNameController;
  late TextEditingController _lastNameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _currentPasswordController;
  late TextEditingController _newPasswordController;
  late TextEditingController _confirmPasswordController;

  File? _selectedImageFile;
  String? _currentPhotoUrl;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final authState = ref.read(authControllerProvider);

    // Resolver Nombre y Apellido sin dividir arbitrariamente por espacios si ya están almacenados
    String initialFirst = authState.patientFirstName ?? '';
    String initialLast = authState.patientLastName ?? '';

    if (initialFirst.isEmpty && initialLast.isEmpty) {
      final currentFullName = authState.patientName ??
          (authState.userData?['name'] as String?) ??
          '';
      if (currentFullName.isNotEmpty) {
        final parts = currentFullName.trim().split(RegExp(r'\s+'));
        if (parts.length == 1) {
          initialFirst = parts[0];
          initialLast = '';
        } else if (parts.length == 2) {
          initialFirst = parts[0];
          initialLast = parts[1];
        } else {
          // Si tiene 3 o más palabras (ej: Juan Carlos Pérez)
          initialFirst = parts.sublist(0, parts.length - 1).join(' ');
          initialLast = parts.last;
        }
      } else {
        initialFirst = '';
        initialLast = '';
      }
    }

    final currentEmail = authState.userEmail ??
        (authState.userData?['user'] as Map?)?['email'] as String? ??
        (authState.userData?['email'] as String?) ??
        '';
    final currentPhone = authState.patientPhone ??
        (authState.userData?['patient'] as Map?)?['phone'] as String? ??
        (authState.userData?['user']?['patient_profile'] as Map?)?['phone'] as String? ??
        '';

    _currentPhotoUrl = authState.patientProfilePhotoUrl;

    _firstNameController = TextEditingController(text: initialFirst);
    _lastNameController = TextEditingController(text: initialLast);
    _emailController = TextEditingController(text: currentEmail);
    _phoneController = TextEditingController(text: currentPhone);
    _currentPasswordController = TextEditingController();
    _newPasswordController = TextEditingController();
    _confirmPasswordController = TextEditingController();

    _loadLocalStoredDetails();
  }

  Future<void> _loadLocalStoredDetails() async {
    try {
      final details = await TokenStorage().getPatientDetailsLocal();
      final localPhoto = await TokenStorage().getProfilePhotoLocal();
      final localEmail = await TokenStorage().getRememberedEmail();
      if (mounted) {
        setState(() {
          if (_firstNameController.text.isEmpty && details['first_name'] != null && details['first_name']!.isNotEmpty) {
            _firstNameController.text = details['first_name']!;
          }
          if (_lastNameController.text.isEmpty && details['last_name'] != null && details['last_name']!.isNotEmpty) {
            _lastNameController.text = details['last_name']!;
          }
          if (_phoneController.text.isEmpty && details['phone'] != null && details['phone']!.isNotEmpty) {
            _phoneController.text = details['phone']!;
          }
          if (_emailController.text.isEmpty && localEmail != null && localEmail.isNotEmpty) {
            _emailController.text = localEmail;
          }
          if ((_currentPhotoUrl == null || _currentPhotoUrl!.isEmpty) && localPhoto != null && localPhoto.isNotEmpty) {
            _currentPhotoUrl = localPhoto;
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _getInitials() {
    final fn = _firstNameController.text.trim();
    final ln = _lastNameController.text.trim();
    if (fn.isNotEmpty && ln.isNotEmpty) {
      return '${fn[0]}${ln[0]}'.toUpperCase();
    } else if (fn.isNotEmpty) {
      return fn.substring(0, fn.length >= 2 ? 2 : 1).toUpperCase();
    }
    return 'AL';
  }

  Future<void> _showImageSourceSelection() async {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;

    showModalBottomSheet(
      context: context,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cambiar Foto de Perfil',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Seleccione una opción para actualizar su avatar',
                style: TextStyle(fontSize: 12, color: textSecondary),
              ),
              const SizedBox(height: 16),
              ListTile(
                key: const Key('p031_pick_camera_option'),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF0284C7)),
                ),
                title: Text('Tomar fotografía', style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text('Usar la cámara del dispositivo', style: TextStyle(color: textSecondary, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
              ListTile(
                key: const Key('p031_pick_gallery_option'),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.photo_library_rounded, color: Color(0xFF059669)),
                ),
                title: Text('Elegir de la galería', style: TextStyle(color: textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text('Seleccionar una imagen existente', style: TextStyle(color: textSecondary, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  key: const Key('p031_cancel_picker_button'),
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('Cancelar', style: TextStyle(color: textSecondary, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (picked == null) return;

      final file = File(picked.path);
      if (!await file.exists()) return;

      if (!mounted) return;
      _showImagePreviewDialog(file);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo acceder al selector de imágenes: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  void _showImagePreviewDialog(File file) {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Previsualización de Fotografía',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Confirme si desea aplicar esta fotografía a su perfil.',
              style: TextStyle(fontSize: 12, color: textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.file(
                file,
                width: 180,
                height: 180,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            key: const Key('p031_preview_cancel_button'),
            onPressed: () {
              Navigator.pop(dialogCtx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Selección de fotografía cancelada'),
                  duration: Duration(seconds: 1),
                ),
              );
            },
            child: Text('Cancelar', style: TextStyle(color: textSecondary, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            key: const Key('p031_preview_confirm_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.patientBluePrimary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              setState(() {
                _selectedImageFile = file;
              });
              Navigator.pop(dialogCtx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Fotografía seleccionada correctamente. Guarde para aplicar.'),
                  backgroundColor: AppColors.patientSuccess,
                  duration: Duration(seconds: 2),
                ),
              );
            },
            child: const Text('Confirmar Selección', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    final currentPass = _currentPasswordController.text.trim();
    final newPass = _newPasswordController.text.trim();
    final confirmPass = _confirmPasswordController.text.trim();

    // Validar cambio de contraseña si el usuario introdujo datos en la sección
    final isChangingPassword = currentPass.isNotEmpty || newPass.isNotEmpty || confirmPass.isNotEmpty;

    if (isChangingPassword) {
      if (currentPass.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Debe ingresar su contraseña actual para cambiarla.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
        return;
      }
      if (newPass.length < 8) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('La nueva contraseña debe tener al menos 8 caracteres.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
        return;
      }
      if (newPass != confirmPass) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Las contraseñas no coinciden.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);

    // 1. Si hay cambio de contraseña, ejecutarlo contra el backend real
    if (isChangingPassword) {
      final pwResult = await ref.read(authControllerProvider.notifier).changePatientPassword(
            oldPassword: currentPass,
            newPassword: newPass,
          );

      if (pwResult['success'] != true) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(pwResult['message']?.toString() ?? 'Error al actualizar contraseña.'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
        return;
      }
    }

    // 2. Si hay nueva foto seleccionada, subirla al backend real
    if (_selectedImageFile != null) {
      final photoRes = await ref.read(authControllerProvider.notifier).uploadPatientPhoto(_selectedImageFile!.path);
      if (photoRes['success'] != true) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(photoRes['message']?.toString() ?? 'Error al subir la fotografía de perfil.'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
        return;
      }
      _currentPhotoUrl = photoRes['photoUrl']?.toString();
    }

    // 3. Persistir Nombre, Apellido y Teléfono en PostgreSQL y localmente
    final profRes = await ref.read(authControllerProvider.notifier).updatePatientProfile(
          firstName: _firstNameController.text.trim(),
          lastName: _lastNameController.text.trim(),
          phone: _phoneController.text.trim(),
        );

    if (profRes['success'] != true) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(profRes['message']?.toString() ?? 'Error al actualizar perfil de paciente.'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Perfil actualizado correctamente',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.patientSuccess,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    try {
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/patient/dashboard');
      }
    } catch (_) {
      Navigator.of(context).maybePop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;
    final inputBg = isDark ? const Color(0xFF162032) : const Color(0xFFF8FAFC);

    final initials = _getInitials();

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && mounted) {
          try {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patient/dashboard');
            }
          } catch (_) {}
        }
      },
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: cardBg,
          elevation: 0.5,
          leading: IconButton(
            key: const Key('p031_back_button'),
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 18),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/patient/dashboard');
              }
            },
          ),
        title: Text(
          'Editar Perfil',
          style: TextStyle(
            color: textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Avatar con cámara funcional
                Center(
                  child: Column(
                    children: [
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 46,
                            backgroundColor: isDark ? const Color(0xFF1E2D42) : const Color(0xFFE0F2FE),
                            backgroundImage: _selectedImageFile != null
                                ? FileImage(_selectedImageFile!) as ImageProvider
                                : (_currentPhotoUrl != null && _currentPhotoUrl!.isNotEmpty
                                    ? NetworkImage(ApiConfig.fullMediaUrl(_currentPhotoUrl!)) as ImageProvider
                                    : null),
                            onBackgroundImageError: _currentPhotoUrl != null
                                ? (_, error) {
                                    if (mounted) setState(() => _currentPhotoUrl = null);
                                  }
                                : null,
                            child: (_selectedImageFile == null &&
                                    (_currentPhotoUrl == null || _currentPhotoUrl!.isEmpty))
                                ? Text(
                                    initials,
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7),
                                    ),
                                  )
                                : null,
                          ),
                          GestureDetector(
                            key: const Key('p031_camera_icon_button'),
                            onTap: _showImageSourceSelection,
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: AppColors.patientBluePrimary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: cardBg,
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.camera_alt,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        key: const Key('p031_change_photo_button'),
                        onPressed: _showImageSourceSelection,
                        icon: const Icon(Icons.photo_library_outlined, size: 16),
                        label: const Text('Cambiar foto de perfil'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.patientBluePrimary,
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // SECCIÓN 1: INFORMACIÓN PERSONAL
                Text(
                  'INFORMACIÓN PERSONAL',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: textSecondary,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderCol),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. NOMBRE (Figma Node 1984:39501)
                      Text(
                        'NOMBRE',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textSecondary, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_first_name_field'),
                        controller: _firstNameController,
                        style: TextStyle(fontSize: 14, color: textPrimary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.person_outline_rounded, color: textSecondary, size: 20),
                          hintText: 'Ingrese sus nombres',
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: AppColors.patientBluePrimary),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'El nombre no puede estar vacío';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // 2. APELLIDO (Figma Node 1984:39501)
                      Text(
                        'APELLIDO',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textSecondary, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_last_name_field'),
                        controller: _lastNameController,
                        style: TextStyle(fontSize: 14, color: textPrimary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.badge_outlined, color: textSecondary, size: 20),
                          hintText: 'Ingrese sus apellidos',
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: AppColors.patientBluePrimary),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'El apellido no puede estar vacío';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // 3. CORREO ELECTRÓNICO (Solo lectura)
                      Text(
                        'CORREO ELECTRÓNICO (No editable)',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textSecondary, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_email_field'),
                        controller: _emailController,
                        readOnly: true,
                        style: TextStyle(fontSize: 14, color: textSecondary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.email_outlined, color: textSecondary, size: 20),
                          suffixIcon: Icon(Icons.lock_outline_rounded, color: textSecondary, size: 18),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 4. NÚMERO DE TELÉFONO
                      Text(
                        'NÚMERO DE TELÉFONO',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textSecondary, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_phone_field'),
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        style: TextStyle(fontSize: 14, color: textPrimary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.phone_outlined, color: textSecondary, size: 20),
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: AppColors.patientBluePrimary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // SECCIÓN 2: SEGURIDAD (Cambio real de contraseña)
                Text(
                  'SEGURIDAD Y CONTRASEÑA',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: textSecondary,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Completa estos campos únicamente si deseas cambiar tu contraseña actual.',
                  style: TextStyle(fontSize: 11, color: textSecondary),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderCol),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Contraseña actual
                      Text(
                        'Contraseña Actual',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_current_password_field'),
                        controller: _currentPasswordController,
                        obscureText: _obscureCurrent,
                        style: TextStyle(fontSize: 14, color: textPrimary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.lock_outline_rounded, color: textSecondary, size: 20),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureCurrent ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              color: textSecondary,
                              size: 18,
                            ),
                            onPressed: () => setState(() => _obscureCurrent = !_obscureCurrent),
                          ),
                          hintText: '••••••••',
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Nueva Contraseña
                      Text(
                        'Nueva Contraseña',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_new_password_field'),
                        controller: _newPasswordController,
                        obscureText: _obscureNew,
                        style: TextStyle(fontSize: 14, color: textPrimary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.vpn_key_outlined, color: textSecondary, size: 20),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureNew ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              color: textSecondary,
                              size: 18,
                            ),
                            onPressed: () => setState(() => _obscureNew = !_obscureNew),
                          ),
                          hintText: 'Mínimo 8 caracteres',
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Confirmar Nueva Contraseña
                      Text(
                        'Confirmar Nueva Contraseña',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: const Key('p031_confirm_password_field'),
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirm,
                        style: TextStyle(fontSize: 14, color: textPrimary),
                        decoration: InputDecoration(
                          prefixIcon: Icon(Icons.check_circle_outline_rounded, color: textSecondary, size: 20),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              color: textSecondary,
                              size: 18,
                            ),
                            onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                          ),
                          hintText: 'Repite la nueva contraseña',
                          filled: true,
                          fillColor: inputBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: borderCol),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Botón Guardar Cambios
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    key: const Key('p031_save_button'),
                    onPressed: _isSaving ? null : _handleSave,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check_rounded, size: 20),
                    label: Text(
                      _isSaving ? 'Guardando...' : 'Guardar Cambios',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
}
