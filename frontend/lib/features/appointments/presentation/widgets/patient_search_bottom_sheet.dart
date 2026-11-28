import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../patients/data/patients_repository.dart';

/// O-020: Búsqueda de Pacientes (Figma EXPORTACIONES 1984:83325)
/// Permite al odontólogo buscar en tiempo real entre los pacientes autorizados
/// de su clínica por nombre o identificador clínico.
class PatientSearchBottomSheet extends StatefulWidget {
  final PatientsRepository? repository;

  const PatientSearchBottomSheet({
    super.key,
    this.repository,
  });

  static Future<Map<String, dynamic>?> show(BuildContext context, {PatientsRepository? repository}) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PatientSearchBottomSheet(repository: repository),
    );
  }

  @override
  State<PatientSearchBottomSheet> createState() => _PatientSearchBottomSheetState();
}

class _PatientSearchBottomSheetState extends State<PatientSearchBottomSheet> {
  late final PatientsRepository _repository;
  final TextEditingController _searchCtrl = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _allPatients = [];
  List<Map<String, dynamic>> _filteredPatients = [];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientsRepository();
    _searchCtrl.addListener(_onSearchChanged);
    _loadPatients();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPatients() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.getPatientsDirectory();
      if (mounted) {
        setState(() {
          _allPatients = list;
          _filteredPatients = list;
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

  void _onSearchChanged() {
    final q = _searchCtrl.text.trim().toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filteredPatients = _allPatients;
      } else {
        _filteredPatients = _allPatients.where((p) {
          final fullName = (p['full_name'] ?? '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}').toString().toLowerCase();
          final id = (p['id'] ?? '').toString().toLowerCase();
          final doc = (p['document_number'] ?? p['dni'] ?? '').toString().toLowerCase();
          final email = (p['email'] ?? '').toString().toLowerCase();
          return fullName.contains(q) || id.contains(q) || doc.contains(q) || email.contains(q);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag Handle
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: borderColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Búsqueda de Paciente',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Selecciona un paciente registrado de tu clínica',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  color: textMuted,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Search Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              key: const Key('patient_search_input'),
              controller: _searchCtrl,
              autofocus: true,
              style: TextStyle(color: textDark, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, DNI o identificador...',
                hintStyle: TextStyle(color: textMuted, fontSize: 13),
                prefixIcon: Icon(Icons.search_rounded, color: primaryColor, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () => _searchCtrl.clear(),
                      )
                    : null,
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: primaryColor, width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: borderColor),

          // Content List
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error_outline, size: 40, color: Colors.redAccent),
                              const SizedBox(height: 10),
                              Text('Error al cargar pacientes', style: TextStyle(fontWeight: FontWeight.bold, color: textDark)),
                              const SizedBox(height: 4),
                              Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: textMuted, fontSize: 12)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                                onPressed: _loadPatients,
                                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _filteredPatients.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.person_search_outlined, size: 56, color: textMuted.withValues(alpha: 0.5)),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No se encontraron pacientes',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textDark),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _searchCtrl.text.trim().isNotEmpty
                                        ? 'No hay coincidencias para «${_searchCtrl.text.trim()}» en los registros de la clínica.'
                                        : 'Aún no tienes pacientes asociados en el directorio clínico.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: textMuted, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            itemCount: _filteredPatients.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final p = _filteredPatients[index];
                              final id = p['id']?.toString() ?? '';
                              final firstName = p['first_name']?.toString() ?? '';
                              final lastName = p['last_name']?.toString() ?? '';
                              final fullName = p['full_name']?.toString() ?? '$firstName $lastName'.trim();
                              final email = p['email']?.toString() ?? '';
                              final docNum = p['document_number']?.toString() ?? p['dni']?.toString();
                              final initial = fullName.isNotEmpty ? fullName[0].toUpperCase() : 'P';

                              return InkWell(
                                key: Key('patient_option_$id'),
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  Navigator.of(context).pop({
                                    'id': id,
                                    'name': fullName.isNotEmpty ? fullName : 'Paciente',
                                    'email': email,
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: primaryColor.withValues(alpha: 0.15),
                                        child: Text(
                                          initial,
                                          style: TextStyle(
                                            color: primaryColor,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              fullName.isNotEmpty ? fullName : 'Paciente Sin Nombre',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.bold,
                                                color: textDark,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              docNum != null ? 'DNI: $docNum • $email' : (email.isNotEmpty ? email : 'ID: ${id.substring(0, 8)}'),
                                              style: TextStyle(fontSize: 12, color: textMuted),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

