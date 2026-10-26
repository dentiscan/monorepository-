import 'package:flutter/material.dart';
import '../data/appointment_repository.dart';

class O063ClinicSettingsScreen extends StatefulWidget {
  final AppointmentRepository? repository;

  const O063ClinicSettingsScreen({
    super.key,
    this.repository,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<void> _saveSchedules() async {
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  void _addSpecialDateDialog() {
    final reasonCtrl = TextEditingController(text: 'Feriado Local');
    DateTime chosenDate = DateTime(2026, 12, 25);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Agregar Excepción / Feriado'),
              content: Column(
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
                        lastDate: DateTime(2030),
                      );
                      if (p != null) setModalState(() => chosenDate = p);
                    },
                  ),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Motivo (ej. Navidad, Feriado Regional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
                ElevatedButton(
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
                        'is_closed': true,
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

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF0D9488);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text(
            'Configuración de Clínica',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF0F172A),
          elevation: 0.5,
          bottom: const TabBar(
            labelColor: primaryColor,
            unselectedLabelColor: Color(0xFF64748B),
            indicatorColor: primaryColor,
            tabs: [
              Tab(icon: Icon(Icons.location_on_outlined), text: 'Ubicación y Mapa'),
              Tab(icon: Icon(Icons.schedule_outlined), text: 'Horarios de Atención'),
            ],
          ),
        ),
        body: _isLoading && _clinic == null
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(child: Text('Error: $_errorMessage'))
                : TabBarView(
                    children: [
                      _buildLocationTab(primaryColor),
                      _buildSchedulesTab(primaryColor),
                    ],
                  ),
      ),
    );
  }

  Widget _buildLocationTab(Color primaryColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner Informativo (HU0063 CA1, CA4)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFCCFBF1).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF99F6E4)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Color(0xFF0F766E)),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Mantenga actualizada la dirección y coordenadas exactas para que los pacientes ubiquen su consultorio en el mapa institucional.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF134E4A)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          TextFormField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nombre Comercial de la Clínica',
              prefixIcon: Icon(Icons.storefront_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _addressCtrl,
            decoration: const InputDecoration(
              labelText: 'Dirección Física',
              prefixIcon: Icon(Icons.map_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _cityCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ciudad',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _districtCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Distrito',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _referenceCtrl,
            decoration: const InputDecoration(
              labelText: 'Referencia de Ubicación',
              prefixIcon: Icon(Icons.near_me_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),

          // Coordenadas del Mapa
          const Text(
            'Coordenadas de Geolocalización (GPS)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _latCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Latitud',
                    prefixIcon: Icon(Icons.gps_fixed),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lngCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Longitud',
                    prefixIcon: Icon(Icons.gps_fixed),
                    border: OutlineInputBorder(),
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
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.pin_drop_rounded, size: 36, color: Color(0xFFEF4444)),
                  const SizedBox(height: 4),
                  Text(
                    'Ubicación: ${_latCtrl.text}, ${_lngCtrl.text}',
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF334155), fontSize: 13),
                  ),
                  const Text('DentiScan Map Integration Active', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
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

  Widget _buildSchedulesTab(Color primaryColor) {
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
          const Text(
            'Horario Regular de Atención',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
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
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(
                        dayNames[day]!,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF334155)),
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
                      const Expanded(
                        child: Text('Cerrado', style: TextStyle(color: Color(0xFF94A3B8), fontStyle: FontStyle.italic)),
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
              const Text(
                'Feriados y Días No Laborables',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              TextButton.icon(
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: Text('No hay excepciones registradas.', style: TextStyle(color: Color(0xFF64748B))),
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
                return ListTile(
                  tileColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  leading: const Icon(Icons.event_busy_rounded, color: Colors.orange),
                  title: Text(sp['reason']?.toString() ?? 'Excepción', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Fecha: ${sp['specific_date']} (Cerrado)'),
                  trailing: IconButton(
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
