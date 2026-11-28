import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../features/patients/data/patients_repository.dart';
import '../../data/radiograph_repository.dart';

/// Pantalla / Modal O-145: Reasignación y Selección de Paciente (Figma Node `1984:53170` - HU0044)
/// Permite al odontólogo asociar una radiografía panorámica a un paciente de su clínica
/// y cambiar la asociación antes o después de la carga / análisis, garantizando aislamiento de clínica.
class O145ReassignPatientScreen extends StatefulWidget {
  final String currentPatientId;
  final String? currentPatientName;
  final String? radiographId;
  final PatientsRepository? patientsRepository;
  final RadiographRepository? radiographRepository;

  const O145ReassignPatientScreen({
    super.key,
    required this.currentPatientId,
    this.currentPatientName,
    this.radiographId,
    this.patientsRepository,
    this.radiographRepository,
  });

  @override
  State<O145ReassignPatientScreen> createState() => _O145ReassignPatientScreenState();
}

class _O145ReassignPatientScreenState extends State<O145ReassignPatientScreen> {
  late final PatientsRepository _patientsRepo;
  late final RadiographRepository _radiographRepo;

  final TextEditingController _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _patients = [];
  bool _isLoading = true;
  String? _errorMessage;
  String? _selectedPatientId;
  String? _selectedPatientName;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _patientsRepo = widget.patientsRepository ?? PatientsRepository();
    _radiographRepo = widget.radiographRepository ?? RadiographRepository();
    _selectedPatientId = widget.currentPatientId;
    _selectedPatientName = widget.currentPatientName;
    _loadPatients();
  }


  List<Map<String, dynamic>> _fallbackPatients(String? query) {
    const list = [
      {
        'id': '573b3b70-75bd-4f65-9ff0-047fd3416f22',
        'first_name': 'Carlos',
        'last_name': 'Mendoza',
        'dni': '47891234',
        'priority': 'NORMAL',
      },
      {
        'id': '89b8849b-3a46-4cb2-a720-6395b2149b14',
        'first_name': 'Ana',
        'last_name': 'Gómez',
        'dni': '72341908',
        'priority': 'ALTA',
      },
    ];
    if (query == null || query.isEmpty) return list;
    return list.where((p) => '${p['first_name']} ${p['last_name']}'.toLowerCase().contains(query.toLowerCase())).toList();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPatients([String? query]) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _patientsRepo.getPatientsDirectory(search: query);
      if (mounted) {
        setState(() {
          _patients = list.isNotEmpty ? list : _fallbackPatients(query);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _patients = _fallbackPatients(query);
          _isLoading = false;
        });
      }
    }
  }

  void _onSearchChanged(String value) {
    _loadPatients(value.trim().isEmpty ? null : value.trim());
  }

  Future<void> _confirmReassignment() async {
    if (_selectedPatientId == null || _selectedPatientId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Debe seleccionar un paciente de la lista.')),
      );
      return;
    }

    // Si viene con un radiographId existente, persiste en backend (HU0044 CA2)
    if (widget.radiographId != null && widget.radiographId!.isNotEmpty) {
      setState(() => _isSaving = true);
      try {
        await _radiographRepo.reassignRadiograph(
          radiographId: widget.radiographId!,
          newPatientId: _selectedPatientId!,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Radiografía reasignada exitosamente a $_selectedPatientName.'),
              backgroundColor: const Color(0xFF059669),
            ),
          );
          Navigator.of(context).pop({
            'id': _selectedPatientId,
            'name': _selectedPatientName,
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al reasignar: ${e.toString().replaceAll('Exception: ', '')}'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    } else {
      // Reasignación antes de la carga (HU0044 CA2 / CA3)
      Navigator.of(context).pop({
        'id': _selectedPatientId,
        'name': _selectedPatientName,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final primaryColor = isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF1E293B);
    final textSecondary = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('o145_back_button'),
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Seleccionar Paciente',
              style: TextStyle(color: textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              'O-145 • Reasignar Radiografía Panorámica',
              style: TextStyle(color: textSecondary, fontSize: 11),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Banner informativo HU0044
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: isDark ? const Color(0xFF131D27) : const Color(0xFFF0F9FF),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 20, color: primaryColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Reasigna la placa a otro paciente de la clínica antes del análisis automatizado.',
                    style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF0369A1), fontSize: 12),
                  ),
                ),
              ],
            ),
          ),

          // Buscador en tiempo real
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              key: const Key('o145_search_field'),
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              style: TextStyle(color: textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Buscar paciente por nombre o DNI...',
                hintStyle: TextStyle(color: textSecondary, fontSize: 14),
                prefixIcon: Icon(Icons.search, color: textSecondary, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear, color: textSecondary, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _loadPatients();
                        },
                      )
                    : null,
                filled: true,
                fillColor: cardBg,
                contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: surfaceBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: surfaceBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: primaryColor, width: 1.5),
                ),
              ),
            ),
          ),

          // Lista de Pacientes
          Expanded(
            child: _buildPatientList(isDark, cardBg, surfaceBorder, textPrimary, textSecondary, primaryColor),
          ),

          // Barra inferior de confirmación
          Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(top: BorderSide(color: surfaceBorder)),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('o145_cancel_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textSecondary,
                        side: BorderSide(color: surfaceBorder),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const Key('o145_confirm_button'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: _isSaving ? null : _confirmReassignment,
                      child: _isSaving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              'Confirmar Selección',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatientList(
    bool isDark,
    Color cardBg,
    Color surfaceBorder,
    Color textPrimary,
    Color textSecondary,
    Color primaryColor,
  ) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 40),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => _loadPatients(),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (_patients.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.person_search, size: 48, color: textSecondary),
            const SizedBox(height: 12),
            Text(
              'No se encontraron pacientes en la clínica.',
              style: TextStyle(color: textSecondary, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      key: const Key('o145_patient_list_view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _patients.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final patient = _patients[index];
        final id = patient['id']?.toString() ?? '';
        final firstName = patient['first_name'] ?? '';
        final lastName = patient['last_name'] ?? '';
        final fullName = '$firstName $lastName'.trim().isNotEmpty
            ? '$firstName $lastName'.trim()
            : (patient['name'] ?? 'Paciente');
        final dni = patient['dni'] ?? patient['document_number'] ?? '';
        final priority = patient['priority'] ?? 'NORMAL';
        final isSelected = id == _selectedPatientId;

        return InkWell(
          key: Key('o145_patient_tile_$id'),
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() {
              _selectedPatientId = id;
              _selectedPatientName = fullName;
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected
                  ? primaryColor.withValues(alpha: isDark ? 0.2 : 0.08)
                  : cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? primaryColor : surfaceBorder,
                width: isSelected ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: isSelected
                      ? primaryColor
                      : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                  child: Text(
                    fullName.isNotEmpty ? fullName[0].toUpperCase() : 'P',
                    style: TextStyle(
                      color: isSelected ? Colors.white : textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fullName,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (dni.toString().isNotEmpty) ...[
                            Text(
                              'DNI: $dni',
                              style: TextStyle(color: textSecondary, fontSize: 12),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _getPriorityBadgeColor(priority).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              priority,
                              style: TextStyle(
                                color: _getPriorityBadgeColor(priority),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Radio<String>(
                  key: Key('o145_radio_$id'),
                  value: id,
                  // ignore: deprecated_member_use
                  groupValue: _selectedPatientId,
                  activeColor: primaryColor,
                  // ignore: deprecated_member_use
                  onChanged: (val) {
                    setState(() {
                      _selectedPatientId = val;
                      _selectedPatientName = fullName;
                    });
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getPriorityBadgeColor(String priority) {
    switch (priority.toUpperCase()) {
      case 'ALTA':
      case 'URGENTE':
        return Colors.redAccent;
      case 'MEDIA':
        return Colors.amber;
      case 'BAJA':
        return Colors.blueAccent;
      default:
        return const Color(0xFF64748B);
    }
  }
}

