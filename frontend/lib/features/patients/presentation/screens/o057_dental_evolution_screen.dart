import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/patient_record_repository.dart';

class O057DentalEvolutionScreen extends StatefulWidget {
  final String patientId;
  final PatientRecordRepository? repository;

  const O057DentalEvolutionScreen({
    super.key,
    required this.patientId,
    this.repository,
  });

  @override
  State<O057DentalEvolutionScreen> createState() => _O057DentalEvolutionScreenState();
}

class _O057DentalEvolutionScreenState extends State<O057DentalEvolutionScreen> {
  late final PatientRecordRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _evolutionData;
  Map<String, dynamic>? _selectedTooth;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientRecordRepository();
    _loadEvolution();
  }

  Future<void> _loadEvolution() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _repository.getDentalEvolution(widget.patientId);
      if (mounted) {
        setState(() {
          _evolutionData = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _onToothTapped(Map<String, dynamic> tooth) {
    setState(() {
      _selectedTooth = tooth;
    });
    _showToothDetailModal(tooth);
  }

  Future<void> _showToothDetailModal(Map<String, dynamic> tooth) async {
    final toothNumber = tooth['tooth_number'] as int;
    String currentStatus = tooth['status'] ?? 'HEALTHY';
    final notesCtrl = TextEditingController(text: tooth['condition_notes'] ?? '');
    final isDark = AppColors.isDark(context);
    final sheetBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderCol = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    await showModalBottomSheet(
      context: context,
      backgroundColor: sheetBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _getStatusColor(currentStatus).withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                              border: Border.all(color: _getStatusColor(currentStatus), width: 2),
                            ),
                            child: Text(
                              '$toothNumber',
                              style: TextStyle(
                                color: _getStatusColor(currentStatus),
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pieza FDI #$toothNumber',
                                style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                _getToothName(toothNumber),
                                style: TextStyle(color: textSecondary, fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _getStatusColor(currentStatus).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _getStatusLabel(currentStatus),
                          style: TextStyle(color: _getStatusColor(currentStatus), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  Divider(color: borderCol, height: 24),
                  Text('Estado Registrado:', style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _buildStatusChip('HEALTHY', 'Saludable', currentStatus, isDark, (s) => setModalState(() => currentStatus = s)),
                      _buildStatusChip('IN_TREATMENT', 'En Tratamiento', currentStatus, isDark, (s) => setModalState(() => currentStatus = s)),
                      _buildStatusChip('SCHEDULED', 'Programado', currentStatus, isDark, (s) => setModalState(() => currentStatus = s)),
                      _buildStatusChip('ALERT', 'Alerta', currentStatus, isDark, (s) => setModalState(() => currentStatus = s)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: notesCtrl,
                    style: TextStyle(color: textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Notas Clínicas de la Pieza',
                      labelStyle: TextStyle(color: textSecondary),
                      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: isDark ? Colors.white24 : Colors.black12)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF007A8C),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.of(ctx).pop();
                        try {
                          await _repository.updateToothState(
                            widget.patientId,
                            toothNumber,
                            status: currentStatus,
                            conditionNotes: notesCtrl.text.trim(),
                          );
                          _loadEvolution();
                          if (mounted) {
                            messenger.showSnackBar(
                              SnackBar(content: Text('Pieza $toothNumber actualizada.')),
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            messenger.showSnackBar(
                              SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
                            );
                          }
                        }
                      },
                      child: const Text('Guardar Estado Clínico', style: TextStyle(color: Colors.white)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatusChip(String value, String label, String selectedValue, bool isDark, ValueChanged<String> onSelected) {
    final isSelected = value == selectedValue;
    final color = _getStatusColor(value);
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: isSelected ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF64748B)),
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      selectedColor: color,
      backgroundColor: isDark ? const Color(0xFF0A1118) : const Color(0xFFF1F5F9),
      side: BorderSide(color: isSelected ? color : (isDark ? const Color(0xFF1E2D3D) : const Color(0xFFE2E8F0))),
      onSelected: (_) => onSelected(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF007A8C);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients/${widget.patientId}');
            }
          },
        ),
        title: Text(
          'Evolución Dental 3D',
          style: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: textSecondary),
            onPressed: _loadEvolution,
          ),
        ],
      ),
      body: _buildBody(primaryColor, bg, cardBg, surfaceBorder, textPrimary, textSecondary),
    );
  }

  Widget _buildBody(Color primaryColor, Color bg, Color cardBg, Color surfaceBorder, Color textPrimary, Color textSecondary) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: primaryColor));
    }

    if (_errorMessage != null || _evolutionData == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.amber),
              const SizedBox(height: 12),
              Text(_errorMessage ?? 'Error al cargar evolución dental', textAlign: TextAlign.center, style: TextStyle(color: textSecondary)),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                onPressed: _loadEvolution,
                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    final d = _evolutionData!;
    final healthyCount = d['healthy_count'] ?? 0;
    final inTreatmentCount = d['in_treatment_count'] ?? 0;
    final scheduledCount = d['scheduled_count'] ?? 0;
    final alertCount = d['alert_count'] ?? 0;
    final approvedBudget = (d['approved_budget'] as num?)?.toDouble() ?? 0.0;
    final nextAppointment = d['next_appointment_date'];
    final disclaimer = d['disclaimer'] ?? 'Representación de estados registrados.';
    final teethList = (d['teeth'] as List<dynamic>?) ?? [];

    final teethMap = <int, Map<String, dynamic>>{};
    for (var t in teethList) {
      teethMap[t['tooth_number'] as int] = Map<String, dynamic>.from(t);
    }

    // Cuadrantes FDI
    final upperRight = [18, 17, 16, 15, 14, 13, 12, 11];
    final upperLeft = [21, 22, 23, 24, 25, 26, 27, 28];
    final lowerRight = [48, 47, 46, 45, 44, 43, 42, 41];
    final lowerLeft = [31, 32, 33, 34, 35, 36, 37, 38];

    return RefreshIndicator(
      onRefresh: _loadEvolution,
      color: primaryColor,
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Banner de Advertencia Oficial (HU0057 CA4)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blueGrey.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.blueGrey.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: Colors.cyan, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    disclaimer,
                    style: TextStyle(color: textSecondary, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Métricas Superiores: Presupuesto y Próxima Cita (HU0057 CA3)
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: surfaceBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Presupuesto Aprobado', style: TextStyle(color: textSecondary, fontSize: 11)),
                      const SizedBox(height: 4),
                      Text(
                        'S/. ${approvedBudget.toStringAsFixed(2)}',
                        style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: surfaceBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Próxima Cita', style: TextStyle(color: textSecondary, fontSize: 11)),
                      const SizedBox(height: 4),
                      Text(
                        nextAppointment != null ? nextAppointment.toString().substring(0, 10) : 'No programada',
                        style: TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Resumen Cuantitativo por Estado (HU0057 CA1)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: surfaceBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('Saludable', '$healthyCount', const Color(0xFF4CAF50), textSecondary),
                _buildStatItem('Tratamiento', '$inTreatmentCount', const Color(0xFFFF9800), textSecondary),
                _buildStatItem('Programado', '$scheduledCount', const Color(0xFF2196F3), textSecondary),
                _buildStatItem('Alerta', '$alertCount', const Color(0xFFE53935), textSecondary),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Arcada Dental Superior (Maxilar)
          Center(
            child: Text(
              'MAXILAR SUPERIOR',
              style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2),
            ),
          ),
          const SizedBox(height: 10),
          _buildArchRow(upperRight, upperLeft, teethMap),

          const SizedBox(height: 24),
          Divider(color: surfaceBorder),
          const SizedBox(height: 14),

          // Arcada Dental Inferior (Mandíbula)
          _buildArchRow(lowerRight, lowerLeft, teethMap),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'MANDÍBULA INFERIOR',
              style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2),
            ),
          ),
          const SizedBox(height: 24),

          // Guía interactiva
          Center(
            child: Text(
              'Toca cualquier pieza dental para consultar o actualizar su estado.',
              style: TextStyle(color: textSecondary.withValues(alpha: 0.7), fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildArchRow(List<int> rightQuadrant, List<int> leftQuadrant, Map<int, Map<String, dynamic>> teethMap) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: rightQuadrant.map((toothNum) {
              final t = teethMap[toothNum] ?? {'tooth_number': toothNum, 'status': 'HEALTHY'};
              return _buildToothWidget(t);
            }).toList(),
          ),
          Container(
            width: 2,
            height: 48,
            color: Colors.grey.withValues(alpha: 0.3),
            margin: const EdgeInsets.symmetric(horizontal: 8),
          ),
          Row(
            children: leftQuadrant.map((toothNum) {
              final t = teethMap[toothNum] ?? {'tooth_number': toothNum, 'status': 'HEALTHY'};
              return _buildToothWidget(t);
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildToothWidget(Map<String, dynamic> tooth) {
    final num = tooth['tooth_number'] as int;
    final status = tooth['status'] as String? ?? 'HEALTHY';
    final color = _getStatusColor(status);
    final isSelected = _selectedTooth != null && _selectedTooth!['tooth_number'] == num;

    return GestureDetector(
      onTap: () => _onToothTapped(tooth),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        width: 38,
        height: 48,
        decoration: BoxDecoration(
          color: color.withValues(alpha: isSelected ? 0.35 : 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? Colors.white : color,
            width: isSelected ? 2 : 1.2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$num',
              style: TextStyle(
                color: isSelected ? Colors.white : color,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color, Color textSecondary) {
    return Column(
      children: [
        Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: textSecondary, fontSize: 10)),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'IN_TREATMENT':
        return const Color(0xFFFF9800);
      case 'SCHEDULED':
        return const Color(0xFF2196F3);
      case 'ALERT':
        return const Color(0xFFE53935);
      case 'HEALTHY':
      default:
        return const Color(0xFF4CAF50);
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'IN_TREATMENT':
        return 'En Tratamiento';
      case 'SCHEDULED':
        return 'Programado';
      case 'ALERT':
        return 'Alerta';
      case 'HEALTHY':
      default:
        return 'Saludable';
    }
  }

  String _getToothName(int number) {
    final names = {
      18: 'Tercer Molar Sup. Der.',
      17: 'Segundo Molar Sup. Der.',
      16: 'Primer Molar Sup. Der.',
      15: 'Segundo Premolar Sup. Der.',
      14: 'Primer Premolar Sup. Der.',
      13: 'Canino Sup. Der.',
      12: 'Incisivo Lat. Sup. Der.',
      11: 'Incisivo Central Sup. Der.',
      21: 'Incisivo Central Sup. Izq.',
      22: 'Incisivo Lat. Sup. Izq.',
      23: 'Canino Sup. Izq.',
      24: 'Primer Premolar Sup. Izq.',
      25: 'Segundo Premolar Sup. Izq.',
      26: 'Primer Molar Sup. Izq.',
      27: 'Segundo Molar Sup. Izq.',
      28: 'Tercer Molar Sup. Izq.',
      48: 'Tercer Molar Inf. Der.',
      47: 'Segundo Molar Inf. Der.',
      46: 'Primer Molar Inf. Der.',
      45: 'Segundo Premolar Inf. Der.',
      44: 'Primer Premolar Inf. Der.',
      43: 'Canino Inf. Der.',
      42: 'Incisivo Lat. Inf. Der.',
      41: 'Incisivo Central Inf. Der.',
      31: 'Incisivo Central Inf. Izq.',
      32: 'Incisivo Lat. Inf. Izq.',
      33: 'Canino Inf. Izq.',
      34: 'Primer Premolar Inf. Izq.',
      35: 'Segundo Premolar Inf. Izq.',
      36: 'Primer Molar Inf. Izq.',
      37: 'Segundo Molar Inf. Izq.',
      38: 'Tercer Molar Inf. Izq.',
    };
    return names[number] ?? 'Pieza Dental';
  }
}
