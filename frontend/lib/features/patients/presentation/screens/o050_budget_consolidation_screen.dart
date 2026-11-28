import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import '../../data/budget_repository.dart';
import '../../data/treatment_repository.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/errors/app_error_handler.dart';
import '../../../../core/guards/membership_guard.dart';

class O050BudgetConsolidationScreen extends StatefulWidget {
  final String patientId;
  final String? initialBudgetId;

  const O050BudgetConsolidationScreen({
    super.key,
    required this.patientId,
    this.initialBudgetId,
  });

  @override
  State<O050BudgetConsolidationScreen> createState() => _O050BudgetConsolidationScreenState();
}

class _O050BudgetConsolidationScreenState extends State<O050BudgetConsolidationScreen> {
  late final BudgetRepository _budgetRepo;
  late final TreatmentRepository _treatmentRepo;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  List<TreatmentBudgetModel> _budgets = [];
  TreatmentBudgetModel? _activeBudget;

  // Form state
  final TextEditingController _titleController = TextEditingController(text: 'Presupuesto Integral');
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _discountValController = TextEditingController(text: '0');

  String _discountType = 'NONE'; // NONE, PERCENTAGE, FIXED
  List<BudgetItemModel> _items = [];

  @override
  void initState() {
    super.initState();
    final dio = Dio();
    const storage = FlutterSecureStorage();
    _budgetRepo = BudgetRepository(dio: dio, secureStorage: storage);
    _treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);
    _loadData();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _discountValController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final budgets = await _budgetRepo.getPatientBudgets(widget.patientId);
      setState(() {
        _budgets = budgets;
      });

      if (widget.initialBudgetId != null) {
        final match = budgets.where((b) => b.id == widget.initialBudgetId).toList();
        if (match.isNotEmpty) {
          _selectBudget(match.first);
          setState(() => _isLoading = false);
          return;
        }
      }

      if (budgets.isNotEmpty) {
        _selectBudget(budgets.first);
      } else {
        // Auto-consolidate treatments from patient treatment plan (HU0024 CA1)
        final treatments = await _treatmentRepo.getPatientTreatments(widget.patientId);
        final initialItems = treatments.map((t) {
          final price = (t['price'] as num?)?.toDouble() ?? 0.0;
          return BudgetItemModel(
            id: 'temp-${t['id']}',
            treatmentId: t['id']?.toString(),
            procedureName: t['procedure_name']?.toString() ?? 'Procedimiento',
            toothNumber: t['tooth_number'] != null ? int.tryParse(t['tooth_number'].toString()) : null,
            toothSurface: t['tooth_surface']?.toString() ?? 'GENERAL',
            unitPrice: price,
            quantity: 1,
            subtotal: price,
            notes: t['clinical_notes']?.toString(),
          );
        }).toList();

        setState(() {
          _items = initialItems;
          _activeBudget = null;
          _titleController.text = 'Presupuesto de Inicio de Tratamiento';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'No se pudo cargar el presupuesto: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _selectBudget(TreatmentBudgetModel budget) {
    setState(() {
      _activeBudget = budget;
      _titleController.text = budget.title;
      _notesController.text = budget.notes ?? '';
      _discountType = budget.discountType;
      _discountValController.text = budget.discountValue > 0 ? budget.discountValue.toStringAsFixed(1) : '0';
      _items = List.from(budget.items);
    });
  }

  double get _subtotal {
    return _items.fold(0.0, (acc, item) => acc + (item.unitPrice * item.quantity));
  }

  double get _discountAmount {
    final val = double.tryParse(_discountValController.text) ?? 0.0;
    if (_discountType == 'PERCENTAGE' && val > 0) {
      return _subtotal * (val / 100.0);
    } else if (_discountType == 'FIXED' && val > 0) {
      return val > _subtotal ? _subtotal : val;
    }
    return 0.0;
  }

  double get _totalAmount {
    return (_subtotal - _discountAmount).clamp(0.0, double.infinity);
  }

  void _recalculate() {
    setState(() {});
  }

  void _openAddManualTreatmentDialog() {
    final isDark = AppColors.isDark(context);
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final toothCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String surface = 'GENERAL';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
            ),
            title: Row(
              children: [
                Icon(Icons.add_circle_outline, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Procedimiento Manual',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF1E293B)),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const Key('manual_procedure_name'),
                    controller: nameCtrl,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'Nombre del Procedimiento *',
                      labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                      hintText: 'Ej. Blanqueamiento Dental Especial',
                      hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText.withValues(alpha: 0.6) : null),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('manual_procedure_price'),
                          controller: priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          decoration: InputDecoration(
                            labelText: 'Precio (S/.) *',
                            labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                            prefixText: 'S/. ',
                            prefixStyle: TextStyle(color: isDark ? Colors.white : Colors.black87),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const Key('manual_procedure_tooth'),
                          controller: toothCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                          decoration: InputDecoration(
                            labelText: 'Pieza FDI (opcional)',
                            labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                            hintText: 'Ej. 16',
                            hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText.withValues(alpha: 0.6) : null),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: surface,
                    dropdownColor: isDark ? AppColors.figmaDarkCard : Colors.white,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'Cara Dental',
                      labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                      border: const OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'GENERAL', child: Text('General / Toda la Pieza')),
                      DropdownMenuItem(value: 'OCLUSAL', child: Text('Oclusal (O)')),
                      DropdownMenuItem(value: 'MESIAL', child: Text('Mesial (M)')),
                      DropdownMenuItem(value: 'DISTAL', child: Text('Distal (D)')),
                      DropdownMenuItem(value: 'VESTIBULAR', child: Text('Vestibular (V)')),
                      DropdownMenuItem(value: 'PALATINA', child: Text('Palatina / Lingual (P/L)')),
                    ],
                    onChanged: (val) => setDlgState(() => surface = val ?? 'GENERAL'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('manual_procedure_notes'),
                    controller: notesCtrl,
                    maxLines: 2,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: 'Notas / Justificación Clínica',
                      labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                      hintText: 'Ej. Solicitud especial acordada en consulta.',
                      hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText.withValues(alpha: 0.6) : null),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Cancelar', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null)),
              ),
              ElevatedButton(
                key: const Key('btn_confirm_manual_procedure'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final price = double.tryParse(priceCtrl.text) ?? 0.0;
                  final tooth = int.tryParse(toothCtrl.text);

                  if (name.isEmpty || price <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Ingrese un nombre válido y un precio mayor a 0.')),
                    );
                    return;
                  }

                  setState(() {
                    _items.add(BudgetItemModel(
                      id: 'manual-${DateTime.now().millisecondsSinceEpoch}',
                      procedureName: name,
                      unitPrice: price,
                      toothNumber: tooth,
                      toothSurface: surface,
                      quantity: 1,
                      subtotal: price,
                      notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
                    ));
                  });
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Agregar'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openEditPriceDialog(int index) {
    final isDark = AppColors.isDark(context);
    final item = _items[index];
    final priceCtrl = TextEditingController(text: item.unitPrice.toStringAsFixed(2));
    final qtyCtrl = TextEditingController(text: item.quantity.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
        ),
        title: Text(
          'Editar Precio: ${item.procedureName}',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF1E293B)),
          overflow: TextOverflow.ellipsis,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: priceCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                labelText: 'Precio Unitario Pactado',
                labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                prefixText: 'S/. ',
                prefixStyle: TextStyle(color: isDark ? Colors.white : Colors.black87),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                labelText: 'Cantidad',
                labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancelar', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null)),
          ),
          ElevatedButton(
            onPressed: () {
              final newPrice = double.tryParse(priceCtrl.text) ?? item.unitPrice;
              final newQty = int.tryParse(qtyCtrl.text) ?? item.quantity;
              setState(() {
                _items[index] = BudgetItemModel(
                  id: item.id,
                  treatmentId: item.treatmentId,
                  procedureName: item.procedureName,
                  toothNumber: item.toothNumber,
                  toothSurface: item.toothSurface,
                  unitPrice: newPrice,
                  quantity: newQty > 0 ? newQty : 1,
                  subtotal: newPrice * (newQty > 0 ? newQty : 1),
                  notes: item.notes,
                );
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7), foregroundColor: Colors.white),
            child: const Text('Actualizar'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveBudget() async {
    if (!MembershipGuard.canPerform(context, operationName: 'Guardar presupuesto')) {
      return;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El presupuesto debe contener al menos un procedimiento.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final discVal = double.tryParse(_discountValController.text) ?? 0.0;
      if (_activeBudget == null) {
        // Create new
        final created = await _budgetRepo.createBudget(
          patientId: widget.patientId,
          title: _titleController.text.trim(),
          items: _items,
          discountType: _discountType,
          discountValue: discVal,
          notes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
        );
        setState(() {
          _activeBudget = created;
          _budgets.insert(0, created);
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Presupuesto v${created.version} creado exitosamente.')),
          );
        }
      } else {
        // Update existing (generates new version)
        final updated = await _budgetRepo.updateBudget(
          budgetId: _activeBudget!.id,
          title: _titleController.text.trim(),
          items: _items,
          discountType: _discountType,
          discountValue: discVal,
          notes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
        );
        setState(() {
          _activeBudget = updated;
          final idx = _budgets.indexWhere((b) => b.id == updated.id);
          if (idx >= 0) _budgets[idx] = updated;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Presupuesto actualizado a v${updated.version}.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Guardar presupuesto',
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  Future<void> _sendBudgetToPatient() async {
    if (!MembershipGuard.canPerform(context, operationName: 'Enviar presupuesto al paciente')) {
      return;
    }
    if (_activeBudget == null) {
      await _saveBudget();
      if (!mounted || _activeBudget == null) return;
    }

    final isDark = AppColors.isDark(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
        ),
        title: Text('Enviar Presupuesto', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1E293B), fontWeight: FontWeight.bold)),
        content: Text(
          '¿Desea enviar el presupuesto ${_activeBudget!.title} por un total de S/. ${_totalAmount.toStringAsFixed(2)} al paciente?\n\nEl paciente recibirá el desglose para su revisión y aprobación formal.',
          style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_send_budget'),
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7), foregroundColor: Colors.white),
            child: const Text('Confirmar Envío'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      final sent = await _budgetRepo.sendBudget(_activeBudget!.id);
      setState(() {
        _activeBudget = sent;
        final idx = _budgets.indexWhere((b) => b.id == sent.id);
        if (idx >= 0) _budgets[idx] = sent;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Presupuesto formal enviado al paciente con éxito.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Enviar presupuesto al paciente',
        );
      }
    } finally {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Presupuesto y Costos'),
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF1E293B),
        elevation: 0.5,
        actions: [
          if (_activeBudget != null)
            IconButton(
              key: const Key('btn_view_formal_report'),
              icon: Icon(Icons.description_outlined, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
              tooltip: 'Ver Reporte Clínico en PDF',
              onPressed: () {
                context.push('/patients/${widget.patientId}/reports/treatment-plan/${_activeBudget!.id}');
              },
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!, style: TextStyle(color: isDark ? Colors.white : null)))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Selector de Versiones / Presupuestos
                      if (_budgets.isNotEmpty) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Versiones de Presupuesto',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF475569)),
                            ),
                            TextButton.icon(
                              key: const Key('btn_create_new_budget_version'),
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('Nuevo Presupuesto'),
                              onPressed: () {
                                setState(() {
                                  _activeBudget = null;
                                  _titleController.text = 'Nuevo Presupuesto Clínico';
                                  _notesController.clear();
                                  _discountType = 'NONE';
                                  _discountValController.text = '0';
                                  _items = [];
                                });
                              },
                            )
                          ],
                        ),
                        SizedBox(
                          height: 40,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _budgets.length,
                            itemBuilder: (context, i) {
                              final b = _budgets[i];
                              final isSelected = _activeBudget?.id == b.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: ChoiceChip(
                                  label: Text('v${b.version} (${b.status}) - S/. ${b.totalAmount.toStringAsFixed(0)}'),
                                  selected: isSelected,
                                  onSelected: (_) => _selectBudget(b),
                                  backgroundColor: isDark ? AppColors.figmaDarkCard : null,
                                  selectedColor: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),
                                  labelStyle: TextStyle(
                                    color: isSelected
                                        ? (isDark ? Colors.white : const Color(0xFF0369A1))
                                        : (isDark ? AppColors.figmaDarkMutedText : const Color(0xFF475569)),
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    fontSize: 12,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Tarjeta de Datos del Presupuesto
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                        ),
                        color: isDark ? AppColors.figmaDarkCard : Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _titleController,
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
                                      decoration: InputDecoration(
                                        labelText: 'Título del Presupuesto',
                                        labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                                        isDense: true,
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  if (_activeBudget != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _activeBudget!.status == 'SENT'
                                            ? (isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7))
                                            : _activeBudget!.status == 'APPROVED'
                                                ? (isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5))
                                                : (isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9)),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        _activeBudget!.status,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: _activeBudget!.status == 'SENT'
                                              ? (isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E))
                                              : _activeBudget!.status == 'APPROVED'
                                                  ? (isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46))
                                                  : (isDark ? Colors.white70 : const Color(0xFF64748B)),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const Divider(height: 24),
                              TextField(
                                controller: _notesController,
                                maxLines: 2,
                                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                                decoration: InputDecoration(
                                  labelText: 'Observaciones para el Paciente',
                                  labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                                  hintText: 'Condiciones de pago, facilidades o validez de la oferta.',
                                  hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText.withValues(alpha: 0.6) : null),
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Listado de Procedimientos
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Procedimientos Consolidados',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : const Color(0xFF1E293B)),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btn_add_manual_procedure'),
                            onPressed: _openAddManualTreatmentDialog,
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('+ Ítem Manual'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7),
                              side: BorderSide(color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      if (_items.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.figmaDarkCard : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                          ),
                          child: Center(
                            child: Text(
                              'No hay procedimientos en este presupuesto.\nAgregue tratamientos manuales o importe del plan.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF94A3B8)),
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            return Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                              ),
                              color: isDark ? AppColors.figmaDarkCard : Colors.white,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.procedureName,
                                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : const Color(0xFF1E293B)),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 8,
                                            children: [
                                              if (item.toothNumber != null)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    'Pieza ${item.toothNumber}',
                                                    style: TextStyle(fontSize: 11, color: isDark ? Colors.white : const Color(0xFF0369A1)),
                                                  ),
                                                ),
                                              Text(
                                                'Cara: ${item.toothSurface}',
                                                style: TextStyle(fontSize: 11, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
                                              ),
                                              Text(
                                                'Cant: ${item.quantity}',
                                                style: TextStyle(fontSize: 11, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
                                              ),
                                            ],
                                          ),
                                          if (item.notes != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              item.notes!,
                                              style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ]
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          'S/. ${item.subtotal.toStringAsFixed(2)}',
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: Icon(Icons.edit, size: 16, color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B)),
                                              onPressed: () => _openEditPriceDialog(index),
                                              tooltip: 'Editar precio',
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFEF4444)),
                                              onPressed: () {
                                                setState(() => _items.removeAt(index));
                                              },
                                              tooltip: 'Eliminar del presupuesto',
                                            ),
                                          ],
                                        )
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 20),

                      // Tarjeta de Consolidación y Totales Financieros
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1)),
                        ),
                        color: isDark ? AppColors.figmaDarkCard : Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Resumen de Liquidación',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isDark ? Colors.white : const Color(0xFF1E293B)),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Subtotal:', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF475569))),
                                  Text('S/. ${_subtotal.toStringAsFixed(2)}', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : null)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // Selector de descuento
                              Row(
                                children: [
                                  Text('Descuento: ', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF475569))),
                                  const SizedBox(width: 8),
                                  DropdownButton<String>(
                                    value: _discountType,
                                    isDense: true,
                                    dropdownColor: isDark ? AppColors.figmaDarkCard : Colors.white,
                                    style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1E293B)),
                                    items: const [
                                      DropdownMenuItem(value: 'NONE', child: Text('Sin Descuento')),
                                      DropdownMenuItem(value: 'PERCENTAGE', child: Text('Porcentaje (%)')),
                                      DropdownMenuItem(value: 'FIXED', child: Text('Monto Fijo (S/.)')),
                                    ],
                                    onChanged: (val) {
                                      setState(() {
                                        _discountType = val ?? 'NONE';
                                        _recalculate();
                                      });
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  if (_discountType != 'NONE')
                                    Expanded(
                                      child: TextField(
                                        key: const Key('input_discount_value'),
                                        controller: _discountValController,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                                        onChanged: (_) => _recalculate(),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                          suffixText: _discountType == 'PERCENTAGE' ? '%' : 'S/.',
                                          suffixStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                                          border: const OutlineInputBorder(),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (_discountAmount > 0) ...[
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Descuento aplicado:', style: TextStyle(color: Color(0xFF10B981))),
                                    Text('- S/. ${_discountAmount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF10B981))),
                                  ],
                                ),
                              ],
                              const Divider(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total Presupuestado:',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                                  ),
                                  Text(
                                    key: const Key('text_total_budget_amount'),
                                    'S/. ${_totalAmount.toStringAsFixed(2)} PEN',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Botones Principales de Acción
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: const Key('btn_save_budget_version'),
                              onPressed: _isSaving ? null : _saveBudget,
                              icon: const Icon(Icons.save_outlined),
                              label: Text(_activeBudget == null ? 'Crear Presupuesto' : 'Guardar Versión'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                foregroundColor: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7),
                                side: BorderSide(color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              key: const Key('btn_send_budget_patient'),
                              onPressed: _isSaving ? null : _sendBudgetToPatient,
                              icon: const Icon(Icons.send_outlined),
                              label: const Text('Enviar al Paciente'),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                backgroundColor: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7),
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
    );
  }
}

