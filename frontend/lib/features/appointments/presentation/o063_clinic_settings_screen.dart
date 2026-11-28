import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/errors/app_error_handler.dart';
import 'package:frontend/core/guards/membership_guard.dart';
import '../data/appointment_repository.dart';

class O063ClinicSettingsScreen extends StatefulWidget {
  final AppointmentRepository? repository;
  final int initialTabIndex;

  const O063ClinicSettingsScreen({
    super.key,
    this.repository,
    this.initialTabIndex = 0,
  });

  @override
  State<O063ClinicSettingsScreen> createState() => _O063ClinicSettingsScreenState();
}

class _O063ClinicSettingsScreenState extends State<O063ClinicSettingsScreen> {
  late final AppointmentRepository _repository;

  bool _isLoading = false;
  String? _errorMessage;
  ClinicDetailModel? _clinic;

  // Form controllers para ubicación
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _referenceCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();

  // Horarios de la semana (Lunes=1 ... Domingo=7)
  final Map<int, bool> _daysOpen = {1: true, 2: true, 3: true, 4: true, 5: true, 6: true, 7: false};
  final Map<int, String> _daysOpenTime = {1: '08:00:00', 2: '08:00:00', 3: '08:00:00', 4: '08:00:00', 5: '08:00:00', 6: '08:00:00', 7: '08:00:00'};
  final Map<int, String> _daysCloseTime = {1: '18:00:00', 2: '18:00:00', 3: '18:00:00', 4: '18:00:00', 5: '18:00:00', 6: '14:00:00', 7: '13:00:00'};

  // Excepciones / Feriados
  List<Map<String, dynamic>> _specialDates = [];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
    _loadClinicData();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _districtCtrl.dispose();
    _referenceCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadClinicData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final clinic = await _repository.getMyClinic();
      if (mounted) {
        setState(() {
          _clinic = clinic;
          _nameCtrl.text = clinic.name;
          _addressCtrl.text = clinic.address;
          _cityCtrl.text = clinic.city;
          _districtCtrl.text = clinic.district;
          _referenceCtrl.text = clinic.reference ?? '';
          _latCtrl.text = clinic.latitude.toString();
          _lngCtrl.text = clinic.longitude.toString();

          for (final s in clinic.schedules) {
            _daysOpen[s.dayOfWeek] = !s.isClosed;
            if (s.openingTime != null) _daysOpenTime[s.dayOfWeek] = s.openingTime!;
            if (s.closingTime != null) _daysCloseTime[s.dayOfWeek] = s.closingTime!;
          }

          _specialDates = clinic.specialSchedules.map((e) => {
            'specific_date': e.specificDate,
            'reason': e.reason ?? 'Feriado / Excepción',
            'is_closed': e.isClosed,
            'opening_time': e.openingTime,
            'closing_time': e.closingTime,
          }).toList();

          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveLocation() async {
    if (!MembershipGuard.canPerform(context, operationName: 'Actualizar configuración de clínica')) {
      return;
    }
    setState(() => _isLoading = true);
    try {
      final lat = double.tryParse(_latCtrl.text.trim()) ?? -9.9306;
      final lng = double.tryParse(_lngCtrl.text.trim()) ?? -76.2422;

      await _repository.updateMyClinicSettings(
        name: _nameCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        district: _districtCtrl.text.trim(),
        reference: _referenceCtrl.text.trim().isEmpty ? null : _referenceCtrl.text.trim(),
        latitude: lat,
        longitude: lng,
      );

      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ubicación y datos de clínica actualizados exitosamente')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Actualizar configuración de clínica',
        );
      }
    }
  }

  Future<void> _saveSchedules() async {
    if (!MembershipGuard.canPerform(context, operationName: 'Actualizar horarios de clínica')) {
      return;
    }
    setState(() => _isLoading = true);
    try {
      final schedulesPayload = <Map<String, dynamic>>[];
      for (int day = 1; day <= 7; day++) {
        final isOpen = _daysOpen[day] ?? true;
        schedulesPayload.add({
          'day_of_week': day,
          'interval_index': 1,
          'opening_time': isOpen ? _daysOpenTime[day] : null,
          'closing_time': isOpen ? _daysCloseTime[day] : null,
          'is_closed': !isOpen,
        });
      }

      await _repository.updateMyClinicSchedules(
        schedules: schedulesPayload,
        specialSchedules: _specialDates,
      );

      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Horarios regulares y excepciones actualizados exitosamente')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Actualizar horarios de clínica',
        );
      }
    }
  }

  void _addSpecialDateDialog() {
    final reasonCtrl = TextEditingController(text: 'Feriado Local');
    DateTime chosenDate = DateTime(2026, 12, 25);
    bool isClosed = true;
    String openTime = '08:00:00';
    String closeTime = '13:00:00';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Agregar Excepción / Feriado'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Fecha: ${chosenDate.year}-${chosenDate.month.toString().padLeft(2, '0')}-${chosenDate.day.toString().padLeft(2, '0')}'),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final p = await showDatePicker(
                          context: context,
                          initialDate: chosenDate,
                          firstDate: DateTime(2025),
                          lastDate: DateTime(2035),
                        );
                        if (p != null) setModalState(() => chosenDate = p);
                      },
                    ),
                    TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Motivo (ej. Navidad, Guardia, Aniversario)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Cerrado todo el día', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        isClosed ? 'La clínica no atenderá en esta fecha' : 'Horario especial o extraordinario',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: isClosed,
                      onChanged: (val) {
                        setModalState(() => isClosed = val);
                      },
                    ),
                    if (!isClosed) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: openTime,
                              decoration: const InputDecoration(labelText: 'Apertura', border: OutlineInputBorder()),
                              items: ['07:00:00', '08:00:00', '09:00:00', '10:00:00', '14:00:00'].map((t) {
                                return DropdownMenuItem(value: t, child: Text(t.substring(0, 5)));
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) setModalState(() => openTime = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: closeTime,
                              decoration: const InputDecoration(labelText: 'Cierre', border: OutlineInputBorder()),
                              items: ['12:00:00', '13:00:00', '14:00:00', '17:00:00', '18:00:00', '19:00:00', '20:00:00'].map((t) {
                                return DropdownMenuItem(value: t, child: Text(t.substring(0, 5)));
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) setModalState(() => closeTime = v);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
                ElevatedButton(
                  key: const Key('submit_add_special_date_dialog_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final dateStr = '${chosenDate.year}-${chosenDate.month.toString().padLeft(2, '0')}-${chosenDate.day.toString().padLeft(2, '0')}';
                    setState(() {
                      _specialDates.add({
                        'specific_date': dateStr,
                        'reason': reasonCtrl.text.trim(),
                        'is_closed': isClosed,
                        'opening_time': isClosed ? null : openTime,
                        'closing_time': isClosed ? null : closeTime,
                      });
                    });
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Agregar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _editSpecialDateDialog(int index) {
    final current = _specialDates[index];
    final reasonCtrl = TextEditingController(text: current['reason']?.toString() ?? '');
    DateTime chosenDate = DateTime.tryParse(current['specific_date']?.toString() ?? '') ?? DateTime.now();
    bool isClosed = current['is_closed'] != false;
    String openTime = current['opening_time']?.toString() ?? '08:00:00';
    String closeTime = current['closing_time']?.toString() ?? '13:00:00';

    final allowedOpenTimes = ['07:00:00', '08:00:00', '09:00:00', '10:00:00', '11:00:00', '12:00:00', '13:00:00', '14:00:00'];
    final allowedCloseTimes = ['12:00:00', '13:00:00', '14:00:00', '15:00:00', '16:00:00', '17:00:00', '18:00:00', '19:00:00', '20:00:00'];

    if (!allowedOpenTimes.contains(openTime)) allowedOpenTimes.add(openTime);
    if (!allowedCloseTimes.contains(closeTime)) allowedCloseTimes.add(closeTime);
    allowedOpenTimes.sort();
    allowedCloseTimes.sort();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Editar Excepción / Feriado'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Fecha: ${chosenDate.year}-${chosenDate.month.toString().padLeft(2, '0')}-${chosenDate.day.toString().padLeft(2, '0')}'),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final p = await showDatePicker(
                          context: context,
                          initialDate: chosenDate,
                          firstDate: DateTime(2025),
                          lastDate: DateTime(2035),
                        );
                        if (p != null) setModalState(() => chosenDate = p);
                      },
                    ),
                    TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Motivo (ej. Navidad, Guardia, Aniversario)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Cerrado todo el día', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        isClosed ? 'La clínica no atenderá en esta fecha' : 'Horario especial o extraordinario',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: isClosed,
                      onChanged: (val) {
                        setModalState(() => isClosed = val);
                      },
                    ),
                    if (!isClosed) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: openTime,
                              decoration: const InputDecoration(labelText: 'Apertura', border: OutlineInputBorder()),
                              items: allowedOpenTimes.map((t) {
                                return DropdownMenuItem(value: t, child: Text(t.length >= 5 ? t.substring(0, 5) : t));
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) setModalState(() => openTime = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: closeTime,
                              decoration: const InputDecoration(labelText: 'Cierre', border: OutlineInputBorder()),
                              items: allowedCloseTimes.map((t) {
                                return DropdownMenuItem(value: t, child: Text(t.length >= 5 ? t.substring(0, 5) : t));
                              }).toList(),
                              onChanged: (v) {
                                if (v != null) setModalState(() => closeTime = v);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
                ElevatedButton(
                  key: const Key('save_edit_special_date_dialog_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final dateStr = '${chosenDate.year}-${chosenDate.month.toString().padLeft(2, '0')}-${chosenDate.day.toString().padLeft(2, '0')}';
                    setState(() {
                      _specialDates[index] = {
                        'specific_date': dateStr,
                        'reason': reasonCtrl.text.trim(),
                        'is_closed': isClosed,
                        'opening_time': isClosed ? null : openTime,
                        'closing_time': isClosed ? null : closeTime,
                      };
                    });
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF0D9488);
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderCol = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTabIndex,
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          title: Text(
            'Configuración de Clínica',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: textPrimary),
          ),
          backgroundColor: cardBg,
          foregroundColor: textPrimary,
          elevation: 0.5,
          bottom: TabBar(
            labelColor: primaryColor,
            unselectedLabelColor: textSecondary,
            indicatorColor: primaryColor,
            tabs: const [
              Tab(icon: Icon(Icons.location_on_outlined), text: 'Ubicación y Mapa'),
              Tab(icon: Icon(Icons.schedule_outlined), text: 'Horarios de Atención'),
            ],
          ),
        ),
        body: _isLoading && _clinic == null
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(child: Text('Error: $_errorMessage', style: TextStyle(color: textPrimary)))
                : TabBarView(
                    children: [
                      _buildLocationTab(primaryColor, isDark, cardBg, textPrimary, textSecondary, borderCol),
                      _buildSchedulesTab(primaryColor, isDark, cardBg, textPrimary, textSecondary, borderCol),
                    ],
                  ),
      ),
    );
  }

  Widget _buildLocationTab(
    Color primaryColor,
    bool isDark,
    Color cardBg,
    Color textPrimary,
    Color textSecondary,
    Color borderCol,
  ) {
    final inputBg = isDark ? AppColors.figmaDarkInput : Colors.white;
    final mapBg = isDark ? AppColors.figmaDarkElevated : const Color(0xFFE2E8F0);
    final mapBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1);
    final bannerBg = isDark ? const Color(0xFF0C2925) : const Color(0xFFCCFBF1).withValues(alpha: 0.5);
    final bannerBorder = isDark ? const Color(0xFF0F766E) : const Color(0xFF99F6E4);
    final bannerText = isDark ? const Color(0xFF5EEAD4) : const Color(0xFF134E4A);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner Informativo (HU0063 CA1, CA4)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bannerBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: bannerBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Color(0xFF0F766E)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Mantenga actualizada la dirección y coordenadas exactas para que los pacientes ubiquen su consultorio en el mapa institucional.',
                    style: TextStyle(fontSize: 13, color: bannerText),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          TextFormField(
            controller: _nameCtrl,
            style: TextStyle(color: textPrimary),
            decoration: InputDecoration(
              labelText: 'Nombre Comercial de la Clínica',
              labelStyle: TextStyle(color: textSecondary),
              prefixIcon: const Icon(Icons.storefront_outlined),
              filled: true,
              fillColor: inputBg,
              border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _addressCtrl,
            style: TextStyle(color: textPrimary),
            decoration: InputDecoration(
              labelText: 'Dirección Física',
              labelStyle: TextStyle(color: textSecondary),
              prefixIcon: const Icon(Icons.map_outlined),
              filled: true,
              fillColor: inputBg,
              border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _cityCtrl,
                  style: TextStyle(color: textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Ciudad',
                    labelStyle: TextStyle(color: textSecondary),
                    filled: true,
                    fillColor: inputBg,
                    border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _districtCtrl,
                  style: TextStyle(color: textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Distrito',
                    labelStyle: TextStyle(color: textSecondary),
                    filled: true,
                    fillColor: inputBg,
                    border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _referenceCtrl,
            style: TextStyle(color: textPrimary),
            decoration: InputDecoration(
              labelText: 'Referencia de Ubicación',
              labelStyle: TextStyle(color: textSecondary),
              prefixIcon: const Icon(Icons.near_me_outlined),
              filled: true,
              fillColor: inputBg,
              border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
            ),
          ),
          const SizedBox(height: 20),

          // Coordenadas del Mapa
          Text(
            'Coordenadas de Geolocalización (GPS)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textPrimary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _latCtrl,
                  style: TextStyle(color: textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Latitud',
                    labelStyle: TextStyle(color: textSecondary),
                    prefixIcon: const Icon(Icons.gps_fixed),
                    filled: true,
                    fillColor: inputBg,
                    border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lngCtrl,
                  style: TextStyle(color: textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Longitud',
                    labelStyle: TextStyle(color: textSecondary),
                    prefixIcon: const Icon(Icons.gps_fixed),
                    filled: true,
                    fillColor: inputBg,
                    border: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: borderCol)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Mapa Interactivo Simulado / Esquema de Ubicación
          Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(
              color: mapBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: mapBorder),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.pin_drop_rounded, size: 36, color: Color(0xFFEF4444)),
                  const SizedBox(height: 4),
                  Text(
                    'Ubicación: ${_latCtrl.text}, ${_lngCtrl.text}',
                    style: TextStyle(fontWeight: FontWeight.w600, color: textPrimary, fontSize: 13),
                  ),
                  Text('DentiScan Map Integration Active', style: TextStyle(color: textSecondary, fontSize: 11)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar Ubicación', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: _saveLocation,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchedulesTab(
    Color primaryColor,
    bool isDark,
    Color cardBg,
    Color textPrimary,
    Color textSecondary,
    Color borderCol,
  ) {
    final dayNames = {
      1: 'Lunes',
      2: 'Martes',
      3: 'Miércoles',
      4: 'Jueves',
      5: 'Viernes',
      6: 'Sábado',
      7: 'Domingo',
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Horario Regular de Atención',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary),
          ),
          const SizedBox(height: 12),

          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 7,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final day = idx + 1;
              final isOpen = _daysOpen[day] ?? false;
              final openTime = _daysOpenTime[day] ?? '08:00:00';
              final closeTime = _daysCloseTime[day] ?? '18:00:00';

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(
                        dayNames[day]!,
                        style: TextStyle(fontWeight: FontWeight.bold, color: textPrimary),
                      ),
                    ),
                    Switch(
                      value: isOpen,
                      activeThumbColor: primaryColor,
                      onChanged: (val) {
                        setState(() => _daysOpen[day] = val);
                      },
                    ),
                    if (isOpen) ...[
                      Expanded(
                        child: Text(
                          '${openTime.substring(0, 5)} - ${closeTime.substring(0, 5)}',
                          style: const TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: Text('Cerrado', style: TextStyle(color: textSecondary, fontStyle: FontStyle.italic)),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 24),

          // Feriados y Excepciones
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Feriados y Días No Laborables',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary),
              ),
              TextButton.icon(
                key: const Key('add_special_date_btn'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Agregar Feriado'),
                onPressed: _addSpecialDateDialog,
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (_specialDates.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderCol),
              ),
              child: Center(
                child: Text('No hay excepciones registradas.', style: TextStyle(color: textSecondary)),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _specialDates.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, idx) {
                final sp = _specialDates[idx];
                final isClosed = sp['is_closed'] != false;
                final opTime = sp['opening_time']?.toString();
                final clTime = sp['closing_time']?.toString();
                final subtitleText = isClosed
                    ? 'Fecha: ${sp['specific_date']} • Cerrado todo el día'
                    : 'Fecha: ${sp['specific_date']} • Horario especial: ${opTime != null && opTime.length >= 5 ? opTime.substring(0, 5) : '08:00'} - ${clTime != null && clTime.length >= 5 ? clTime.substring(0, 5) : '13:00'}';

                return ListTile(
                  key: Key('special_date_tile_$idx'),
                  onTap: () => _editSpecialDateDialog(idx),
                  tileColor: cardBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: borderCol),
                  ),
                  leading: Icon(
                    isClosed ? Icons.event_busy_rounded : Icons.alarm_on_rounded,
                    color: isClosed ? Colors.orange : Colors.teal,
                  ),
                  title: Text(sp['reason']?.toString() ?? 'Excepción', style: TextStyle(fontWeight: FontWeight.w600, color: textPrimary)),
                  subtitle: Text(subtitleText, style: TextStyle(color: textSecondary)),
                  trailing: IconButton(
                    key: Key('delete_special_date_$idx'),
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () {
                      setState(() => _specialDates.removeAt(idx));
                    },
                  ),
                );
              },
            ),

          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              key: const Key('save_schedules_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar Horarios y Excepciones', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: _saveSchedules,
            ),
          ),
        ],
      ),
    );
  }
}
