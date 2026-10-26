import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/patient_record_repository.dart';

class O032ClinicalTimelineScreen extends StatefulWidget {
  final String patientId;
  final PatientRecordRepository? repository;

  const O032ClinicalTimelineScreen({
    super.key,
    required this.patientId,
    this.repository,
  });

  @override
  State<O032ClinicalTimelineScreen> createState() => _O032ClinicalTimelineScreenState();
}

class _O032ClinicalTimelineScreenState extends State<O032ClinicalTimelineScreen> {
  late final PatientRecordRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  List<dynamic> _events = [];
  String _selectedFilter = 'ALL';

  final List<Map<String, String>> _filterOptions = [
    {'label': 'Todos', 'value': 'ALL'},
    {'label': 'Evaluación', 'value': 'EVALUATION'},
    {'label': 'Orden Clínica', 'value': 'CLINICAL_ORDER'},
    {'label': 'Radiografía', 'value': 'XRAY'},
    {'label': 'Plan', 'value': 'TREATMENT_PLAN'},
    {'label': 'Presupuesto', 'value': 'BUDGET'},
    {'label': 'Pago', 'value': 'PAYMENT'},
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientRecordRepository();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.getPatientTimeline(
        widget.patientId,
        eventType: _selectedFilter == 'ALL' ? null : _selectedFilter,
      );
      if (mounted) {
        setState(() {
          _events = list;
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

  void _onFilterChanged(String val) {
    setState(() {
      _selectedFilter = val;
    });
    _loadEvents();
  }

  Future<void> _showAddEventDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedType = 'EVALUATION';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF131D27),
              title: const Text('Nuevo Evento Clínico', style: TextStyle(color: Colors.white, fontSize: 16)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      dropdownColor: const Color(0xFF1B2735),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Tipo de Evento',
                        labelStyle: TextStyle(color: Colors.white70),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'EVALUATION', child: Text('Evaluación Preliminar')),
                        DropdownMenuItem(value: 'CLINICAL_ORDER', child: Text('Orden Clínica')),
                        DropdownMenuItem(value: 'XRAY', child: Text('Radiografía')),
                        DropdownMenuItem(value: 'TREATMENT_PLAN', child: Text('Plan de Tratamiento')),
                        DropdownMenuItem(value: 'BUDGET', child: Text('Presupuesto')),
                        DropdownMenuItem(value: 'PAYMENT', child: Text('Pago Registrado')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedType = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Título del Evento',
                        labelStyle: TextStyle(color: Colors.white70),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Descripción / Hallazgo',
                        labelStyle: TextStyle(color: Colors.white70),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancelar', style: TextStyle(color: Colors.white60)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007A8C)),
                  onPressed: () {
                    if (titleCtrl.text.trim().isNotEmpty && descCtrl.text.trim().isNotEmpty) {
                      Navigator.of(ctx).pop(true);
                    }
                  },
                  child: const Text('Guardar', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      try {
        await _repository.createTimelineEvent(
          widget.patientId,
          eventType: selectedType,
          title: titleCtrl.text.trim(),
          description: descCtrl.text.trim(),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Evento incorporado a la línea de tiempo.')),
          );
          _loadEvents();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
          );
        }
      }
    }
  }

  void _showEventDetail(Map<String, dynamic> ev) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131D27),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_getEventIcon(ev['event_type']), color: const Color(0xFF007A8C), size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ev['title'] ?? 'Detalle del Evento',
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Fecha: ${ev['created_at'] != null ? ev['created_at'].toString().replaceAll('T', ' ').substring(0, 16) : 'N/A'}',
                style: const TextStyle(color: Colors.white54, fontSize: 13),
              ),
              const Divider(color: Color(0xFF1E2D3D), height: 24),
              const Text('Descripción Clínica:', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                ev['description'] ?? 'Sin descripción.',
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
              if (ev['details_json'] != null) ...[
                const SizedBox(height: 12),
                const Text('Detalles Complementarios:', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  ev['details_json'].toString(),
                  style: const TextStyle(color: Colors.white54, fontSize: 12, fontFamily: 'monospace'),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007A8C)),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cerrar', style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        );
      },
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
          'Línea de Tiempo Clínica',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _loadEvents,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddEventDialog,
        backgroundColor: primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Nuevo Evento', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Column(
        children: [
          // Barra horizontal de Filtros (HU0053 CA2)
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              color: cardBg,
              border: Border(bottom: BorderSide(color: surfaceBorder)),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filterOptions.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final opt = _filterOptions[index];
                final isSelected = opt['value'] == _selectedFilter;
                return ChoiceChip(
                  label: Text(
                    opt['label']!,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white70,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: primaryColor,
                  backgroundColor: darkBg,
                  side: BorderSide(color: isSelected ? primaryColor : surfaceBorder),
                  onSelected: (selected) {
                    if (selected) _onFilterChanged(opt['value']!);
                  },
                );
              },
            ),
          ),

          // Lista Cronológica de Eventos (HU0053 CA1)
          Expanded(
            child: _buildTimelineContent(primaryColor, cardBg, surfaceBorder),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineContent(Color primaryColor, Color cardBg, Color surfaceBorder) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF007A8C)));
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.amber),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                onPressed: _loadEvents,
                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (_events.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_toggle_off, size: 54, color: Colors.white.withValues(alpha: 0.3)),
              const SizedBox(height: 14),
              const Text(
                'Sin eventos en esta categoría',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                'Usa el botón "+ Nuevo Evento" para registrar una acción en el expediente.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadEvents,
      color: primaryColor,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        itemCount: _events.length,
        itemBuilder: (context, index) {
          final ev = _events[index];
          final dateStr = ev['created_at'] != null
              ? ev['created_at'].toString().replaceAll('T', ' ').substring(0, 16)
              : '';

          return InkWell(
            onTap: () => _showEventDetail(ev),
            borderRadius: BorderRadius.circular(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Línea e Icono de Nodo del Timeline
                Column(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: primaryColor, width: 2),
                      ),
                      child: Icon(_getEventIcon(ev['event_type']), color: Colors.white, size: 18),
                    ),
                    if (index < _events.length - 1)
                      Container(
                        width: 2,
                        height: 60,
                        color: surfaceBorder,
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                // Tarjeta del Evento
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: surfaceBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                ev['title'] ?? 'Evento Clínico',
                                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                            ),
                            Text(dateStr, style: const TextStyle(color: Colors.white38, fontSize: 11)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ev['description'] ?? '',
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              'Ver detalle →',
                              style: TextStyle(color: primaryColor, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  IconData _getEventIcon(String? type) {
    switch (type) {
      case 'EVALUATION':
        return Icons.search;
      case 'CLINICAL_ORDER':
        return Icons.description_outlined;
      case 'XRAY':
        return Icons.photo_size_select_actual_outlined;
      case 'TREATMENT_PLAN':
        return Icons.medical_services_outlined;
      case 'BUDGET':
        return Icons.request_quote_outlined;
      case 'PAYMENT':
        return Icons.payments_outlined;
      default:
        return Icons.event_note_outlined;
    }
  }
}
