import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';
import '../../appointments/data/appointment_repository.dart';
import '../data/account_repository.dart';

/// Pantalla Oficial de Edición de Perfil Clínico del Odontólogo
/// Basada exactamente en el diseño Figma O-039 · Editar Perfil Clínico (Node ID: 1984:82568)
class O088DentistProfileScreen extends StatefulWidget {
  final AccountRepository? repository;
  final AppointmentRepository? appointmentRepository;

  const O088DentistProfileScreen({
    super.key,
    this.repository,
    this.appointmentRepository,
  });

  @override
  State<O088DentistProfileScreen> createState() => _O088DentistProfileScreenState();
}

class _O088DentistProfileScreenState extends State<O088DentistProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AccountRepository _repository;
  late final AppointmentRepository _appointmentRepository;
  final _tokenStorage = TokenStorage();

  late TextEditingController _firstNameController;
  late TextEditingController _lastNameController;
  late TextEditingController _copController;
  late TextEditingController _phoneController;
  late TextEditingController _secondaryPhoneController;
  late TextEditingController _bioController;

  // Controladores de Seguridad
  late TextEditingController _oldPasswordController;
  late TextEditingController _newPasswordController;
  late TextEditingController _confirmPasswordController;
  bool _obscureOldPassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  // Estado de Fotografía de Perfil (Figma O-039)
  String? _savedProfilePhotoUrl;
  Uint8List? _selectedImageBytes;
  String? _selectedImageName;

  String _selectedSpecialty = 'Odontología General';
  String _clinicName = '';
  String _clinicAddress = '';
  bool _phoneVisible = true;
  bool _emailVisible = true;
  bool _isLoading = true;
  bool _isSaving = false;

  final List<String> _specialties = [
    'Odontología General',
    'Ortodoncia y Ortopedia Maxilar',
    'Endodoncia',
    'Periodoncia e Implantología',
    'Odontopediatría',
    'Rehabilitación Oral',
    'Cirugía Bucal y Maxilofacial',
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AccountRepository();
    _appointmentRepository = widget.appointmentRepository ?? AppointmentRepository();

    _firstNameController = TextEditingController();
    _lastNameController = TextEditingController();
    _copController = TextEditingController();
    _phoneController = TextEditingController();
    _secondaryPhoneController = TextEditingController();
    _bioController = TextEditingController();

    _oldPasswordController = TextEditingController();
    _newPasswordController = TextEditingController();
    _confirmPasswordController = TextEditingController();

    _loadProfile();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _copController.dispose();
    _phoneController.dispose();
    _secondaryPhoneController.dispose();
    _bioController.dispose();

    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    try {
      final p = await _repository.getProfile();
      if (mounted) {
        setState(() {
          _firstNameController.text = p['first_name'] ?? '';
          _lastNameController.text = p['last_name'] ?? '';
          _copController.text = p['cop_number'] ?? '';
          _phoneController.text = p['phone'] ?? '';
          _secondaryPhoneController.text = p['secondary_phone'] ?? '';
          _bioController.text = p['bio'] ?? '';
          _phoneVisible = p['phone_visible'] ?? true;
          _emailVisible = p['email_visible'] ?? true;

          if (p['clinic_name'] != null && (p['clinic_name'] as String).isNotEmpty) {
            _clinicName = p['clinic_name'];
          }
          if (p['clinic_address'] != null && (p['clinic_address'] as String).isNotEmpty) {
            _clinicAddress = p['clinic_address'];
          }

          final spec = p['specialty'] as String?;
          if (spec != null && _specialties.contains(spec)) {
            _selectedSpecialty = spec;
          } else if (spec != null && spec.isNotEmpty) {
            _specialties.add(spec);
            _selectedSpecialty = spec;
          }

          final photo = p['profile_photo_url'] as String?;
          if (photo != null && photo.isNotEmpty) {
            _savedProfilePhotoUrl = photo;
          }

          _isLoading = false;
        });
      }

      // Cargar datos reales de la clínica registrada del odontólogo
      await _loadClinicDataOnly();

      final localPhoto = await _tokenStorage.getProfilePhotoLocal();
      if (mounted && _savedProfilePhotoUrl == null && localPhoto != null && localPhoto.isNotEmpty) {
        setState(() => _savedProfilePhotoUrl = localPhoto);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _formatAndSetClinicAddress(ClinicDetailModel clinic) {
    final baseAddress = clinic.address.trim();
    final district = clinic.district.trim();
    final city = clinic.city.trim();

    final parts = <String>[];
    if (baseAddress.isNotEmpty) {
      parts.add(baseAddress);
    }

    final lowerBase = baseAddress.toLowerCase();
    final hasDistrict = district.isNotEmpty && !lowerBase.contains(district.toLowerCase());
    if (hasDistrict) {
      parts.add(district);
    }

    final hasCity = city.isNotEmpty &&
        city.toLowerCase() != district.toLowerCase() &&
        !lowerBase.contains(city.toLowerCase());
    if (hasCity) {
      parts.add(city);
    }

    _clinicAddress = parts.isNotEmpty ? parts.join(', ') : baseAddress;
  }

  Future<void> _loadClinicDataOnly() async {
    try {
      final clinic = await _appointmentRepository.getMyClinic();
      if (mounted) {
        setState(() {
          if (clinic.name.isNotEmpty) {
            _clinicName = clinic.name;
          }
          _formatAndSetClinicAddress(clinic);
        });
      }
    } catch (_) {}
  }

  Future<void> _pickProfilePhoto() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      );
      if (files.isNotEmpty) {
        final file = files.first;
        final bytes = await file.readAsBytes();
        if (mounted) {
          setState(() {
            _selectedImageBytes = bytes;
            _selectedImageName = file.name;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Foto seleccionada. Recuerde pulsar "Guardar Cambios de Perfil" para persistir.'),
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al seleccionar imagen: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    // Validación de seguridad si se ingresó algún dato de contraseña
    final oldPass = _oldPasswordController.text;
    final newPass = _newPasswordController.text;
    final confirmPass = _confirmPasswordController.text;
    final wantsPasswordChange = oldPass.isNotEmpty || newPass.isNotEmpty || confirmPass.isNotEmpty;

    if (wantsPasswordChange) {
      if (oldPass.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Debe ingresar su contraseña actual para establecer una nueva.'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
      if (newPass.length < 8) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('La nueva contraseña debe tener al menos 8 caracteres.'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
      if (newPass != confirmPass) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('La nueva contraseña y su confirmación no coinciden.'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      // 1. Si se seleccionó una nueva foto, subirla al backend
      if (_selectedImageBytes != null) {
        final photoResult = await _repository.uploadProfilePhoto(
          bytes: _selectedImageBytes!,
          filename: _selectedImageName ?? 'profile_photo.png',
        );
        _savedProfilePhotoUrl = photoResult['profile_photo_url'] as String?;
        if (_savedProfilePhotoUrl != null) {
          await _tokenStorage.saveProfilePhotoLocal(_savedProfilePhotoUrl!);
        }
        _selectedImageBytes = null;
        _selectedImageName = null;
      }

      // 2. Guardar datos de perfil profesional
      final req = {
        'first_name': _firstNameController.text.trim(),
        'last_name': _lastNameController.text.trim(),
        'specialty': _selectedSpecialty,
        'phone': _phoneController.text.trim(),
        'secondary_phone': _secondaryPhoneController.text.trim(),
        'bio': _bioController.text.trim(),
        'phone_visible': _phoneVisible,
        'email_visible': _emailVisible,
      };

      await _repository.updateProfile(req);

      // 3. Modificar contraseña si corresponde
      if (wantsPasswordChange) {
        await _repository.changePassword(
          oldPassword: oldPass,
          newPassword: newPass,
        );
        _oldPasswordController.clear();
        _newPasswordController.clear();
        _confirmPasswordController.clear();
      }

      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perfil profesional actualizado correctamente'),
            backgroundColor: Color(0xFF0D9488),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Widget _buildSectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8, top: 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color(0xFF94A3B8),
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    required String labelText,
    required IconData prefixIcon,
    String? hintText,
    String? helperText,
    Widget? suffixIcon,
    Color? fillColor,
    bool readOnly = false,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: const TextStyle(
        color: Color(0xFF64748B),
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      hintText: hintText,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      helperText: helperText,
      helperStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
      filled: true,
      fillColor: fillColor ?? (readOnly ? const Color(0xFFF1F5F9) : Colors.white),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      prefixIcon: Icon(prefixIcon, color: const Color(0xFF94A3B8), size: 20),
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  Widget _buildInitialsAvatar() {
    final fn = _firstNameController.text.trim();
    final ln = _lastNameController.text.trim();
    final ini = '${fn.isNotEmpty ? fn[0] : ''}${ln.isNotEmpty ? ln[0] : ''}'.toUpperCase();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFCCFBF1), Color(0xFF0D9488)],
        ),
      ),
      child: Center(
        child: Text(
          ini.isNotEmpty ? ini : 'VP',
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: InkWell(
              onTap: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  context.go('/settings');
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Center(
                  child: Icon(
                    Icons.arrow_back_ios_new,
                    size: 16,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
            ),
          ),
        ),
        title: const Text(
          'Editar Perfil Clínico',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 17,
            color: Color(0xFF0F172A),
          ),
        ),
        shape: const Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. ZONA SUPERIOR BLANCA: FOTOGRAFÍA CIRCULAR Y SUBIR FOTO (Figma O-039)
                  Container(
                    width: double.infinity,
                    color: Colors.white,
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: _pickProfilePhoto,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFFF1F5F9),
                                  border: Border.all(
                                    color: const Color(0xFFCBD5E1),
                                    width: 2.5,
                                  ),
                                ),
                                child: ClipOval(
                                  child: _selectedImageBytes != null
                                      ? Image.memory(
                                          _selectedImageBytes!,
                                          fit: BoxFit.cover,
                                        )
                                      : (_savedProfilePhotoUrl != null &&
                                              _savedProfilePhotoUrl!.isNotEmpty)
                                          ? Image.network(
                                              ApiConfig.fullMediaUrl(_savedProfilePhotoUrl!),
                                              fit: BoxFit.cover,
                                              errorBuilder: (ctx, err, stack) =>
                                                  _buildInitialsAvatar(),
                                            )
                                          : _buildInitialsAvatar(),
                                ),
                              ),
                              Positioned(
                                right: 2,
                                bottom: 2,
                                child: Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F172A),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        InkWell(
                          key: const Key('upload_photo_button'),
                          onTap: _pickProfilePhoto,
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            child: Text(
                              'Subir nueva foto',
                              style: TextStyle(
                                color: Color(0xFF0284C7),
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: const Color(0xFFE2E8F0)),

                  // 2. CUERPO CON TARJETAS BLANCAS SEGÚN FIGMA O-039
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // A. TARJETA RESUMEN «NOMBRE COMPLETO Y GRADO» (Figma O-039)
                          _buildSectionLabel('NOMBRE COMPLETO Y GRADO'),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0F2FE),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.medical_services_outlined,
                                    color: Color(0xFF0284C7),
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        () {
                                          final fn = _firstNameController.text.trim();
                                          final ln = _lastNameController.text.trim();
                                          final full = '$fn $ln'.trim();
                                          return full.isNotEmpty ? 'Dr(a). $full' : 'Dr(a). Valentin Paredes';
                                        }(),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Colegiatura: COP ${_copController.text} • $_selectedSpecialty',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // B. NOMBRES Y APELLIDOS SEPARADOS (PO: Editables por separado)
                          _buildSectionLabel('DATOS PERSONALES'),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _firstNameController,
                                  decoration: _buildInputDecoration(
                                    labelText: 'Nombres *',
                                    prefixIcon: Icons.person_outline,
                                    hintText: 'Ej. Valentin',
                                  ),
                                  validator: (v) => v == null || v.trim().isEmpty ? 'El nombre es obligatorio' : null,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                  controller: _lastNameController,
                                  decoration: _buildInputDecoration(
                                    labelText: 'Apellidos *',
                                    prefixIcon: Icons.badge_outlined,
                                    hintText: 'Ej. Paredes',
                                  ),
                                  validator: (v) => v == null || v.trim().isEmpty ? 'El apellido es obligatorio' : null,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // C. COLEGIATURA Y ESPECIALIDAD (Figma O-039)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildSectionLabel('N° COLEGIATURA'),
                                    TextFormField(
                                      controller: _copController,
                                      readOnly: true,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A),
                                      ),
                                      decoration: _buildInputDecoration(
                                        labelText: 'N° Colegiatura',
                                        prefixIcon: Icons.verified,
                                        helperText: 'Validada institucionalmente',
                                        readOnly: true,
                                      ).copyWith(
                                        prefixIcon: const Icon(
                                          Icons.verified,
                                          color: Color(0xFF0D9488),
                                          size: 20,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildSectionLabel('ESPECIALIDAD'),
                                    Container(
                                      height: 52,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: _selectedSpecialty,
                                          isExpanded: true,
                                          icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF64748B)),
                                          items: _specialties
                                              .map((s) => DropdownMenuItem(
                                                    value: s,
                                                    child: Text(
                                                      s,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        color: Color(0xFF0F172A),
                                                        fontWeight: FontWeight.w500,
                                                      ),
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ))
                                              .toList(),
                                          onChanged: (v) {
                                            if (v != null) setState(() => _selectedSpecialty = v);
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // D. NOMBRE Y DIRECCIÓN DE CLÍNICA (Figma O-039 + Reutiliza Configurar Clínica)
                          _buildSectionLabel('NOMBRE Y DIRECCIÓN DE CLÍNICA'),
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              key: const Key('clinic_config_card'),
                              borderRadius: BorderRadius.circular(16),
                              onTap: () async {
                                await context.push('/settings/clinic');
                                if (mounted) {
                                  _loadClinicDataOnly();
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFCCFBF1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.location_on,
                                        color: Color(0xFF0D9488),
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _clinicName.isNotEmpty ? _clinicName : 'Clínica no registrada',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            _clinicAddress.isNotEmpty
                                                ? _clinicAddress
                                                : 'Toque para configurar dirección y horarios',
                                            style: const TextStyle(
                                              color: Color(0xFF64748B),
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: Color(0xFF94A3B8),
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // E. CONTACTO Y RESEÑA (Funcionalidad Aprobada)
                          _buildSectionLabel('CONTACTO Y RESEÑA'),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: _buildInputDecoration(
                              labelText: 'Teléfono Principal',
                              prefixIcon: Icons.phone_outlined,
                              hintText: '+51 987 654 321',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _secondaryPhoneController,
                            keyboardType: TextInputType.phone,
                            decoration: _buildInputDecoration(
                              labelText: 'Teléfono Secundario / Consultorio',
                              prefixIcon: Icons.phone_android_outlined,
                              hintText: '+51 062 512345',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _bioController,
                            maxLines: 3,
                            decoration: _buildInputDecoration(
                              labelText: 'Reseña Profesional y Biografía',
                              prefixIcon: Icons.description_outlined,
                              hintText: 'Describa su trayectoria clínica y enfoque de atención...',
                            ),
                          ),
                          const SizedBox(height: 18),

                          // F. VISIBILIDAD PARA PACIENTES (Funcionalidad Aprobada)
                          _buildSectionLabel('VISIBILIDAD PARA PACIENTES'),
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            clipBehavior: Clip.antiAlias,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                              children: [
                                SwitchListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                  title: const Text(
                                    'Mostrar Teléfono a Pacientes',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Permite contacto directo para consultas y citas',
                                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                  value: _phoneVisible,
                                  onChanged: (v) => setState(() => _phoneVisible = v),
                                  activeThumbColor: const Color(0xFF0D9488),
                                ),
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  indent: 16,
                                  endIndent: 16,
                                  color: Color(0xFFF1F5F9),
                                ),
                                SwitchListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                  title: const Text(
                                    'Mostrar Correo a Pacientes',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Visible en ficha de clínica y comprobantes electrónicos',
                                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                  value: _emailVisible,
                                  onChanged: (v) => setState(() => _emailVisible = v),
                                  activeThumbColor: const Color(0xFF0D9488),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                          // G. SEGURIDAD (Figma O-039)
                          _buildSectionLabel('SEGURIDAD'),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE0F2FE),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(
                                        Icons.shield_outlined,
                                        color: Color(0xFF0284C7),
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Text(
                                      'Actualización de Contraseña',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Deje estos campos en blanco si no desea modificar su contraseña de acceso.',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _oldPasswordController,
                                  obscureText: _obscureOldPassword,
                                  decoration: _buildInputDecoration(
                                    labelText: 'Contraseña Antigua',
                                    prefixIcon: Icons.lock_outline,
                                    fillColor: const Color(0xFFF8FAFC),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscureOldPassword ? Icons.visibility_off : Icons.visibility,
                                        color: const Color(0xFF64748B),
                                        size: 20,
                                      ),
                                      onPressed: () => setState(() => _obscureOldPassword = !_obscureOldPassword),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _newPasswordController,
                                  obscureText: _obscureNewPassword,
                                  decoration: _buildInputDecoration(
                                    labelText: 'Nueva Contraseña',
                                    prefixIcon: Icons.lock_reset_outlined,
                                    helperText: 'Mínimo 8 caracteres',
                                    fillColor: const Color(0xFFF8FAFC),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscureNewPassword ? Icons.visibility_off : Icons.visibility,
                                        color: const Color(0xFF64748B),
                                        size: 20,
                                      ),
                                      onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _confirmPasswordController,
                                  obscureText: _obscureConfirmPassword,
                                  decoration: _buildInputDecoration(
                                    labelText: 'Confirmar Nueva Contraseña',
                                    prefixIcon: Icons.lock_outline,
                                    fillColor: const Color(0xFFF8FAFC),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscureConfirmPassword ? Icons.visibility_off : Icons.visibility,
                                        color: const Color(0xFF64748B),
                                        size: 20,
                                      ),
                                      onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
      // 8. Botón Fijo Abajo (Sticky Bottom Bar - Figma O-039)
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              offset: const Offset(0, -3),
              blurRadius: 8,
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 52,
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('save_profile_button'),
              onPressed: _isSaving ? null : _saveProfile,
              icon: _isSaving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined, color: Colors.white, size: 20),
              label: Text(
                _isSaving ? 'Guardando...' : 'Guardar Cambios de Perfil',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A), // Dark navy Figma O-039
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
