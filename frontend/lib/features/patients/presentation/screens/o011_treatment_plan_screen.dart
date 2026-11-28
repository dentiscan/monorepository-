import 'package:flutter/material.dart';
import '../../data/budget_repository.dart';
import '../../data/treatment_repository.dart';
import 'o064_add_treatment_condition_screen.dart';
import 'o012_treatment_budget_screen.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';

/// Pantalla Oficial Figma: O-011 · Generar Plan de Tratamiento (nodo 1984:57476)
/// Permite consolidar los hallazgos y procedimientos aprobados,
/// editar los precios individualmente para el presupuesto sin alterar el catálogo maestro,
/// agregar tratamientos adicionales (O-064) y previsualizar el presupuesto formal (O-012).
class O011TreatmentPlanScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? radiographId;
  final String? analysisId;
  final List<Map<String, dynamic>> approvedFindings;
  final List<Map<String, dynamic>> additionalTreatments;
  final String? initialBudgetId;
  final BudgetRepository? budgetRepository;
  final TreatmentRepository? treatmentRepository;
  final Map<String, dynamic>? radiographAnalysis;
  final String? radiographImageUrl;
  final RadiographRepository? radiographRepository;

  const O011TreatmentPlanScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.radiographId,
    this.analysisId,
    this.approvedFindings = const [],
    this.additionalTreatments = const [],
    this.initialBudgetId,
    this.budgetRepository,
    this.treatmentRepository,
    this.radiographAnalysis,
    this.radiographImageUrl,
    this.radiographRepository,
  });

  @override
  State<O011TreatmentPlanScreen> createState() => _O011TreatmentPlanScreenState();
}

class _O011TreatmentPlanScreenState extends State<O011TreatmentPlanScreen> {
  late final BudgetRepository _budgetRepo;
  late final TreatmentRepository _treatmentRepo;

  bool _isLoading = true;
  String? _errorMessage;
  TreatmentBudgetModel? _activeBudget;
  List<BudgetItemModel> _planItems = [];
  final Set<String> _excludedItemIds = {};
  String _effectivePatientName = '';
  String? _radiographId;
  String? _analysisId;
  Map<String, dynamic>? _radiographAnalysis;
  String? _radiographImageUrl;

  // Metadata de hallazgos por id (severidad, prioridad, duración, precio catalogo)
  final Map<String, Map<String, dynamic>> _itemMetadata = {};

  @override
  void initState() {
    super.initState();
    _budgetRepo = widget.budgetRepository ?? BudgetRepository(
      dio: null as dynamic,
      secureStorage: null as dynamic,
    );
    _treatmentRepo = widget.treatmentRepository ?? TreatmentRepository(
      dio: null as dynamic,
      secureStorage: null as dynamic,
    );
    _effectivePatientName = (widget.patientName.isNotEmpty && widget.patientName != 'Paciente') ? widget.patientName : '';
    _resolvePatientName();
    _initPlanData();
  }

  Future<void> _resolvePatientName() async {
    if (_effectivePatientName.isNotEmpty) return;
    try {
      final prof = await PatientRecordRepository().getPatientProfile(widget.patientId);
      final n = prof['full_name']?.toString();
      if (n != null && n.isNotEmpty && mounted) {
        setState(() => _effectivePatientName = n);
      }
    } catch (_) {
      if (mounted && _effectivePatientName.isEmpty) {
        setState(() => _effectivePatientName = widget.patientName.isNotEmpty ? widget.patientName : 'Carlos Mendoza Prado');
      }
    }
  }

  Future<void> _initPlanData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Registrar metadata de los hallazgos aprobados
      for (final f in widget.approvedFindings) {
        final cid = f['caries_id']?.toString() ?? f['id']?.toString() ?? 'f_${_itemMetadata.length + 1}';
        final durVal = f['duration_value'] ?? 30;
        final durUnit = f['duration_unit']?.toString() ?? 'minutos';
        final durStr = '$durVal $durUnit';
        final notes = (f['notes'] ?? f['custom_description'])?.toString();
        final prio = f['priority']?.toString() ?? 'Media';
        final String? sev = f['severity']?.toString();
        final proc = (f['procedure'] ?? f['name'])?.toString();
        final fdi = (f['tooth_fdi'] as int?) ?? int.tryParse(f['associated_fdi']?.toString() ?? '');

        final metaObj = {
          'id': cid,
          'caries_id': f['caries_id']?.toString(),
          'tooth_fdi': fdi,
          'procedure': proc,
          'severity': sev,
          'priority': prio,
          'duration': durStr,
          'duration_value': durVal,
          'duration_unit': durUnit,
          'catalog_price': (f['price'] as num?)?.toDouble() ?? 0.0,
          'notes': notes,
        };

        _itemMetadata[cid] = metaObj;
        if (f['id'] != null) _itemMetadata[f['id'].toString()] = metaObj;
        if (f['caries_id'] != null) _itemMetadata[f['caries_id'].toString()] = metaObj;
      }

      for (final tx in widget.additionalTreatments) {
        final txId = tx['id']?.toString() ?? 'tx_${_itemMetadata.length + 1}';
        final durVal = tx['duration_value'] ?? 30;
        final durUnit = tx['duration_unit']?.toString() ?? 'minutos';
        final durStr = '$durVal $durUnit';
        final notes = (tx['notes'] ?? tx['custom_description'])?.toString();
        final prio = tx['priority']?.toString() ?? 'Media';
        final String? sev = tx['severity']?.toString();
        final proc = (tx['procedure'] ?? tx['name'])?.toString();
        final fdi = (tx['tooth_fdi'] as int?) ?? (tx['tooth_number'] as int?) ?? int.tryParse(tx['associated_fdi']?.toString() ?? '');

        final metaObj = {
          'id': txId,
          'tooth_fdi': fdi,
          'procedure': proc,
          'severity': sev,
          'priority': prio,
          'duration': durStr,
          'duration_value': durVal,
          'duration_unit': durUnit,
          'catalog_price': (tx['price'] as num?)?.toDouble() ?? 0.0,
          'notes': notes,
        };

        _itemMetadata[txId] = metaObj;
        if (tx['id'] != null) _itemMetadata[tx['id'].toString()] = metaObj;
      }

      // 2. Construir ítems consolidados del caso clínico actual a partir de approvedFindings y additionalTreatments
      final caseItems = <BudgetItemModel>[];
      for (final f in widget.approvedFindings) {
        final cid = f['caries_id']?.toString() ?? f['id']?.toString() ?? 'f_${caseItems.length + 1}';
        final procName = f['procedure']?.toString() ?? 'Tratamiento Restaurador';
        final toothNum = (f['tooth_fdi'] as int?) ?? int.tryParse(f['associated_fdi']?.toString() ?? '');
        final price = (f['price'] as num?)?.toDouble() ?? 0.0;
        final notes = (f['notes'] ?? f['custom_description'])?.toString();
        caseItems.add(BudgetItemModel(
          id: cid,
          procedureName: procName,
          toothNumber: toothNum,
          unitPrice: price,
          quantity: 1,
          subtotal: price,
          notes: notes,
        ));
      }
      for (final tx in widget.additionalTreatments) {
        final txId = tx['id']?.toString() ?? 'tx_${caseItems.length + 1}';
        final procName = tx['procedure'] ?? tx['name'] ?? 'Tratamiento Adicional';
        final toothNum = (tx['tooth_fdi'] as int?) ?? (tx['tooth_number'] as int?) ?? int.tryParse(tx['associated_fdi']?.toString() ?? '');
        final price = (tx['price'] as num?)?.toDouble() ?? 0.0;
        final notes = (tx['notes'] ?? tx['custom_description'])?.toString();
        caseItems.add(BudgetItemModel(
          id: txId,
          procedureName: procName.toString(),
          toothNumber: toothNum,
          unitPrice: price,
          quantity: 1,
          subtotal: price,
          notes: notes,
        ));
      }

      // 3. Obtener o cargar el presupuesto DRAFT específico de esta radiografía / análisis
      TreatmentBudgetModel? targetBudget;
      final budgets = await _budgetRepo.getPatientBudgets(widget.patientId);
      final draftBudgets = budgets.where((b) =>
        b.status == 'DRAFT' &&
        ((widget.radiographId != null && widget.radiographId!.isNotEmpty && b.radiographId == widget.radiographId) ||
         (widget.analysisId != null && widget.analysisId!.isNotEmpty && b.analysisId == widget.analysisId) ||
         ((widget.radiographId == null || widget.radiographId!.isEmpty) && (widget.analysisId == null || widget.analysisId!.isEmpty)))
      ).toList();

      // Priorizar initialBudgetId cuando se edita un presupuesto específico desde el chat o historial
      if (widget.initialBudgetId != null && widget.initialBudgetId!.isNotEmpty) {
        try {
          targetBudget = await _budgetRepo.getBudgetById(widget.initialBudgetId!);
        } catch (_) {}
      } else if (draftBudgets.isNotEmpty) {
        targetBudget = draftBudgets.first;
      }

      // Si el presupuesto cargado ya fue emitido/aprobado (no es DRAFT) y NO había borrador previo,
      // creamos una nueva versión borrador dentro de la misma serie plan_id para versionado inmutable
      if (targetBudget != null && targetBudget.status != 'DRAFT') {
        final prev = targetBudget;
        final baseItems = prev.items.isNotEmpty
            ? prev.items
            : caseItems;

        targetBudget = await _budgetRepo.createBudget(
          patientId: widget.patientId,
          planId: prev.planId ?? prev.id,
          parentBudgetId: prev.id,
          radiographId: widget.radiographId ?? prev.radiographId,
          analysisId: widget.analysisId ?? prev.analysisId,
          title: prev.title,
          discountType: prev.discountType,
          discountValue: prev.discountValue,
          taxRate: prev.taxRate,
          notes: prev.notes,
          treatmentDurationValue: prev.treatmentDurationValue,
          treatmentDurationUnit: prev.treatmentDurationUnit,
          items: baseItems.where((it) => !_excludedItemIds.contains(it.id)).toList(),
        );

        _planItems = List<BudgetItemModel>.from(targetBudget.items);
      }

      targetBudget ??= draftBudgets.isNotEmpty ? draftBudgets.first : null;

      // Extraer IDs excluidos persistidos en las notas del presupuesto si existen
      if (targetBudget?.notes?.contains('EXCLUDED_IDS:') == true) {
        final raw = targetBudget!.notes!.split('EXCLUDED_IDS:').last.split(';').first.trim();
        if (raw != 'NONE' && raw.isNotEmpty) {
          _excludedItemIds.addAll(raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
        }
      }

      if (targetBudget != null && targetBudget.items.isNotEmpty) {
        // Preservar íntegramente todos los ítems existentes en el presupuesto (tanto con pieza FDI como de catálogo/servicios generales)
        _planItems = List<BudgetItemModel>.from(targetBudget.items);
      } else if (caseItems.isNotEmpty) {
        // Si el presupuesto borrador ya traía precios personalizados para los ítems del caso, preservarlos
        if (targetBudget != null && targetBudget.items.isNotEmpty) {
          for (int i = 0; i < caseItems.length; i++) {
            final ci = caseItems[i];
            final match = targetBudget.items.firstWhere(
              (it) => it.id == ci.id || (it.toothNumber == ci.toothNumber && it.procedureName.trim().toLowerCase() == ci.procedureName.trim().toLowerCase()),
              orElse: () => ci,
            );
            if (match.unitPrice > 0.0 && ci.unitPrice == 0.0) {
              caseItems[i] = BudgetItemModel(
                id: ci.id,
                procedureName: ci.procedureName,
                toothNumber: ci.toothNumber,
                unitPrice: match.unitPrice,
                quantity: ci.quantity,
                subtotal: match.unitPrice * ci.quantity,
                notes: ci.notes,
              );
            }
          }
        }

        if (targetBudget == null) {
          targetBudget = await _budgetRepo.createBudget(
            patientId: widget.patientId,
            radiographId: widget.radiographId,
            analysisId: widget.analysisId,
            title: 'Plan de Tratamiento · ${widget.patientName}',
            items: caseItems.where((it) => !_excludedItemIds.contains(it.id)).toList(),
            notes: _buildBudgetNotes(),
          );
        } else {
          // Sincronizar presupuesto remoto con los tratamientos activos del caso
          try {
            targetBudget = await _budgetRepo.updateBudget(
              budgetId: targetBudget.id,
              radiographId: widget.radiographId ?? targetBudget.radiographId,
              analysisId: widget.analysisId ?? targetBudget.analysisId,
              items: caseItems.where((it) => !_excludedItemIds.contains(it.id)).toList(),
              notes: _buildBudgetNotes(),
            );
          } catch (_) {}
        }

        _planItems = List<BudgetItemModel>.from(targetBudget?.items ?? caseItems);
      } else {
        if (targetBudget == null) {
          targetBudget = await _budgetRepo.createBudget(
            patientId: widget.patientId,
            radiographId: widget.radiographId,
            analysisId: widget.analysisId,
            title: 'Plan de Tratamiento · ${widget.patientName}',
            items: [],
          );
        }
        _planItems = List<BudgetItemModel>.from(targetBudget?.items ?? []);
      }

      _activeBudget = targetBudget;

      _radiographId = widget.radiographId ?? targetBudget?.radiographId;
      _analysisId = widget.analysisId ?? targetBudget?.analysisId;
      _radiographAnalysis = widget.radiographAnalysis;
      _radiographImageUrl = widget.radiographImageUrl;

      if ((_radiographId != null && _radiographId!.isNotEmpty) &&
          (_radiographAnalysis == null || _radiographImageUrl == null || _radiographImageUrl!.isEmpty)) {
        try {
          final radRepo = widget.radiographRepository ?? RadiographRepository();
          final anal = await radRepo.getRadiographAnalysis(_radiographId!);
          _radiographAnalysis = anal;
          _radiographImageUrl = anal['image_url']?.toString();
        } catch (_) {}
      }

      // Si el presupuesto trajo ítems sin metadata, asociar o completarla
      for (final item in _planItems) {
        if (!_itemMetadata.containsKey(item.id)) {
          Map<String, dynamic>? match;
          for (final m in _itemMetadata.values) {
            final mFdi = m['tooth_fdi'];
            final mProc = m['procedure']?.toString().toLowerCase().trim();
            final itemProc = item.procedureName.toLowerCase().trim();
            if (mFdi == item.toothNumber && (mProc == itemProc || (mProc != null && itemProc.contains(mProc)))) {
              match = m;
              break;
            }
          }
          if (match != null) {
            _itemMetadata[item.id] = Map<String, dynamic>.from(match);
            _itemMetadata[item.id]!['tooth_fdi'] ??= item.toothNumber;
            _itemMetadata[item.id]!['procedure'] ??= item.procedureName;
          } else {
            _itemMetadata[item.id] = {
              'id': item.id,
              'caries_id': item.id,
              'tooth_fdi': item.toothNumber,
              'procedure': item.procedureName,
              'severity': null,
              'priority': item.toothNumber != null ? 'Media' : null,
              'duration': '30 minutos',
              'duration_value': 30,
              'duration_unit': 'minutos',
              'catalog_price': item.unitPrice,
              'notes': item.notes,
              'is_general_service': item.toothNumber == null,
            };
          }
        } else if (item.notes != null && item.notes!.isNotEmpty) {
          _itemMetadata[item.id]!['notes'] ??= item.notes;
        }
      }
    } catch (e) {
      _errorMessage = 'Error al cargar el plan de tratamiento: $e';
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Map<String, dynamic> _getMetadataForItem(BudgetItemModel item) {
    if (_itemMetadata.containsKey(item.id)) {
      return _itemMetadata[item.id]!;
    }
    if (item.treatmentId != null && _itemMetadata.containsKey(item.treatmentId)) {
      return _itemMetadata[item.treatmentId]!;
    }
    for (final m in _itemMetadata.values) {
      final mFdi = m['tooth_fdi'];
      final mProc = m['procedure']?.toString().toLowerCase().trim();
      final itemProc = item.procedureName.toLowerCase().trim();
      if (mFdi == item.toothNumber && (mProc == itemProc || (mProc != null && itemProc.contains(mProc)))) {
        return m;
      }
    }
    if (item.toothNumber == null) {
      return {
        'severity': null,
        'priority': null,
        'duration': '30 minutos',
        'catalog_price': item.unitPrice,
        'notes': item.notes,
        'is_general_service': true,
      };
    }
    return {
      'severity': null,
      'priority': 'Media',
      'duration': '30 minutos',
      'catalog_price': item.unitPrice,
      'notes': item.notes,
    };
  }

  Color _getPriorityTextColor(String prio) {
    final p = prio.toUpperCase();
    if (p == 'ALTA') return const Color(0xFFDC2626);
    if (p == 'MEDIA') return const Color(0xFFD97706);
    if (p == 'BAJA') return const Color(0xFF15803D);
    return const Color(0xFF475569);
  }

  Color _getPriorityBgColor(String prio) {
    final p = prio.toUpperCase();
    if (p == 'ALTA') return const Color(0xFFEF4444).withValues(alpha: 0.12);
    if (p == 'MEDIA') return const Color(0xFFF59E0B).withValues(alpha: 0.12);
    if (p == 'BAJA') return const Color(0xFF10B981).withValues(alpha: 0.12);
    return const Color(0xFF64748B).withValues(alpha: 0.12);
  }

  Color _getSeverityTextColor(String? sev) {
    final s = (sev ?? '').toUpperCase();
    if (s == 'D4') return const Color(0xFF991B1B);
    if (s == 'D3') return const Color(0xFFDC2626);
    if (s == 'D2') return const Color(0xFFD97706);
    if (s == 'D1') return const Color(0xFF0284C7);
    return const Color(0xFF64748B);
  }

  Color _getSeverityBgColor(String? sev) {
    final s = (sev ?? '').toUpperCase();
    if (s == 'D4') return const Color(0xFFEF4444).withValues(alpha: 0.18);
    if (s == 'D3') return const Color(0xFFEF4444).withValues(alpha: 0.12);
    if (s == 'D2') return const Color(0xFFF59E0B).withValues(alpha: 0.12);
    if (s == 'D1') return const Color(0xFF0284C7).withValues(alpha: 0.12);
    return const Color(0xFF64748B).withValues(alpha: 0.12);
  }

  int get _activeCount {
    return _planItems.where((it) => !_excludedItemIds.contains(it.id)).length;
  }

  double _calculateTotal() {
    double total = 0.0;
    for (final item in _planItems) {
      if (!_excludedItemIds.contains(item.id)) {
        total += item.unitPrice * item.quantity;
      }
    }
    return total;
  }

  String _buildBudgetNotes() {
    if (_excludedItemIds.isEmpty) return 'EXCLUDED_IDS:NONE';
    return 'EXCLUDED_IDS:${_excludedItemIds.join(",")}';
  }

  Future<void> _excludeItem(String itemId) async {
    setState(() {
      _excludedItemIds.add(itemId);
    });

    if (_activeBudget != null) {
      try {
        final activeItems = _planItems.where((it) => !_excludedItemIds.contains(it.id)).toList();
        final updated = await _budgetRepo.updateBudget(
          budgetId: _activeBudget!.id,
          items: activeItems,
          notes: _buildBudgetNotes(),
        );
        setState(() => _activeBudget = updated);
      } catch (e) {
        debugPrint('[O-011] Advertencia sincronizando exclusión: $e');
      }
    }
  }

  Future<void> _restoreItem(String itemId) async {
    setState(() {
      _excludedItemIds.remove(itemId);
    });

    if (_activeBudget != null) {
      try {
        final activeItems = _planItems.where((it) => !_excludedItemIds.contains(it.id)).toList();
        final updated = await _budgetRepo.updateBudget(
          budgetId: _activeBudget!.id,
          items: activeItems,
          notes: _buildBudgetNotes(),
        );
        setState(() => _activeBudget = updated);
      } catch (e) {
        debugPrint('[O-011] Advertencia sincronizando restauración: $e');
      }
    }
  }

  Future<void> _openEditPriceDialog(BudgetItemModel item) async {
    final meta = _itemMetadata[item.id] ?? {};
    final priceCtrl = TextEditingController(text: item.unitPrice.toStringAsFixed(2));
    final initialDurVal = (meta['duration_value'] as int?) ??
        int.tryParse(meta['duration']?.toString().split(' ').first ?? '') ??
        30;
    final durValCtrl = TextEditingController(text: initialDurVal.toString());

    final rawUnit = meta['duration_unit']?.toString().toLowerCase().trim() ?? 'minutos';
    final allowedUnits = ['minutos', 'horas', 'días', 'semanas', 'meses'];
    String selectedUnit = allowedUnits.contains(rawUnit) ? rawUnit : 'minutos';

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: const [
                  Icon(Icons.edit_note, color: Color(0xFF0284C7)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Editar Tratamiento',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.procedureName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      if (item.toothNumber != null)
                        Text('Pieza FDI: ${item.toothNumber}', style: const TextStyle(fontSize: 12, color: Colors.grey))
                      else
                        const Text('Servicio General', style: TextStyle(fontSize: 12, color: Colors.grey)),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('price_input_dialog'),
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Precio asignado (S/)',
                          prefixText: 'S/ ',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Ingresa un monto válido';
                          }
                          final parsed = double.tryParse(val.replaceAll(',', '.'));
                          if (parsed == null || parsed < 0) {
                            return 'El precio no puede ser negativo o inválido';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: TextFormField(
                              key: const Key('duration_val_input_dialog'),
                              controller: durValCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Duración',
                                border: OutlineInputBorder(),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return 'Ingresa la duración';
                                }
                                final parsed = int.tryParse(val.trim());
                                if (parsed == null || parsed <= 0) {
                                  return 'Mayor a 0';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 6,
                            child: DropdownButtonFormField<String>(
                              key: const Key('duration_unit_dropdown_dialog'),
                              value: selectedUnit,
                              decoration: const InputDecoration(
                                labelText: 'Unidad',
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'minutos', child: Text('Minutos')),
                                DropdownMenuItem(value: 'horas', child: Text('Horas')),
                                DropdownMenuItem(value: 'días', child: Text('Días')),
                                DropdownMenuItem(value: 'semanas', child: Text('Semanas')),
                                DropdownMenuItem(value: 'meses', child: Text('Meses')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setDialogState(() => selectedUnit = val);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '* Este cambio aplica únicamente a este procedimiento en el presupuesto borrador.',
                        style: TextStyle(fontSize: 10.5, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  key: const Key('save_price_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (formKey.currentState?.validate() ?? false) {
                      final newPrice = double.tryParse(priceCtrl.text.replaceAll(',', '.')) ?? item.unitPrice;
                      final newDurVal = int.tryParse(durValCtrl.text.trim()) ?? initialDurVal;
                      Navigator.pop(ctx, {
                        'price': newPrice,
                        'duration_value': newDurVal,
                        'duration_unit': selectedUnit,
                      });
                    }
                  },
                  child: const Text('Guardar Cambios'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null) {
      final updatedPrice = result['price'] as double;
      final newDurVal = result['duration_value'] as int;
      final newDurUnit = result['duration_unit'] as String;

      final idx = _planItems.indexWhere((it) => it.id == item.id);
      if (idx >= 0) {
        final updatedItem = BudgetItemModel(
          id: item.id,
          treatmentId: item.treatmentId,
          procedureName: item.procedureName,
          toothNumber: item.toothNumber,
          toothSurface: item.toothSurface,
          unitPrice: updatedPrice,
          quantity: item.quantity,
          subtotal: updatedPrice * item.quantity,
          notes: item.notes,
        );

        setState(() {
          _planItems[idx] = updatedItem;
          final m = _itemMetadata[item.id] ?? <String, dynamic>{};
          m['duration_value'] = newDurVal;
          m['duration_unit'] = newDurUnit;
          m['duration'] = '$newDurVal $newDurUnit';
          m['catalog_price'] = m['catalog_price'] ?? item.unitPrice;
          _itemMetadata[item.id] = m;
        });

        if (_activeBudget != null) {
          try {
            final activeItems = _planItems.where((it) => !_excludedItemIds.contains(it.id)).toList();
            final updatedBudget = await _budgetRepo.updateBudget(
              budgetId: _activeBudget!.id,
              items: activeItems,
              notes: _buildBudgetNotes(),
            );
            setState(() {
              _activeBudget = updatedBudget;
            });
          } catch (e) {
            debugPrint('[O-011] Advertencia al persistir tratamiento en backend: $e');
          }
        }
      }
    }
  }

  Future<void> _navigateToAddTreatmentCondition() async {
    // Sintetizar hallazgos disponibles asegurando que los hallazgos validados con pieza FDI
    // continúen accesibles incluso si un tratamiento asociado fue excluido previamente
    final effectiveFindings = <Map<String, dynamic>>[];
    final seenFindingIds = <String>{};

    for (final f in widget.approvedFindings) {
      final id = f['id']?.toString() ?? f['caries_id']?.toString() ?? '';
      if (id.isNotEmpty && !seenFindingIds.contains(id)) {
        seenFindingIds.add(id);
        effectiveFindings.add(Map<String, dynamic>.from(f));
      }
    }

    // Agregar hallazgos derivados de los ítems clínicos con pieza FDI del plan (activos o excluidos)
    for (final item in _planItems) {
      if (item.toothNumber != null) {
        final meta = _getMetadataForItem(item);
        final cid = meta['caries_id']?.toString() ?? meta['id']?.toString() ?? 'finding_${item.toothNumber}_${item.id}';
        if (!seenFindingIds.contains(cid)) {
          seenFindingIds.add(cid);
          effectiveFindings.add({
            'id': cid,
            'caries_id': cid,
            'tooth_fdi': item.toothNumber,
            'associated_fdi': item.toothNumber,
            'tooth_number': item.toothNumber,
            'procedure': item.procedureName,
            'name': item.procedureName,
            'severity': meta['severity'],
            'priority': meta['priority'] ?? 'Media',
            'duration': meta['duration'] ?? '30 minutos',
            'duration_value': meta['duration_value'] ?? 30,
            'duration_unit': meta['duration_unit'] ?? 'minutos',
            'price': meta['catalog_price'] ?? item.unitPrice,
            'notes': meta['notes'] ?? item.notes,
          });
        }
      }
    }

    // Agregar cualquier otro hallazgo en _itemMetadata
    for (final entry in _itemMetadata.entries) {
      final m = entry.value;
      final fdi = m['tooth_fdi'];
      final cid = m['caries_id']?.toString() ?? entry.key;
      if (fdi != null && !seenFindingIds.contains(cid)) {
        seenFindingIds.add(cid);
        effectiveFindings.add({
          'id': cid,
          'caries_id': cid,
          'tooth_fdi': fdi,
          'associated_fdi': fdi,
          'tooth_number': fdi,
          'procedure': m['procedure'],
          'name': m['procedure'],
          'severity': m['severity'],
          'priority': m['priority'] ?? 'Media',
          'duration': m['duration'] ?? '30 minutos',
          'duration_value': m['duration_value'] ?? 30,
          'duration_unit': m['duration_unit'] ?? 'minutos',
          'price': m['catalog_price'] ?? 0.0,
          'notes': m['notes'],
        });
      }
    }

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O064AddTreatmentConditionScreen(
          patientId: widget.patientId,
          patientName: _effectivePatientName.isNotEmpty ? _effectivePatientName : widget.patientName,
          radiographId: _radiographId ?? widget.radiographId,
          analysisId: _analysisId ?? widget.analysisId,
          availableFindings: effectiveFindings,
          currentPlanItems: _planItems,
          itemMetadata: _itemMetadata,
          treatmentRepository: _treatmentRepo,
          budgetRepository: _budgetRepo,
          radiographAnalysis: _radiographAnalysis ?? widget.radiographAnalysis,
          radiographImageUrl: _radiographImageUrl ?? widget.radiographImageUrl,
          radiographRepository: widget.radiographRepository,
        ),
      ),
    );

    if (result != null && mounted) {
      final id = result['id']?.toString() ?? 'tx_${DateTime.now().millisecondsSinceEpoch}';
      final proc = result['procedure']?.toString() ?? result['name']?.toString() ?? 'Tratamiento Adicional';
      final tooth = (result['tooth_fdi'] as int?) ?? int.tryParse(result['tooth_fdi']?.toString() ?? '');
      final price = (result['price'] as num?)?.toDouble() ?? 0.0;
      final notes = result['notes']?.toString();

      // Evitar duplicar si ya existe
      final existingIdx = _planItems.indexWhere((it) => it.id == id);
      final newItem = BudgetItemModel(
        id: id,
        procedureName: proc,
        toothNumber: tooth,
        unitPrice: price,
        quantity: 1,
        subtotal: price,
        notes: notes,
      );

      if (tooth == null) {
        _itemMetadata[id] = {
          'severity': null,
          'priority': null,
          'duration': '${result['duration_value'] ?? 30} ${result['duration_unit'] ?? 'minutos'}',
          'catalog_price': price,
          'notes': notes,
          'is_general_service': true,
        };
      } else {
        _itemMetadata[id] = {
          'severity': result['severity']?.toString(),
          'priority': result['priority']?.toString() ?? 'Media',
          'duration': '${result['duration_value'] ?? 30} ${result['duration_unit'] ?? 'minutos'}',
          'catalog_price': price,
          'notes': notes,
          'associated_finding_id': result['associated_finding_id'],
        };
      }

      setState(() {
        if (existingIdx >= 0) {
          _planItems[existingIdx] = newItem;
        } else {
          _planItems.add(newItem);
        }
      });

      if (_activeBudget != null) {
        try {
          final activeItems = _planItems.where((it) => !_excludedItemIds.contains(it.id)).toList();
          final updated = await _budgetRepo.updateBudget(
            budgetId: _activeBudget!.id,
            items: activeItems,
            notes: _buildBudgetNotes(),
          );
          setState(() => _activeBudget = updated);
        } catch (e) {
          debugPrint('[O-011] Advertencia al sincronizar presupuesto: $e');
        }
      }
    }
  }

  Future<void> _navigateToPreviewBudget() async {
    final activeItems = _planItems.where((it) => !_excludedItemIds.contains(it.id)).toList();
    if (activeItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Debes tener al menos un procedimiento activo para generar el plan.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Sincronizar cambios en presupuesto DRAFT
    if (_activeBudget != null) {
      try {
        final updated = await _budgetRepo.updateBudget(
          budgetId: _activeBudget!.id,
          radiographId: widget.radiographId ?? _activeBudget!.radiographId,
          analysisId: widget.analysisId ?? _activeBudget!.analysisId,
          items: activeItems,
          notes: _buildBudgetNotes(),
        );
        _activeBudget = updated;
      } catch (e) {
        debugPrint('[O-011] Advertencia sincronizando presupuesto: $e');
      }
    }

    if (mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => O012TreatmentBudgetScreen(
            patientId: widget.patientId,
            patientName: _effectivePatientName.isNotEmpty ? _effectivePatientName : widget.patientName,
            radiographId: _radiographId ?? widget.radiographId,
            analysisId: _analysisId ?? widget.analysisId,
            budgetId: _activeBudget?.id,
            budgetRepository: _budgetRepo,
            treatmentRepository: _treatmentRepo,
            itemMetadata: _itemMetadata,
            radiographAnalysis: _radiographAnalysis ?? widget.radiographAnalysis,
            radiographImageUrl: _radiographImageUrl ?? widget.radiographImageUrl,
            radiographRepository: widget.radiographRepository,
          ),
        ),
      );

      // Al regresar de O-012 (por ejemplo con "Volver a editar precio"), refrescar
      if (mounted) {
        _initPlanData();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = const Color(0xFF0284C7);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('o011_back_btn'),
          icon: Icon(Icons.arrow_back, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Generar Plan de Tratamiento',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
            Text(
              'Basado en Análisis IA',
              style: TextStyle(
                fontSize: 11,
                color: primaryColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!, style: const TextStyle(color: Colors.red)))
              : SafeArea(
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // ===============================================================
                              // B. RESUMEN DEL ANÁLISIS
                              // ===============================================================
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF0C4A6E).withValues(alpha: 0.35) : const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark ? const Color(0xFF0284C7) : const Color(0xFFBAE6FD),
                                    width: 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: primaryColor,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.assignment_turned_in_outlined, color: Colors.white, size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${_activeCount} Procedimiento(s) Activo(s) en Plan Clínico${_excludedItemIds.isNotEmpty ? " (${_excludedItemIds.length} excluido${_excludedItemIds.length > 1 ? 's' : ''})" : ""}',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: isDark ? Colors.white : const Color(0xFF0369A1),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Asignación de costos y procedimientos clínicos basada en las decisiones odontológicas aprobadas.',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0C4A6E),
                                              height: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),

                              // ===============================================================
                              // C. SECCIÓN «HALLAZGOS Y COSTOS»
                              // ===============================================================
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'HALLAZGOS Y COSTOS',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                      color: textMuted,
                                    ),
                                  ),
                                  Text(
                                    '${_activeCount} activos (${_planItems.length} total)',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primaryColor),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              if (_planItems.isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.grey.shade300),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'No hay tratamientos en el plan. Usa el botón inferior para añadir.',
                                      style: TextStyle(color: textMuted, fontSize: 12),
                                    ),
                                  ),
                                )
                              else
                                ..._planItems.map((item) {
                                  final isExcluded = _excludedItemIds.contains(item.id);
                                  final meta = _getMetadataForItem(item);
                                  final rawSev = meta['severity']?.toString();
                                  final String? sev = (rawSev != null && rawSev.trim().isNotEmpty && rawSev != 'null')
                                      ? rawSev.trim()
                                      : null;
                                  final prio = meta['priority']?.toString() ?? 'Media';
                                  final duration = meta['duration']?.toString() ?? '30 min';
                                  final catPrice = (meta['catalog_price'] as num?)?.toDouble() ?? item.unitPrice;
                                  final clinicalNote = (item.notes?.isNotEmpty == true ? item.notes : meta['notes']?.toString())?.trim();

                                  return Container(
                                    key: Key('treatment_card_${item.id}'),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: isExcluded
                                          ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9))
                                          : cardBg,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isExcluded
                                            ? (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1))
                                            : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                                        width: 1.0,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        // Encabezado tarjeta: Procedimiento + Pieza FDI + Badge Excluido
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.procedureName,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold,
                                                  color: isExcluded
                                                      ? (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
                                                      : textDark,
                                                  decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                  decorationColor: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                                  decorationThickness: 1.8,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            if (isExcluded)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                margin: const EdgeInsets.only(right: 6),
                                                decoration: BoxDecoration(
                                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                                  borderRadius: BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                                                    width: 1,
                                                  ),
                                                ),
                                                child: Text(
                                                  'Excluido del plan',
                                                  style: TextStyle(
                                                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 10.5,
                                                  ),
                                                ),
                                              ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: isExcluded
                                                    ? (isDark ? const Color(0xFF334155) : const Color(0xFF94A3B8))
                                                    : (item.toothNumber != null
                                                        ? const Color(0xFF0284C7)
                                                        : const Color(0xFF0D9488)),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                item.toothNumber != null ? 'Pieza ${item.toothNumber}' : 'Servicio General',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11,
                                                  decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                  decorationColor: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),

                                        // Badges de Severidad, Prioridad y Duración
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            if (item.toothNumber != null)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isExcluded
                                                      ? const Color(0xFF64748B).withValues(alpha: 0.12)
                                                      : _getSeverityBgColor(sev),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  (sev != null && sev.isNotEmpty)
                                                      ? 'Severidad: $sev'
                                                      : 'Sin severidad · Por definir',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: isExcluded ? (isDark ? const Color(0xFF64748B) : textMuted) : _getSeverityTextColor(sev),
                                                    decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                    decorationColor: textMuted,
                                                  ),
                                                ),
                                              ),
                                            if (item.toothNumber != null && prio.isNotEmpty)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: isExcluded
                                                      ? const Color(0xFF64748B).withValues(alpha: 0.12)
                                                      : _getPriorityBgColor(prio),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  'Prioridad: $prio',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: isExcluded ? (isDark ? const Color(0xFF64748B) : textMuted) : _getPriorityTextColor(prio),
                                                    decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                    decorationColor: textMuted,
                                                  ),
                                                ),
                                              ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF64748B).withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.schedule, size: 11, color: isExcluded ? textMuted : const Color(0xFF64748B)),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    duration,
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      color: isExcluded ? textMuted : const Color(0xFF64748B),
                                                      decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                      decorationColor: textMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (clinicalNote != null && clinicalNote.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(
                                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                              ),
                                            ),
                                            child: Text(
                                              clinicalNote,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontStyle: FontStyle.italic,
                                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                                                decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                decorationColor: textMuted,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                        const Divider(height: 18),

                                        // Precio Asignado + Referencia Catálogo + Botones de Acción
                                        Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          runSpacing: 8,
                                          children: [
                                            Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'S/ ${item.unitPrice.toStringAsFixed(2)}',
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w800,
                                                    color: isExcluded ? (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)) : const Color(0xFF0284C7),
                                                    decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                    decorationColor: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                                    decorationThickness: 1.8,
                                                  ),
                                                ),
                                                Text(
                                                  'Catálogo: S/ ${catPrice.toStringAsFixed(2)}',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    color: textMuted,
                                                    decoration: isExcluded ? TextDecoration.lineThrough : null,
                                                    decorationColor: textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (isExcluded)
                                              OutlinedButton.icon(
                                                key: Key('p011_restore_item_btn_${item.id}'),
                                                icon: const Icon(Icons.restore, size: 14, color: Color(0xFF16A34A)),
                                                label: const Text(
                                                  'Restaurar',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: Color(0xFF16A34A),
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                                style: OutlinedButton.styleFrom(
                                                  side: const BorderSide(color: Color(0xFF16A34A), width: 1.3),
                                                  backgroundColor: const Color(0xFF16A34A).withValues(alpha: 0.08),
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                ),
                                                onPressed: () => _restoreItem(item.id),
                                              )
                                            else
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  OutlinedButton.icon(
                                                    key: Key('edit_price_btn_${item.id}'),
                                                    icon: const Icon(Icons.edit, size: 14),
                                                    label: const Text('Editar Tratamiento', style: TextStyle(fontSize: 11.5)),
                                                    style: OutlinedButton.styleFrom(
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                      minimumSize: Size.zero,
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                    ),
                                                    onPressed: () => _openEditPriceDialog(item),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  OutlinedButton.icon(
                                                    key: Key('p011_delete_item_btn_${item.id}'),
                                                    icon: const Icon(Icons.delete_outline, size: 14, color: Color(0xFFEF4444)),
                                                    label: const Text(
                                                      'Eliminar',
                                                      style: TextStyle(fontSize: 11.5, color: Color(0xFFEF4444)),
                                                    ),
                                                    style: OutlinedButton.styleFrom(
                                                      side: const BorderSide(color: Color(0xFFEF4444)),
                                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                      minimumSize: Size.zero,
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                    ),
                                                    onPressed: () => _excludeItem(item.id),
                                                  ),
                                                ],
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }),

                              const SizedBox(height: 12),

                              // ===============================================================
                              // D. BOTÓN «AÑADIR TRATAMIENTO ADICIONAL» -> O-064
                              // ===============================================================
                              OutlinedButton.icon(
                                key: const Key('add_additional_treatment_btn'),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('+ Añadir Tratamiento Adicional (O-064)'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  side: BorderSide(color: primaryColor, width: 1.2),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: _navigateToAddTreatmentCondition,
                              ),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),

                      // ===============================================================
                      // E & F. BARRA INFERIOR DE TOTAL Y BOTÓN PREVISUALIZAR -> O-012
                      // ===============================================================
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardBg,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, -3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'TOTAL ESTIMADO',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.5,
                                          color: textMuted,
                                        ),
                                      ),
                                      Text(
                                        '${_activeCount} tratamientos activos (${_excludedItemIds.length} excluidos)',
                                        style: TextStyle(fontSize: 11, color: textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'S/ ${_calculateTotal().toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton.icon(
                                key: const Key('generate_and_preview_plan_btn'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0284C7),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  elevation: 2,
                                ),
                                icon: const Icon(Icons.preview_rounded, size: 20),
                                label: const Text(
                                  'Generar y Previsualizar Plan (O-012)',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                                onPressed: _activeCount == 0
                                    ? () {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text('Debes tener al menos un procedimiento activo para generar el plan.'),
                                            backgroundColor: Color(0xFFDC2626),
                                            behavior: SnackBarBehavior.floating,
                                          ),
                                        );
                                      }
                                    : _navigateToPreviewBudget,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

