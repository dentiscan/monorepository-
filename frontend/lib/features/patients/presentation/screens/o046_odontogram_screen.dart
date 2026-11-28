import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/errors/app_error_handler.dart';
import 'package:frontend/core/guards/membership_guard.dart';
import '../../data/treatment_repository.dart';

class O046OdontogramScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final TreatmentRepository? repository;

  const O046OdontogramScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.repository,
  });

  @override
  State<O046OdontogramScreen> createState() => _O046OdontogramScreenState();
}

class _O046OdontogramScreenState extends State<O046OdontogramScreen> with SingleTickerProviderStateMixin {
  late final TreatmentRepository _repository;
  late final TabController _tabController;

  // Selected FDI teeth
  final Set<int> _selectedTeeth = {};

  // Data
  List<Map<String, dynamic>> _catalog = [];
  List<Map<String, dynamic>> _patientTreatments = [];
  bool _isLoading = true;

  // FDI Quadrants: 8 teeth each
  final List<int> _quadrant1 = [18, 17, 16, 15, 14, 13, 12, 11]; // Superior Derecho
  final List<int> _quadrant2 = [21, 22, 23, 24, 25, 26, 27, 28]; // Superior Izquierdo
  final List<int> _quadrant4 = [48, 47, 46, 45, 44, 43, 42, 41]; // Inferior Derecho
  final List<int> _quadrant3 = [31, 32, 33, 34, 35, 36, 37, 38]; // Inferior Izquierdo

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? TreatmentRepository();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final procs = await _repository.getProcedures(activeOnly: true);
      final treats = await _repository.getPatientTreatments(widget.patientId);
      if (mounted) {
        setState(() {
          _catalog = procs;
          _patientTreatments = treats;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggleTooth(int toothNumber) {
    setState(() {
      if (_selectedTeeth.contains(toothNumber)) {
        _selectedTeeth.remove(toothNumber);
      } else {
        _selectedTeeth.add(toothNumber);
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedTeeth.clear();
    });
  }

  void _openAssignTreatmentModal() {
    if (_catalog.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay procedimientos en el catálogo activo.')),
      );
      return;
    }

    Map<String, dynamic>? selectedProcedure = _catalog.first;
    final priceController = TextEditingController(
      text: (selectedProcedure['price'] as num?)?.toStringAsFixed(2) ?? '100.00',
    );
    final notesController = TextEditingController();
    String selectedSurface = 'O'; // Oclusal por defecto

    final isDark = AppColors.isDark(context);
    final modalBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final fieldBg = isDark ? AppColors.figmaDarkInput : const Color(0xFFF8FAFC);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: modalBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final double unitPrice = double.tryParse(priceController.text.trim()) ?? 0.0;
            final int count = _selectedTeeth.isEmpty ? 1 : _selectedTeeth.length;
            final double totalPrice = unitPrice * count;

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Asignar Tratamiento al Plan',
                            style: TextStyle(color: textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close, color: textSecondary),
                          onPressed: () => Navigator.of(modalContext).pop(),
                        ),
                      ],
                    ),
                    Divider(color: surfaceBorder),
                    const SizedBox(height: 10),

                    // Piezas seleccionadas
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: fieldBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: surfaceBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline, color: Color(0xFF00B4D8), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedTeeth.isEmpty
                                  ? 'Procedimiento General (sin pieza dental específica)'
                                  : 'Piezas FDI: ${_selectedTeeth.toList()..sort()}',
                              style: TextStyle(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Selector de Procedimiento del catálogo (HU0023 CA1)
                    Text('Procedimiento Clínico *', style: TextStyle(color: textSecondary, fontSize: 13)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<Map<String, dynamic>>(
                      initialValue: selectedProcedure,
                      isExpanded: true,
                      key: const Key('select_procedure_dropdown'),
                      dropdownColor: modalBg,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: fieldBg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: surfaceBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: surfaceBorder),
                        ),
                      ),
                      items: _catalog.map((proc) {
                        return DropdownMenuItem<Map<String, dynamic>>(
                          value: proc,
                          child: Text(
                            '${proc['name']} (S/. ${(proc['price'] as num).toStringAsFixed(2)})',
                            style: TextStyle(color: textPrimary, fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() {
                            selectedProcedure = val;
                            priceController.text = (val['price'] as num).toStringAsFixed(2);
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),

                    // Superficie Dental & Precio Unitario
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Superficie', style: TextStyle(color: textSecondary, fontSize: 13)),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                initialValue: selectedSurface,
                                isExpanded: true,
                                dropdownColor: modalBg,
                                style: TextStyle(color: textPrimary),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: fieldBg,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(color: surfaceBorder),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(color: surfaceBorder),
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'O', child: Text('Oclusal (O)', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'M', child: Text('Mesial (M)', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'D', child: Text('Distal (D)', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'V', child: Text('Vestibular (V)', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'P', child: Text('Palatina/Lingual (P)', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'GENERAL', child: Text('Toda la pieza', overflow: TextOverflow.ellipsis)),
                                ],
                                onChanged: (val) {
                                  if (val != null) setModalState(() => selectedSurface = val);
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Precio Unit. (S/.) *', style: TextStyle(color: textSecondary, fontSize: 13)),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: priceController,
                                key: const Key('unit_price_field'),
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: TextStyle(color: textPrimary),
                                decoration: InputDecoration(
                                  prefixText: 'S/. ',
                                  prefixStyle: const TextStyle(color: Color(0xFF00B4D8)),
                                  filled: true,
                                  fillColor: fieldBg,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(color: surfaceBorder),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(color: surfaceBorder),
                                  ),
                                ),
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Notas Clínicas
                    Text('Notas Clínicas del Tratamiento', style: TextStyle(color: textSecondary, fontSize: 13)),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: notesController,
                      key: const Key('treatment_notes_field'),
                      maxLines: 2,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Diagnóstico específico, indicaciones o técnica...',
                        hintStyle: TextStyle(color: textSecondary),
                        filled: true,
                        fillColor: fieldBg,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: surfaceBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: surfaceBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Resumen de Presupuesto Estimado
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isDark ? const Color(0xFF2E4360) : const Color(0xFFBAE6FD)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Total ($count ${_selectedTeeth.length <= 1 ? "pieza" : "piezas"}):',
                              style: TextStyle(color: textSecondary, fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'S/. ${totalPrice.toStringAsFixed(2)}',
                            style: const TextStyle(color: Color(0xFF00B4D8), fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Botón Confirmar
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        key: const Key('confirm_assign_treatment_button'),
                        onPressed: () async {
                          final price = double.tryParse(priceController.text.trim()) ?? 0.0;
                          if (price < 0) return;

                          // Validation: if procedure requires tooth and none selected
                          if (!MembershipGuard.canPerform(context, operationName: 'Añadir tratamiento al odontograma')) {
                            return;
                          }

                          if (selectedProcedure?['category'] == 'OPERATORIA' && _selectedTeeth.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Debe seleccionar al menos una pieza dental para este procedimiento.'),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }

                          Navigator.of(modalContext).pop();
                          try {
                            await _repository.createPatientTreatments(
                              widget.patientId,
                              procedureId: selectedProcedure?['id'],
                              procedureName: selectedProcedure?['name'] ?? 'Procedimiento',
                              procedureCategory: selectedProcedure?['category'] ?? 'GENERAL',
                              teeth: _selectedTeeth.toList(),
                              toothSurface: selectedSurface,
                              unitPrice: price,
                              clinicalNotes: notesController.text.trim(),
                            );
                            _clearSelection();
                            _loadData();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Tratamiento(s) añadido(s) exitosamente al plan clínico.'),
                                  backgroundColor: Colors.teal,
                                ),
                              );
                            }
                          } catch (e) {
                            if (mounted) {
                              AppErrorHandler.handleError(
                                context,
                                e,
                                operationName: 'Añadir tratamiento al odontograma',
                              );
                            }
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00B4D8),
                          foregroundColor: const Color(0xFF0F172A),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Confirmar Asignación', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildToothWidget(int toothNumber) {
    final isSelected = _selectedTeeth.contains(toothNumber);
    final hasTreatments = _patientTreatments.any((t) => t['tooth_number'] == toothNumber);
    final isDark = AppColors.isDark(context);

    Color bgColor = isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9);
    Color borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1);
    if (isSelected) {
      bgColor = const Color(0xFF00B4D8).withValues(alpha: 0.35);
      borderColor = const Color(0xFF00B4D8);
    } else if (hasTreatments) {
      bgColor = Colors.amber.withValues(alpha: 0.2);
      borderColor = Colors.amber;
    }

    return GestureDetector(
      key: Key('tooth_$toothNumber'),
      onTap: () => _toggleTooth(toothNumber),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 38,
        height: 52,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: isSelected ? 2 : 1),
          boxShadow: isSelected
              ? [BoxShadow(color: const Color(0xFF00B4D8).withValues(alpha: 0.4), blurRadius: 6, spreadRadius: 1)]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.crop_square_rounded,
              size: 16,
              color: isSelected
                  ? const Color(0xFF00B4D8)
                  : (hasTreatments ? Colors.amber : (isDark ? Colors.white54 : const Color(0xFF64748B))),
            ),
            const SizedBox(height: 2),
            Text(
              '$toothNumber',
              style: TextStyle(
                color: isSelected
                    ? (isDark ? Colors.white : const Color(0xFF0369A1))
                    : (isDark ? Colors.white70 : const Color(0xFF334155)),
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOdontogramTab() {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Banner de Selección y Acciones
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: surfaceBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedTeeth.isEmpty
                            ? 'Selecciona una o más piezas dentales'
                            : '${_selectedTeeth.length} ${_selectedTeeth.length == 1 ? "pieza seleccionada" : "piezas seleccionadas"}',
                        style: TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _selectedTeeth.isEmpty
                            ? 'Toca las piezas en el odontograma FDI para asociar tratamiento.'
                            : 'FDI: ${_selectedTeeth.toList()..sort()}',
                        style: TextStyle(color: textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (_selectedTeeth.isNotEmpty) ...[
                  TextButton(
                    key: const Key('clear_selection_button'),
                    onPressed: _clearSelection,
                    child: Text('Limpiar', style: TextStyle(color: textSecondary)),
                  ),
                  const SizedBox(width: 6),
                ],
                ElevatedButton.icon(
                  key: const Key('assign_treatment_action_button'),
                  onPressed: _openAssignTreatmentModal,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Asignar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00B4D8),
                    foregroundColor: const Color(0xFF0F172A),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Arcada Superior
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: surfaceBorder),
            ),
            child: Column(
              children: [
                Text(
                  'ARCADA SUPERIOR (MAXILAR)',
                  style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Cuadrante 1
                      Row(children: _quadrant1.map(_buildToothWidget).toList()),
                      Container(width: 2, height: 44, color: const Color(0xFF00B4D8).withValues(alpha: 0.5), margin: const EdgeInsets.symmetric(horizontal: 6)),
                      // Cuadrante 2
                      Row(children: _quadrant2.map(_buildToothWidget).toList()),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('18..11 (Der)', style: TextStyle(color: textSecondary, fontSize: 10)),
                    Text('21..28 (Izq)', style: TextStyle(color: textSecondary, fontSize: 10)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Arcada Inferior
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: surfaceBorder),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('48..41 (Der)', style: TextStyle(color: textSecondary, fontSize: 10)),
                    Text('31..38 (Izq)', style: TextStyle(color: textSecondary, fontSize: 10)),
                  ],
                ),
                const SizedBox(height: 4),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Cuadrante 4
                      Row(children: _quadrant4.map(_buildToothWidget).toList()),
                      Container(width: 2, height: 44, color: const Color(0xFF00B4D8).withValues(alpha: 0.5), margin: const EdgeInsets.symmetric(horizontal: 6)),
                      // Cuadrante 3
                      Row(children: _quadrant3.map(_buildToothWidget).toList()),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'ARCADA INFERIOR (MANDIBULAR)',
                  style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Leyenda de Colores
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildLegendItem(isDark ? const Color(0xFF2E3846) : const Color(0xFFCBD5E1), 'Saludable', textSecondary),
              const SizedBox(width: 14),
              _buildLegendItem(const Color(0xFF00B4D8), 'Seleccionado', textSecondary),
              const SizedBox(width: 14),
              _buildLegendItem(Colors.amber, 'En Tratamiento', textSecondary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label, Color textSecondary) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: textSecondary, fontSize: 11)),
      ],
    );
  }

  Widget _buildPlanTab() {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    if (_patientTreatments.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.assignment_outlined, color: textSecondary, size: 54),
            const SizedBox(height: 12),
            Text('No hay tratamientos asignados al plan', style: TextStyle(color: textPrimary, fontSize: 16)),
            const SizedBox(height: 6),
            Text('Selecciona piezas en el odontograma y pulsa "Asignar".', style: TextStyle(color: textSecondary, fontSize: 13)),
          ],
        ),
      );
    }

    final double totalPlan = _patientTreatments.fold(
      0.0,
      (sum, item) => sum + ((item['price'] as num?)?.toDouble() ?? 0.0),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Totalizador
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF134E48).withValues(alpha: 0.3) : const Color(0xFFCCFBF1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? const Color(0xFF0D9488) : const Color(0xFF99F6E4)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Presupuesto Total del Plan:', style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold)),
              Text('S/. ${totalPlan.toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFF0D9488), fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Lista de tratamientos
        ..._patientTreatments.map((t) {
          final tooth = t['tooth_number'];
          final price = (t['price'] as num?)?.toDouble() ?? 0.0;
          final status = t['status'] ?? 'PLANNED';

          Color statusColor = Colors.orange;
          if (status == 'COMPLETED') statusColor = Colors.teal;
          if (status == 'IN_PROGRESS') statusColor = Colors.lightBlue;

          return Container(
            key: Key('treatment_item_${t['id']}'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: surfaceBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF00B4D8).withValues(alpha: 0.2),
                  child: Text(
                    tooth != null ? '$tooth' : 'G',
                    style: const TextStyle(color: Color(0xFF00B4D8), fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t['procedure_name'] ?? 'Procedimiento',
                        style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            tooth != null ? 'Pieza #$tooth (${t['tooth_surface'] ?? "GENERAL"})' : 'Tratamiento General',
                            style: TextStyle(color: textSecondary, fontSize: 12),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              status,
                              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      if (t['clinical_notes'] != null && (t['clinical_notes'] as String).isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          t['clinical_notes'],
                          style: TextStyle(color: textSecondary, fontSize: 12, fontStyle: FontStyle.italic),
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'S/. ${price.toStringAsFixed(2)}',
                      style: const TextStyle(color: Color(0xFF00B4D8), fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    IconButton(
                      key: Key('delete_treatment_${t['id']}'),
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFE53935), size: 20),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () async {
                        await _repository.deletePatientTreatment(t['id']);
                        _loadData();
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bgColor = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    const primaryColor = Color(0xFF00B4D8);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('o046_back_btn'),
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushReplacementNamed('/dashboard');
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Odontograma y Plan de Tratamiento',
              style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.patientName,
              style: TextStyle(color: textSecondary, fontSize: 12),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: primaryColor,
          labelColor: primaryColor,
          unselectedLabelColor: textSecondary,
          tabs: const [
            Tab(text: 'Odontograma FDI', icon: Icon(Icons.grid_view)),
            Tab(text: 'Plan de Tratamientos', icon: Icon(Icons.list_alt)),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryColor))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildOdontogramTab(),
                _buildPlanTab(),
              ],
            ),
    );
  }
}
