import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';

class O103ClinicConfigScreen extends ConsumerStatefulWidget {
  final AppointmentRepository? repository;

  const O103ClinicConfigScreen({super.key, this.repository});

  @override
  ConsumerState<O103ClinicConfigScreen> createState() => _O103ClinicConfigScreenState();
}

class _O103ClinicConfigScreenState extends ConsumerState<O103ClinicConfigScreen> {
  late final AppointmentRepository _repository;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  double _tempLat = -9.9306;
  double _tempLng = -76.2422;
  List<ScheduleItem> _tempSchedules = [];

  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
    _loadClinicData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadClinicData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final clinic = await _repository.getMyClinic();
      if (!mounted) return;

      _nameController.text = clinic.name;
      _addressController.text = clinic.address;
      _tempLat = clinic.latitude;
      _tempLng = clinic.longitude;

      if (clinic.schedules.isNotEmpty) {
        _tempSchedules = clinic.schedules.map((s) {
          return ScheduleItem(
            dayOfWeek: s.dayOfWeek,
            dayName: _dayName(s.dayOfWeek),
            isClosed: s.isClosed,
            openingTime: s.openingTime ?? '08:00',
            closingTime: s.closingTime ?? '18:00',
          );
        }).toList();
      } else {
        _tempSchedules = _defaultSchedules();
      }

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'No se pudo cargar la configuración de la clínica: $e';
      });
    }
  }

  static String _dayName(int dayOfWeek) {
    switch (dayOfWeek) {
      case 1:
        return 'Lunes';
      case 2:
        return 'Martes';
      case 3:
        return 'Miércoles';
      case 4:
        return 'Jueves';
      case 5:
        return 'Viernes';
      case 6:
        return 'Sábado';
      case 7:
        return 'Domingo';
      default:
        return 'Día $dayOfWeek';
    }
  }

  List<ScheduleItem> _defaultSchedules() {
    return const [
      ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'),
      ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
    ];
  }

  String _buildScheduleSummary(List<ScheduleItem> schedules) {
    if (schedules.isEmpty) return 'Sin horario configurado';

    final lines = <String>[];
    final weekdays = schedules.where((s) => s.dayOfWeek <= 5).toList();

    if (weekdays.isNotEmpty) {
      final first = weekdays.first;
      final allSame = weekdays.every((s) =>
          s.isClosed == first.isClosed &&
          s.openingTime == first.openingTime &&
          s.closingTime == first.closingTime);

      if (allSame) {
        if (first.isClosed) {
          lines.add('Lunes a Viernes: Cerrado');
        } else {
          lines.add('Lunes a Viernes: ${first.openingTime ?? "08:00"} - ${first.closingTime ?? "18:00"}');
        }
      } else {
        for (final w in weekdays) {
          lines.add('${w.dayName}: ${w.isClosed ? "Cerrado" : "${w.openingTime} - ${w.closingTime}"}');
        }
      }
    }

    final sat = schedules.firstWhere(
      (s) => s.dayOfWeek == 6,
      orElse: () => const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'),
    );
    lines.add('Sábado: ${sat.isClosed ? "Cerrado" : "${sat.openingTime ?? "09:00"} - ${sat.closingTime ?? "13:00"}"}');

    final sun = schedules.firstWhere(
      (s) => s.dayOfWeek == 7,
      orElse: () => const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
    );
    lines.add('Domingo: ${sun.isClosed ? "Cerrado" : "${sun.openingTime ?? "09:00"} - ${sun.closingTime ?? "13:00"}"}');

    return lines.join('\n');
  }

  Future<void> _openSelectLocation() async {
    final notifier = ref.read(registrationControllerProvider.notifier);
    notifier.confirmLocation(_tempLat, _tempLng);
    notifier.updateClinicAddress(_addressController.text.trim());

    await context.push('/register/map');

    if (!mounted) return;
    final updatedState = ref.read(registrationControllerProvider);
    final confirmedLat = updatedState.selectedLatitude;
    final confirmedLng = updatedState.selectedLongitude;

    setState(() {
      _tempLat = confirmedLat;
      _tempLng = confirmedLng;
      if (updatedState.clinicAddress.trim().isNotEmpty) {
        _addressController.text = updatedState.clinicAddress;
      }
    });
  }

  Future<void> _openEditSchedules() async {
    final notifier = ref.read(registrationControllerProvider.notifier);
    notifier.setSchedules(_tempSchedules);

    await context.push('/register/schedules');

    if (!mounted) return;
    final updatedState = ref.read(registrationControllerProvider);
    if (updatedState.schedules.isNotEmpty) {
      setState(() {
        _tempSchedules = List.from(updatedState.schedules);
      });
    }
  }

  Future<void> _handleSaveConfig() async {
    final name = _nameController.text.trim();
    final address = _addressController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El nombre de la clínica no puede estar vacío.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _repository.updateMyClinicSettings(
        name: name,
        address: address,
        latitude: _tempLat,
        longitude: _tempLng,
      );

      final schedulesPayload = _tempSchedules.map((s) => s.toJson()).toList();
      await _repository.updateMyClinicSchedules(schedules: schedulesPayload);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Configuración de clínica guardada exitosamente.'),
          backgroundColor: Color(0xFF16A34A),
        ),
      );

      _popScreen();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al guardar la configuración: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _popScreen() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _handleCancel() {
    _popScreen();
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const primaryBlue = Color(0xFF0284C7);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const borderColor = Color(0xFFE2E8F0);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 100,
        leading: TextButton.icon(
          key: const Key('clinic_config_back_button'),
          onPressed: _handleCancel,
          icon: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: const Text(
            'Volver',
            style: TextStyle(
              color: textDark,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: const Text(
          'DentiScan',
          style: TextStyle(
            color: primaryBlue,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryBlue))
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.red),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: textDark, fontSize: 14),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadClinicData,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryBlue,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header title and subtitle
                        const Text(
                          'Configurar clínica',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: textDark,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Ubicación y horarios de atención',
                          style: TextStyle(
                            fontSize: 14,
                            color: textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Main Card: Info
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderColor),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x06000000),
                                blurRadius: 10,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Nombre Field
                              const Text(
                                'NOMBRE',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: textMuted,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                key: const Key('clinic_name_field'),
                                controller: _nameController,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: textDark,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Ej. Clínica Dental DentiScan Central',
                                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  prefixIcon: const Icon(Icons.storefront_outlined, color: primaryBlue, size: 20),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: borderColor),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: primaryBlue, width: 1.5),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 18),

                              // Dirección Field
                              const Text(
                                'DIRECCIÓN',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: textMuted,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                key: const Key('clinic_address_field'),
                                controller: _addressController,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: textDark,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Ej. Jr. Dos de Mayo 123',
                                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  prefixIcon: const Icon(Icons.location_on_outlined, color: primaryBlue, size: 20),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: borderColor),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: primaryBlue, width: 1.5),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 18),

                              // Atención Summary Box
                              const Text(
                                'ATENCIÓN',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: textMuted,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.access_time_rounded, color: primaryBlue, size: 20),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        _buildScheduleSummary(_tempSchedules),
                                        key: const Key('clinic_schedule_summary_text'),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: textDark,
                                          height: 1.45,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 14),

                              // GPS Preview Badge
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFBBF7D0)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.my_location_rounded, color: Color(0xFF16A34A), size: 16),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Coordenadas GPS: ${_tempLat.toStringAsFixed(6)}, ${_tempLng.toStringAsFixed(6)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF166534),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Action Buttons (Vertical Order matching Figma):
                        // 1. Seleccionar ubicación
                        OutlinedButton.icon(
                          key: const Key('select_location_button'),
                          onPressed: _openSelectLocation,
                          icon: const Icon(Icons.map_outlined, size: 18),
                          label: const Text(
                            'Seleccionar ubicación',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryBlue,
                            side: const BorderSide(color: primaryBlue, width: 1.5),
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        // 2. Editar horario
                        OutlinedButton.icon(
                          key: const Key('edit_schedules_button'),
                          onPressed: _openEditSchedules,
                          icon: const Icon(Icons.access_time_rounded, size: 18),
                          label: const Text(
                            'Editar horario',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryBlue,
                            side: const BorderSide(color: primaryBlue, width: 1.5),
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // 3. Guardar configuración
                        ElevatedButton.icon(
                          key: const Key('save_clinic_config_button'),
                          onPressed: _isSaving ? null : _handleSaveConfig,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline, size: 20),
                          label: Text(
                            _isSaving ? 'Guardando...' : 'Guardar configuración',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryBlue,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        // 4. Cancelar
                        TextButton(
                          key: const Key('cancel_clinic_config_button'),
                          onPressed: _isSaving ? null : _handleCancel,
                          style: TextButton.styleFrom(
                            foregroundColor: textMuted,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Cancelar',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
    );
  }
}
