import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

import '../../data/budget_repository.dart';

import '../../data/treatment_repository.dart';

import '../../../radiographs/utils/dental_spanish_nomenclature.dart';

import 'o010_catalog_search_screen.dart';
import 'o046_visual_odontogram_screen.dart';
import '../../../radiographs/data/radiograph_repository.dart';

import '../../utils/procedure_duration_formatter.dart';



/// Pantalla Oficial Figma: O-009 · Añadir Tratamiento

/// Permite buscar procedimientos en el catálogo del odontólogo (O-010),

/// seleccionar la pieza dental (selector horizontal de cuadrante y odontograma completo),

/// configurar precio, duración, severidad clínica, prioridad y anotaciones,

/// e integrarse directamente en el presupuesto del paciente.

enum TreatmentFormMode {
  generalCatalog,
  addByFinding,
  editAiFinding,
  editManualTreatment,
}

class O009AddTreatmentScreen extends StatefulWidget {

  final String patientId;

  final String patientName;

  final String? radiographId;

  final String? analysisId;

  final int initialToothFdi;

  final String? initialSeverity;

  final String initialPriority;

  final String? associatedFindingId;

  final TreatmentRepository treatmentRepository;

  final BudgetRepository budgetRepository;
  final Map<String, dynamic>? radiographAnalysis;
  final String? radiographImageUrl;
  final Map<String, Map<String, dynamic>>? reviewedActions;
  final RadiographRepository? radiographRepository;
  final bool isEditMode;
  final String? existingTreatmentId;
  final String? initialProcedureName;
  final String? initialProcedureId;
  final double? initialPrice;
  final int? initialDurationValue;
  final String? initialDurationUnit;
  final String? initialNotes;
  final bool isAiFinding;
  final String? customAppBarTitle;
  final bool allowGeneralService;
  final TreatmentFormMode? formMode;
  final bool isGeneralCatalogOnly;

  const O009AddTreatmentScreen({

    super.key,

    required this.patientId,

    this.patientName = 'Paciente',

    this.radiographId,

    this.analysisId,

    this.initialToothFdi = 22,

    this.initialSeverity,

    this.initialPriority = 'Media',

    this.associatedFindingId,

    required this.treatmentRepository,

    required this.budgetRepository,
    this.radiographAnalysis,
    this.radiographImageUrl,
    this.reviewedActions,
    this.radiographRepository,
    this.isEditMode = false,
    this.existingTreatmentId,
    this.initialProcedureName,
    this.initialProcedureId,
    this.initialPrice,
    this.initialDurationValue,
    this.initialDurationUnit,
    this.initialNotes,
    this.isAiFinding = false,
    this.customAppBarTitle,
    this.allowGeneralService = false,
    this.formMode,
    this.isGeneralCatalogOnly = false,
  });



  @override

  State<O009AddTreatmentScreen> createState() => _O009AddTreatmentScreenState();

}



class _O009AddTreatmentScreenState extends State<O009AddTreatmentScreen> {

  // Datos del procedimiento seleccionado

  String? _selectedProcedureId;

  final TextEditingController _procedureNameController = TextEditingController();

  final TextEditingController _priceController = TextEditingController();

  final TextEditingController _durationController = TextEditingController();

  final TextEditingController _notesController = TextEditingController();



  String _durationUnit = 'minutos';

  late int _selectedFdi;

  String? _selectedSeverity;
  bool _preselectedManualD1Hint = false;

  late String _selectedPriority;

  bool _isGeneralService = false;

  bool _isSaving = false;



  final List<String> _durationUnits = ['minutos', 'horas', 'días', 'semanas', 'meses'];

  final List<String> _severityOptions = ['D1', 'D2', 'D3', 'D4'];

  final List<String> _priorityOptions = ['Baja', 'Media', 'Alta'];



  @override

  void initState() {

    super.initState();

    _selectedFdi = widget.initialToothFdi;
    if (widget.isGeneralCatalogOnly || widget.formMode == TreatmentFormMode.generalCatalog) {
      _isGeneralService = true;
    } else if (widget.allowGeneralService && widget.initialToothFdi <= 0) {
      _isGeneralService = true;
    }
    final initSev = widget.initialSeverity?.trim();
    _selectedSeverity = (initSev != null && initSev.isNotEmpty && initSev != 'null') ? initSev : null;
    if (_selectedSeverity == null && widget.isEditMode && widget.isAiFinding) {
      _selectedSeverity = 'D1';
      _preselectedManualD1Hint = true;
    }
    _selectedPriority = widget.initialPriority;
    if (widget.initialDurationValue != null) {
      _durationController.text = widget.initialDurationValue!.toString();
    } else if (!widget.isAiFinding) {
      _durationController.text = '45';
    } else {
      _durationController.text = '';
    }
    _durationUnit = widget.initialDurationUnit ?? 'minutos';
    _priceController.text = widget.initialPrice != null
        ? widget.initialPrice!.toStringAsFixed(2)
        : '';
    if (widget.initialProcedureName != null && widget.initialProcedureName!.isNotEmpty) {
      _procedureNameController.text = widget.initialProcedureName!;
    }
    _selectedProcedureId = widget.initialProcedureId;
    if (widget.initialNotes != null && widget.initialNotes!.isNotEmpty) {
      _notesController.text = widget.initialNotes!;
    }

  }



  @override

  void dispose() {

    _procedureNameController.dispose();

    _priceController.dispose();

    _durationController.dispose();

    _notesController.dispose();

    super.dispose();

  }



  // Obtener los 8 dientes del cuadrante activo según el FDI seleccionado

  List<int> _getActiveQuadrantTeeth(int fdi) {

    if (fdi >= 11 && fdi <= 18) {

      return [18, 17, 16, 15, 14, 13, 12, 11]; // Cuadrante 1

    } else if (fdi >= 21 && fdi <= 28) {

      return [21, 22, 23, 24, 25, 26, 27, 28]; // Cuadrante 2

    } else if (fdi >= 31 && fdi <= 38) {

      return [31, 32, 33, 34, 35, 36, 37, 38]; // Cuadrante 3

    } else {

      return [48, 47, 46, 45, 44, 43, 42, 41]; // Cuadrante 4

    }

  }



  void _clearForm() {

    setState(() {

      _selectedProcedureId = null;

      _procedureNameController.clear();

      _priceController.clear();

      _durationController.text = '45';

      _durationUnit = 'minutos';

      _notesController.clear();

      _selectedSeverity = null;

      _selectedPriority = 'Media';

    });

  }



  Future<void> _openCatalogSearch() async {

    final selectedProc = await Navigator.push<Map<String, dynamic>>(

      context,

      MaterialPageRoute(

        builder: (ctx) => O010CatalogSearchScreen(

          treatmentRepository: widget.treatmentRepository,

          initialSearch: _procedureNameController.text.trim(),

        ),

      ),

    );



    if (selectedProc != null && mounted) {

      _applySelectedProcedure(selectedProc);

    }

  }



  void _applySelectedProcedure(Map<String, dynamic> proc) {

    setState(() {

      _selectedProcedureId = proc['id']?.toString();

      _procedureNameController.text = proc['name']?.toString() ?? '';



      // Precargar precio del catálogo

      if (proc['price'] != null) {

        final p = (proc['price'] as num).toDouble();

        _priceController.text = p.toStringAsFixed(2);

      }



      // Precargar duración del catálogo

      if (proc['duration_value'] != null) {

        _durationController.text = proc['duration_value'].toString();

        _durationUnit = ProcedureDurationFormatter.normalizeUnit(proc['duration_unit']?.toString());

      } else if (proc['estimated_duration_minutes'] != null) {

        final dur = (proc['estimated_duration_minutes'] as num).toInt();

        if (dur >= 60 && dur % 60 == 0) {

          _durationController.text = (dur ~/ 60).toString();

          _durationUnit = 'horas';

        } else {

          _durationController.text = dur.toString();

          _durationUnit = 'minutos';

        }

      }

    });

  }



  Future<void> _openFullVisualOdontogram() async {
    final selected = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O046VisualOdontogramScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          radiographId: widget.radiographId,
          analysisId: widget.analysisId,
          initialToothFdi: _selectedFdi,
          radiographAnalysis: widget.radiographAnalysis,
          imageUrl: widget.radiographImageUrl,
          reviewedActions: widget.reviewedActions,
          radiographRepository: widget.radiographRepository,
        ),
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        _selectedFdi = selected;
      });
    }
  }

  Future<void> _handleAddToBudget() async {
    final procName = _procedureNameController.text.trim();
    if (procName.isEmpty) {
      if (!widget.isAiFinding) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Por favor, selecciona o introduce un procedimiento.')),
        );
        return;
      }
    }

    double? price;
    if (procName.isNotEmpty) {
      price = double.tryParse(_priceController.text.trim());
      if (price == null || price < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Por favor, introduce un precio válido en Soles.')),
        );
        return;
      }
    }

    final durationVal = int.tryParse(_durationController.text.trim()) ?? (widget.isAiFinding ? null : 45);

    setState(() => _isSaving = true);

    final treatmentId = widget.existingTreatmentId != null
        ? widget.existingTreatmentId!
        : (widget.isAiFinding
            ? (widget.associatedFindingId ?? 'finding_treatment')
            : 'tx_${DateTime.now().millisecondsSinceEpoch}');

    final isGeneral = (widget.isGeneralCatalogOnly || widget.formMode == TreatmentFormMode.generalCatalog) || _isGeneralService;
    String? aiSeverityRef;
    String? expSuggestedRef;
    if (!isGeneral && widget.associatedFindingId != null && widget.radiographAnalysis != null) {
      final cidRef = widget.associatedFindingId!;
      final rawCariesList = widget.radiographAnalysis!['caries_suspicions'];
      if (rawCariesList is List) {
        for (final c in rawCariesList) {
          if (c is Map && c['caries_id']?.toString() == cidRef) {
            final sa = c['severity_assessment'];
            if (sa is Map &&
                sa['classification_enabled'] == true &&
                sa['status']?.toString() == 'PREDICTED' &&
                sa['predicted_severity'] != null) {
              aiSeverityRef = sa['predicted_severity'].toString().trim();
            }
            break;
          }
        }
      }
      final expRoot = widget.radiographAnalysis!['experimental_dual_roi_5ia'];
      if (expRoot is Map && expRoot['lesion_dual_roi_decisions'] is List) {
        for (final d in expRoot['lesion_dual_roi_decisions'] as List) {
          if (d is Map && d['detection_id']?.toString() == cidRef) {
            final sug = d['suggested_severity']?.toString().trim();
            if (sug != null && sug.isNotEmpty && sug != 'null') {
              expSuggestedRef = sug;
            }
            break;
          }
        }
      }
    }
    String? resolvedSeverityStatus;
    if (!isGeneral) {
      if (_selectedSeverity != null && _selectedSeverity!.isNotEmpty) {
        final compareRef = (aiSeverityRef != null && aiSeverityRef.isNotEmpty) ? aiSeverityRef : expSuggestedRef;
        resolvedSeverityStatus = (compareRef != null && _selectedSeverity != compareRef)
            ? 'PROFESSIONAL_CORRECTED'
            : 'PROFESSIONAL_CONFIRMED';
      } else {
        resolvedSeverityStatus = 'UNDETERMINED';
      }
    }
    final treatmentItem = {
      'id': treatmentId,
      'procedure_id': _selectedProcedureId,
      'procedure': procName.isNotEmpty ? procName : null,
      'name': procName.isNotEmpty ? procName : null,
      'tooth_fdi': isGeneral ? null : _selectedFdi,
      'price': price,
      'duration_value': durationVal,
      'duration_unit': procName.isNotEmpty ? _durationUnit : null,
      'severity': isGeneral ? null : _selectedSeverity,
      'severity_status': resolvedSeverityStatus,
      'severity_source': isGeneral
          ? null
          : (_selectedSeverity != null && _selectedSeverity!.isNotEmpty
              ? 'ODONTOLOGO'
              : null),
      'priority': isGeneral ? null : _selectedPriority,
      'associated_finding_id': isGeneral ? null : widget.associatedFindingId,
      'notes': _notesController.text.trim(),
      'patient_id': widget.patientId,
      'analysis_id': widget.analysisId,
      'origin': isGeneral ? 'CATALOG_GENERAL' : (widget.isAiFinding ? 'IA' : 'ODONTOLOGO'),
      'type': isGeneral ? 'SERVICIO_GENERAL' : (widget.isAiFinding ? 'HALLAZGO_IA' : 'TRATAMIENTO_ADICIONAL'),
      'is_manual': !widget.isAiFinding,
      'is_treatment': procName.isNotEmpty,
      'created_at': DateTime.now().toIso8601String(),
    };

    // Integración con el presupuesto del paciente (solo si hay procedimiento seleccionado)
    if (procName.isNotEmpty && price != null) {
      try {
        final budgets = await widget.budgetRepository.getPatientBudgets(widget.patientId);
        final draftBudgets = budgets.where((b) => b.status == 'DRAFT').toList();

        final isGeneral = (widget.isGeneralCatalogOnly || widget.formMode == TreatmentFormMode.generalCatalog) || _isGeneralService;
        final budgetItem = BudgetItemModel(
          id: treatmentId,
          procedureName: procName,
          toothNumber: isGeneral ? null : _selectedFdi,
          unitPrice: price,
          quantity: 1,
          subtotal: price,
          notes: _notesController.text.trim().isNotEmpty
              ? _notesController.text.trim()
              : (isGeneral ? 'Servicio General' : 'Asociado a Pieza $_selectedFdi'),
        );

        if (draftBudgets.isNotEmpty) {
          final activeDraft = draftBudgets.first;
          List<BudgetItemModel> updatedItems;
          final existingIdx = activeDraft.items.indexWhere((it) => it.id == treatmentId);
          if (existingIdx >= 0) {
            updatedItems = List<BudgetItemModel>.from(activeDraft.items);
            updatedItems[existingIdx] = budgetItem;
          } else {
            updatedItems = [...activeDraft.items, budgetItem];
          }
          await widget.budgetRepository.updateBudget(
            budgetId: activeDraft.id,
            items: updatedItems,
          );
        } else {
          await widget.budgetRepository.createBudget(
            patientId: widget.patientId,
            title: 'Presupuesto Integral',
            items: [budgetItem],
          );
        }
      } catch (e) {
        debugPrint('[O-009] Advertencia al sincronizar presupuesto local: $e');
      }
    }

    if (mounted) {
      setState(() => _isSaving = false);
      Navigator.of(context).pop(treatmentItem);
    }
  }



  @override

  Widget build(BuildContext context) {

    final isDark = AppColors.isDark(context);

    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    final primaryColor = const Color(0xFF0284C7);

    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);

    final sectionLabelColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);



    final quadrantTeeth = _getActiveQuadrantTeeth(_selectedFdi);

    final isGeneralMode = widget.isGeneralCatalogOnly || widget.formMode == TreatmentFormMode.generalCatalog;
    final isProcSelected = _procedureNameController.text.trim().isNotEmpty;

    final isFormValid = widget.isAiFinding
        ? (!isProcSelected || double.tryParse(_priceController.text.trim()) != null)
        : (isProcSelected && double.tryParse(_priceController.text.trim()) != null);



    return Scaffold(

      backgroundColor: bgColor,

      appBar: AppBar(

        backgroundColor: cardColor,

        elevation: 0,

        leading: IconButton(

          key: const Key('o009_back_btn'),

          icon: Icon(Icons.arrow_back, color: textDark),

          onPressed: () => Navigator.of(context).pop(),

        ),

        title: Text(
          widget.customAppBarTitle ??
              ((widget.isGeneralCatalogOnly || widget.formMode == TreatmentFormMode.generalCatalog)
                  ? 'Añadir desde Catálogo'
                  : (widget.isAiFinding
                      ? 'Editar Hallazgo y Tratamiento'
                      : (widget.isEditMode ? 'Editar Tratamiento' : 'Añadir Tratamiento'))),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        actions: [

          IconButton(

            key: const Key('o009_clear_btn'),

            icon: const Icon(Icons.delete_outline, color: Colors.grey),

            tooltip: 'Limpiar campos',

            onPressed: _clearForm,

          ),

        ],

      ),

      body: SingleChildScrollView(

        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),

        child: Column(

          crossAxisAlignment: CrossAxisAlignment.start,

          children: [

            // ===============================================================

            // B. BUSCAR EN CATÁLOGO

            // ===============================================================

            Text(

              'BUSCAR EN CATÁLOGO',

              style: TextStyle(

                fontSize: 11,

                fontWeight: FontWeight.w800,

                color: sectionLabelColor,

                letterSpacing: 0.5,

              ),

            ),

            const SizedBox(height: 8),

            InkWell(

              key: const Key('o009_search_catalog_field'),

              borderRadius: BorderRadius.circular(12),

              onTap: _openCatalogSearch,

              child: Container(

                width: double.infinity,

                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),

                decoration: BoxDecoration(

                  color: cardColor,

                  borderRadius: BorderRadius.circular(12),

                  border: Border.all(

                    color: isProcSelected

                        ? primaryColor

                        : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),

                    width: isProcSelected ? 1.5 : 1.0,

                  ),

                  boxShadow: [

                    BoxShadow(

                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),

                      blurRadius: 4,

                      offset: const Offset(0, 1),

                    ),

                  ],

                ),

                child: Row(

                  children: [

                    Icon(

                      Icons.search,

                      color: isProcSelected ? primaryColor : Colors.grey,

                      size: 20,

                    ),

                    const SizedBox(width: 12),

                    Expanded(

                      child: Text(

                        isProcSelected

                            ? _procedureNameController.text

                            : 'Ej. Extracción, Blanqueamiento...',

                        style: TextStyle(

                          fontSize: 14,

                          fontWeight: isProcSelected ? FontWeight.bold : FontWeight.normal,

                          color: isProcSelected

                              ? textDark

                              : (isDark ? Colors.white38 : Colors.grey.shade500),

                        ),

                      ),

                    ),

                    Icon(Icons.chevron_right, color: Colors.grey.shade400, size: 20),

                  ],

                ),

              ),

            ),



            const SizedBox(height: 20),



            if (!isGeneralMode) ...[
// ===============================================================

            // C. PIEZAS DENTALES

            // ===============================================================

            Wrap(alignment: WrapAlignment.spaceBetween,

              children: [

                Text(

                  'PIEZAS DENTALES',

                  style: TextStyle(

                    fontSize: 11,

                    fontWeight: FontWeight.w800,

                    color: sectionLabelColor,

                    letterSpacing: 0.5,

                  ),

                ),

                TextButton(

                  key: const Key('open_full_odontogram_btn'),

                  onPressed: _openFullVisualOdontogram,

                  style: TextButton.styleFrom(

                    padding: EdgeInsets.zero,

                    minimumSize: Size.zero,

                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,

                  ),

                  child: Text(

                    'Ver Odontograma Completo',

                    style: TextStyle(

                      fontSize: 12,

                      fontWeight: FontWeight.w700,

                      color: primaryColor,

                    ),

                  ),

                ),

              ],

            ),

            if (widget.allowGeneralService) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const Key('general_service_chip'),
                    label: const Text('Servicio General (Sin pieza)'),
                    selected: _isGeneralService,
                    onSelected: (val) {
                      setState(() => _isGeneralService = val);
                    },
                  ),
                  ChoiceChip(
                    key: const Key('specific_fdi_chip'),
                    label: const Text('Asociar a Pieza FDI'),
                    selected: !_isGeneralService,
                    onSelected: (val) {
                      setState(() => _isGeneralService = !val);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (_isGeneralService)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(top: 4, bottom: 4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: primaryColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Procedimiento general aplicado a toda la boca o consulta clínica sin pieza específica.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
            const SizedBox(height: 6),

            Text(

              'Pieza $_selectedFdi · ${DentalSpanishNomenclature.getToothName(_selectedFdi)}',

              style: TextStyle(

                fontSize: 13,

                fontWeight: FontWeight.bold,

                color: textDark,

              ),

            ),

            const SizedBox(height: 10),



            // Selector horizontal de 8 piezas FDI del cuadrante activo

            SingleChildScrollView(

              scrollDirection: Axis.horizontal,

              child: Row(

                children: quadrantTeeth.map((tooth) {

                  final isSelected = tooth == _selectedFdi;

                  return Padding(

                    padding: const EdgeInsets.only(right: 8),

                    child: InkWell(

                      key: Key('fdi_chip_$tooth'),

                      borderRadius: BorderRadius.circular(10),

                      onTap: () => setState(() => _selectedFdi = tooth),

                      child: AnimatedContainer(

                        duration: const Duration(milliseconds: 150),

                        width: 44,

                        height: 44,

                        alignment: Alignment.center,

                        decoration: BoxDecoration(

                          color: isSelected

                              ? primaryColor

                              : (isDark ? const Color(0xFF1E293B) : Colors.white),

                          borderRadius: BorderRadius.circular(10),

                          border: Border.all(

                            color: isSelected

                                ? primaryColor

                                : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),

                            width: isSelected ? 1.8 : 1.0,

                          ),

                          boxShadow: [

                            if (isSelected)

                              BoxShadow(

                                color: primaryColor.withValues(alpha: 0.25),

                                blurRadius: 6,

                                offset: const Offset(0, 2),

                              ),

                          ],

                        ),

                        child: Text(

                          '$tooth',

                          style: TextStyle(

                            fontSize: 14,

                            fontWeight: FontWeight.w800,

                            color: isSelected ? Colors.white : textDark,

                          ),

                        ),

                      ),

                    ),

                  );

                }).toList(),

              ),

            ),
            ],



            const SizedBox(height: 20),



            ],
            const SizedBox(height: 20),
            // ===============================================================

            // D. PRECIO ASIGNADO & E. DURACIÓN DEL TRATAMIENTO (2 COLUMNAS)

            // ===============================================================

            Row(

              crossAxisAlignment: CrossAxisAlignment.start,

              children: [

                // Columna 1: Precio Asignado

                Expanded(

                  child: Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Text(

                        'PRECIO ASIGNADO (S/)',

                        style: TextStyle(

                          fontSize: 11,

                          fontWeight: FontWeight.w800,

                          color: sectionLabelColor,

                          letterSpacing: 0.5,

                        ),

                      ),

                      const SizedBox(height: 8),

                      Container(

                        decoration: BoxDecoration(

                          color: cardColor,

                          borderRadius: BorderRadius.circular(12),

                          border: Border.all(

                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),

                          ),

                        ),

                        child: TextField(

                          key: const Key('o009_price_input'),

                          controller: _priceController,

                          keyboardType: const TextInputType.numberWithOptions(decimal: true),

                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textDark),

                          decoration: InputDecoration(

                            prefixText: 'S/ ',

                            prefixStyle: TextStyle(

                              fontSize: 15,

                              fontWeight: FontWeight.bold,

                              color: primaryColor,

                            ),

                            hintText: '0.00',

                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

                            border: InputBorder.none,

                          ),

                          onChanged: (_) => setState(() {}),

                        ),

                      ),

                    ],

                  ),

                ),

                const SizedBox(width: 14),



                // Columna 2: Duración del Tratamiento

                Expanded(

                  child: Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Text(

                        'DURACIÓN DE TRATAMIENTO',

                        style: TextStyle(

                          fontSize: 11,

                          fontWeight: FontWeight.w800,

                          color: sectionLabelColor,

                          letterSpacing: 0.5,

                        ),

                      ),

                      const SizedBox(height: 8),

                      Container(

                        padding: const EdgeInsets.symmetric(horizontal: 10),

                        decoration: BoxDecoration(

                          color: cardColor,

                          borderRadius: BorderRadius.circular(12),

                          border: Border.all(

                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),

                          ),

                        ),

                        child: Row(

                          children: [

                            SizedBox(

                              width: 44,

                              child: TextField(

                                key: const Key('o009_duration_input'),

                                controller: _durationController,

                                keyboardType: TextInputType.number,

                                style: TextStyle(

                                  fontSize: 14,

                                  fontWeight: FontWeight.bold,

                                  color: textDark,

                                ),

                                decoration: const InputDecoration(

                                  hintText: '45',

                                  contentPadding: EdgeInsets.symmetric(vertical: 12),

                                  border: InputBorder.none,

                                ),

                              ),

                            ),

                            const SizedBox(width: 6),

                            Expanded(

                              child: DropdownButtonHideUnderline(

                                child: DropdownButton<String>(

                                  key: const Key('o009_duration_unit_dropdown'),

                                  isExpanded: true,

                                  value: _durationUnit,

                                  icon: const Icon(Icons.arrow_drop_down, size: 20),

                                  style: TextStyle(fontSize: 12, color: textDark),

                                  items: _durationUnits.map((u) {

                                    return DropdownMenuItem(value: u, child: Text(u));

                                  }).toList(),

                                  onChanged: (val) {

                                    if (val != null) setState(() => _durationUnit = val);

                                  },

                                ),

                              ),

                            ),

                          ],

                        ),

                      ),

                    ],

                  ),

                ),

              ],

            ),



            const SizedBox(height: 20),



            if (!isGeneralMode) ...[
// ===============================================================

            // F. SEVERIDAD CLÍNICA & G. ESTADO PRIORIDAD (2 COLUMNAS)

            // ===============================================================

            Row(

              crossAxisAlignment: CrossAxisAlignment.start,

              children: [

                // Columna 1: Severidad Clínica

                Expanded(

                  child: Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Text(

                        'SEVERIDAD CLÍNICA',

                        style: TextStyle(

                          fontSize: 11,

                          fontWeight: FontWeight.w800,

                          color: sectionLabelColor,

                          letterSpacing: 0.5,

                        ),

                      ),

                      const SizedBox(height: 8),

                      Row(

                        children: _severityOptions.map((sev) {

                          final isSelected = _selectedSeverity == sev;

                          Color sevColor;

                          Color sevBorder;

                          switch (sev) {

                            case 'D1':

                              sevColor = const Color(0xFF16A34A); // verde #16A34A

                              sevBorder = const Color(0xFF15803D);

                              break;

                            case 'D2':

                              sevColor = const Color(0xFFCA8A04); // amarillo oscuro #CA8A04

                              sevBorder = const Color(0xFFA16207);

                              break;

                            case 'D3':

                              sevColor = const Color(0xFFEA580C); // naranja oscuro #EA580C

                              sevBorder = const Color(0xFFC2410C);

                              break;

                            case 'D4':

                            default:

                              sevColor = const Color(0xFFDC2626); // rojo #DC2626

                              sevBorder = const Color(0xFFB91C1C);

                              break;

                          }



                          return Expanded(

                            child: Padding(

                              padding: const EdgeInsets.only(right: 4),

                              child: InkWell(

                                key: Key('o009_sev_$sev'),

                                borderRadius: BorderRadius.circular(8),

                                onTap: () => setState(() {
                                  _selectedSeverity = (_selectedSeverity == sev) ? null : sev;
                                  _preselectedManualD1Hint = false;
                                }),

                                child: AnimatedContainer(

                                  duration: const Duration(milliseconds: 180),

                                  height: 38,

                                  alignment: Alignment.center,

                                  decoration: BoxDecoration(

                                    color: isSelected

                                        ? sevColor

                                        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),

                                    borderRadius: BorderRadius.circular(8),

                                    border: Border.all(

                                      color: isSelected

                                          ? sevBorder

                                          : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),

                                      width: isSelected ? 1.5 : 1.0,

                                    ),

                                    boxShadow: isSelected

                                        ? [

                                            BoxShadow(

                                              color: sevColor.withValues(alpha: 0.3),

                                              blurRadius: 4,

                                              offset: const Offset(0, 2),

                                            ),

                                          ]

                                        : null,

                                  ),

                                  child: Text(

                                    sev,

                                    style: TextStyle(

                                      fontSize: 12.5,

                                      fontWeight: FontWeight.bold,

                                      color: isSelected ? Colors.white : textDark,

                                    ),

                                  ),

                                ),

                              ),

                            ),

                          );

                        }).toList(),

                      ),
                      if (_preselectedManualD1Hint && _selectedSeverity == 'D1') ...[
                        const SizedBox(height: 6),
                        Text(
                          'Opción inicial manual D1 (sin predicción IA; no se guarda ni confirma hasta pulsar Guardar).',
                          key: const Key('o009_manual_d1_hint'),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],

                    ],

                  ),

                ),

                const SizedBox(width: 14),



                // Columna 2: Estado Prioridad

                Expanded(

                  child: Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Text(

                        'ESTADO PRIORIDAD',

                        style: TextStyle(

                          fontSize: 11,

                          fontWeight: FontWeight.w800,

                          color: sectionLabelColor,

                          letterSpacing: 0.5,

                        ),

                      ),

                      const SizedBox(height: 8),

                      Row(

                        children: _priorityOptions.map((prio) {

                          final isSelected = _selectedPriority == prio;

                          Color prioColor;

                          Color prioBorder;

                          switch (prio) {

                            case 'Alta':

                              prioColor = const Color(0xFFDC2626); // rojo #DC2626

                              prioBorder = const Color(0xFFB91C1C);

                              break;

                            case 'Media':

                              prioColor = const Color(0xFFF97316); // naranja #F97316

                              prioBorder = const Color(0xFFEA580C);

                              break;

                            case 'Baja':

                            default:

                              prioColor = const Color(0xFF16A34A); // verde #16A34A

                              prioBorder = const Color(0xFF15803D);

                              break;

                          }



                          return Expanded(

                            child: Padding(

                              padding: const EdgeInsets.only(right: 4),

                              child: InkWell(

                                key: Key('o009_prio_$prio'),

                                borderRadius: BorderRadius.circular(8),

                                onTap: () => setState(() => _selectedPriority = prio),

                                child: AnimatedContainer(

                                  duration: const Duration(milliseconds: 180),

                                  height: 38,

                                  alignment: Alignment.center,

                                  decoration: BoxDecoration(

                                    color: isSelected

                                        ? prioColor

                                        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),

                                    borderRadius: BorderRadius.circular(8),

                                    border: Border.all(

                                      color: isSelected

                                          ? prioBorder

                                          : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),

                                      width: isSelected ? 1.5 : 1.0,

                                    ),

                                    boxShadow: isSelected

                                        ? [

                                            BoxShadow(

                                              color: prioColor.withValues(alpha: 0.3),

                                              blurRadius: 4,

                                              offset: const Offset(0, 2),

                                            ),

                                          ]

                                        : null,

                                  ),

                                  child: Text(

                                    prio,

                                    style: TextStyle(

                                      fontSize: 11.5,

                                      fontWeight: FontWeight.bold,

                                      color: isSelected ? Colors.white : textDark,

                                    ),

                                  ),

                                ),

                              ),

                            ),

                          );

                        }).toList(),

                      ),

                    ],

                  ),

                ),

              ],

            ),



            const SizedBox(height: 20),



            ],
            const SizedBox(height: 20),
            // ===============================================================

            // H. ANOTACIÓN CLÍNICA

            // ===============================================================

            Text(

              'ANOTACIÓN CLÍNICA',

              style: TextStyle(

                fontSize: 11,

                fontWeight: FontWeight.w800,

                color: sectionLabelColor,

                letterSpacing: 0.5,

              ),

            ),

            const SizedBox(height: 8),

            Container(

              decoration: BoxDecoration(

                color: cardColor,

                borderRadius: BorderRadius.circular(12),

                border: Border.all(

                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),

                ),

              ),

              child: TextField(

                key: const Key('o009_notes_input'),

                controller: _notesController,

                maxLines: 3,

                style: TextStyle(fontSize: 13, color: textDark),

                decoration: InputDecoration(

                  hintText: 'Añadir indicaciones para el procedimiento...',

                  hintStyle: TextStyle(

                    fontSize: 13,

                    color: isDark ? Colors.white38 : Colors.grey.shade500,

                  ),

                  contentPadding: const EdgeInsets.all(12),

                  border: InputBorder.none,

                ),

              ),

            ),



            const SizedBox(height: 32),



            // ===============================================================

            // I. BOTONES: AÑADIR AL PRESUPUESTO & CANCELAR

            // ===============================================================

            SizedBox(

              width: double.infinity,

              height: 48,

              child: ElevatedButton(

                key: const Key('add_to_budget_btn'),

                onPressed: isFormValid && !_isSaving ? _handleAddToBudget : null,

                style: ElevatedButton.styleFrom(

                  backgroundColor: primaryColor,

                  foregroundColor: Colors.white,

                  disabledBackgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),

                  disabledForegroundColor: Colors.grey,

                  shape: RoundedRectangleBorder(

                    borderRadius: BorderRadius.circular(12),

                  ),

                  elevation: 2,

                ),

                child: _isSaving

                    ? const SizedBox(

                        width: 20,

                        height: 20,

                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),

                      )

                    : Text(
                        widget.isEditMode ? 'Guardar Cambios' : '+ Añadir al Presupuesto',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),

              ),

            ),



            const SizedBox(height: 12),



            SizedBox(

              width: double.infinity,

              height: 46,

              child: OutlinedButton(

                key: const Key('cancel_treatment_btn'),

                onPressed: () => Navigator.of(context).pop(null),

                style: OutlinedButton.styleFrom(

                  foregroundColor: isDark ? Colors.white70 : const Color(0xFF64748B),

                  side: BorderSide(

                    color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),

                  ),

                  shape: RoundedRectangleBorder(

                    borderRadius: BorderRadius.circular(12),

                  ),

                ),

                child: const Text(

                  'Cancelar',

                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),

                ),

              ),

            ),



            const SizedBox(height: 24),

          ],

        ),

      ),

    );

  }

}
