import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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

    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131D27),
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
                                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                _getToothName(toothNumber),
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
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
                  const Divider(color: Color(0xFF1E2D3D), height: 24),
                  const Text('Estado Registrado:', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _buildStatusChip('HEALTHY', 'Saludable', currentStatus, (s) => setModalState(() => currentStatus = s)),
                      _buildStatusChip('IN_TREATMENT', 'En Tratamiento', currentStatus, (s) => setModalState(() => currentStatus = s)),
                      _buildStatusChip('SCHEDULED', 'Programado', currentStatus, (s) => setModalState(() => currentStatus = s)),
                      _buildStatusChip('ALERT', 'Alerta', currentStatus, (s) => setModalState(() => currentStatus = s)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: notesCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'Notas Clínicas de la Pieza',
                      labelStyle: TextStyle(color: Colors.white70),
                      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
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

  Widget _buildStatusChip(String value, String label, String selectedValue, ValueChanged<String> onSelected) {
    final isSelected = value == selectedValue;
    final color = _getStatusColor(value);
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: isSelected ? Colors.white : Colors.white70,
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      selectedColor: color,
      backgroundColor: const Color(0xFF0A1118),
      side: BorderSide(color: isSelected ? color : const Color(0xFF1E2D3D)),
      onSelected: (_) => onSelected(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF007A8C);
    const darkBg = Color(0xFF0A1118);
    const cardBg = Color(0xFF131D27);
    const surfaceBorder = Color(0xFF1E2D3D);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients/${widget.patientId}');
            }
          },
        ),
        title: const Text(
          'Evolución Dental 3D',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _loadEvolution,
          ),
        ],
      ),
      body: _buildBody(primaryColor, cardBg, surfaceBorder),
    );
  }

  Widget _buildBody(Color primaryColor, Color cardBg, Color surfaceBorder) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF007A8C)));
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
              Text(_errorMessage ?? 'Error al cargar evolución dental', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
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
                const Icon(Icons.info_outline, color: Colors.cyanAccent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    disclaimer,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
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
                      const Text('Presupuesto Aprobado', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      const SizedBox(height: 4),
                      Text(
                        'S/. ${approvedBudget.toStringAsFixed(2)}',
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
                      const Text('Próxima Cita', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      const SizedBox(height: 4),
                      Text(
                        nextAppointment != null ? nextAppointment.toString().substring(0, 10) : 'No programada',
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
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
                _buildStatItem('Saludable', '$healthyCount', const Color(0xFF4CAF50)),
                _buildStatItem('Tratamiento', '$inTreatmentCount', const Color(0xFFFF9800)),
                _buildStatItem('Programado', '$scheduledCount', const Color(0xFF2196F3)),
                _buildStatItem('Alerta', '$alertCount', const Color(0xFFE53935)),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Arcada Dental Superior (Maxilar)
          const Center(
            child: Text(
              'MAXILAR SUPERIOR',
              style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2),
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
          const Center(
            child: Text(
              'MANDÍBULA INFERIOR',
              style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2),
            ),
          ),
          const SizedBox(height: 24),

          // Guía interactiva
          const Center(
            child: Text(
              'Toca cualquier pieza dental para consultar o actualizar su estado.',
              style: TextStyle(color: Colors.white38, fontSize: 12),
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
            color: Colors.white24,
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

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10)),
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
