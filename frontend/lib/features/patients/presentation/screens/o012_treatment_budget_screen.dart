import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../data/budget_repository.dart';
import '../../data/treatment_repository.dart';
import '../../utils/procedure_duration_formatter.dart';
import '../../../communications/data/communication_repository.dart';
import '../../../communications/presentation/o070_patient_chat_screen.dart';
import 'o072_clinical_report_screen.dart';

/// Pantalla Oficial Figma: O-012 · Presupuesto de Tratamiento (nodo 1984:59365)
/// Muestra el desglose formal de costos, detalles del paciente,
/// total consolidado, y permite enviar el presupuesto al chat del paciente (O-013),
/// descargar el reporte clínico PDF (O-072) o volver a editar precios (O-011).
class O012TreatmentBudgetScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? radiographId;
  final String? analysisId;
  final String? budgetId;
  final BudgetRepository? budgetRepository;
  final TreatmentRepository? treatmentRepository;
  final CommunicationRepository? communicationRepository;
  final Map<String, Map<String, dynamic>> itemMetadata;
  final Map<String, dynamic>? radiographAnalysis;
  final String? radiographImageUrl;
  final dynamic radiographRepository;

  const O012TreatmentBudgetScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.radiographId,
    this.analysisId,
    this.budgetId,
    this.budgetRepository,
    this.treatmentRepository,
    this.communicationRepository,
    this.itemMetadata = const {},
    this.radiographAnalysis,
    this.radiographImageUrl,
    this.radiographRepository,
  });

  @override
  State<O012TreatmentBudgetScreen> createState() => _O012TreatmentBudgetScreenState();
}

class _O012TreatmentBudgetScreenState extends State<O012TreatmentBudgetScreen> {
  late final BudgetRepository _budgetRepo;
  late final CommunicationRepository _commRepo;

  bool _isLoading = true;
  bool _isSending = false;
  String? _errorMessage;
  TreatmentBudgetModel? _budget;

  int? _treatmentDurationValue;
  String? _treatmentDurationUnit;
  late final TextEditingController _durationValController;
  final FocusNode _durationFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _durationSectionKey = GlobalKey();

  String? _amountErrorText;
  String? _unitErrorText;

  @override
  void initState() {
    super.initState();
    _durationValController = TextEditingController();
    _budgetRepo = widget.budgetRepository ??
        BudgetRepository(
          dio: Dio(),
          secureStorage: const FlutterSecureStorage(),
        );
    _commRepo = widget.communicationRepository ?? CommunicationRepository();
    _loadBudget();
  }

  @override
  void dispose() {
    _durationValController.dispose();
    _durationFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadBudget() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.budgetId != null && widget.budgetId!.isNotEmpty) {
        final b = await _budgetRepo.getBudgetById(widget.budgetId!);
        if (mounted) {
          final hasVal = b.treatmentDurationValue != null && b.treatmentDurationValue! > 0;
          final rawUnit = b.treatmentDurationUnit?.trim();
          final hasUnit = rawUnit != null &&
              rawUnit.isNotEmpty &&
              ProcedureDurationFormatter.units.contains(ProcedureDurationFormatter.normalizeUnit(rawUnit));
          setState(() {
            _budget = b;
            _treatmentDurationValue = hasVal ? b.treatmentDurationValue : null;
            _treatmentDurationUnit = hasUnit ? ProcedureDurationFormatter.normalizeUnit(rawUnit) : null;
            _durationValController.text = hasVal ? b.treatmentDurationValue.toString() : '';
            _amountErrorText = null;
            _unitErrorText = null;
            _isLoading = false;
          });
          return;
        }
      }

      // Si no viene budgetId explícito, buscar presupuestos del paciente
      final list = await _budgetRepo.getPatientBudgets(widget.patientId);
      final draft = list.firstWhere(
        (b) => b.status == 'DRAFT',
        orElse: () => list.isNotEmpty
            ? list.first
            : TreatmentBudgetModel(
                id: 'bud-draft-001',
                clinicId: 'clinic-1',
                patientId: widget.patientId,
                title: 'Presupuesto Integral · ${widget.patientName}',
                version: 1,
                subtotal: 0.0,
                totalAmount: 0.0,
                currency: 'PEN',
                status: 'DRAFT',
                createdAt: DateTime.now().toIso8601String(),
                updatedAt: DateTime.now().toIso8601String(),
              ),
      );

      if (mounted) {
        final hasVal = draft.treatmentDurationValue != null && draft.treatmentDurationValue! > 0;
        final rawUnit = draft.treatmentDurationUnit?.trim();
        final hasUnit = rawUnit != null &&
            rawUnit.isNotEmpty &&
            ProcedureDurationFormatter.units.contains(ProcedureDurationFormatter.normalizeUnit(rawUnit));
        setState(() {
          _budget = draft;
          _treatmentDurationValue = hasVal ? draft.treatmentDurationValue : null;
          _treatmentDurationUnit = hasUnit ? ProcedureDurationFormatter.normalizeUnit(rawUnit) : null;
          _durationValController.text = hasVal ? draft.treatmentDurationValue.toString() : '';
          _amountErrorText = null;
          _unitErrorText = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error cargando presupuesto: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updateDuration(int? val, String? unit) async {
    setState(() {
      _treatmentDurationValue = val;
      _treatmentDurationUnit = unit;
    });

    if (_budget != null && _budget!.status == 'DRAFT') {
      try {
        final updated = await _budgetRepo.updateBudget(
          budgetId: _budget!.id,
          treatmentDurationValue: val,
          treatmentDurationUnit: unit,
          clearDuration: val == null || val <= 0,
        );
        if (mounted) {
          setState(() => _budget = updated);
        }
      } catch (e) {
        debugPrint('[O-012] Error persistiendo duración total: $e');
      }
    }
  }

  Future<void> _onSendBudgetToPatient() async {
    if (_budget == null || _isSending) return;

    // 1. Leer y validar los valores ACTUALES del formulario
    final rawText = _durationValController.text.trim();
    final rawUnit = _treatmentDurationUnit?.trim();
    final parsedVal = int.tryParse(rawText);

    final bool isAmountValid = rawText.isNotEmpty && parsedVal != null && parsedVal > 0;
    final bool isUnitValid = rawUnit != null &&
        rawUnit.isNotEmpty &&
        ProcedureDurationFormatter.units.contains(ProcedureDurationFormatter.normalizeUnit(rawUnit));

    // Si falta alguno de los dos datos obligatorios: BLOQUEAR ENVÍO
    if (!isAmountValid || !isUnitValid) {
      setState(() {
        _amountErrorText = !isAmountValid
            ? (rawText.isEmpty ? 'Ingresa la cantidad' : 'Debe ser mayor a 0')
            : null;
        _unitErrorText = !isUnitValid ? 'Selecciona una unidad' : null;
      });

      // Desplazar la vista hasta la sección de Duración del Tratamiento
      if (_durationSectionKey.currentContext != null) {
        Scrollable.ensureVisible(
          _durationSectionKey.currentContext!,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      }

      // Colocar foco en el campo cantidad cuando esté vacío
      if (!isAmountValid) {
        _durationFocusNode.requestFocus();
      }

      // Mostrar advertencia explícita en español según especificación
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('duration_validation_dialog'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: const [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 26),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No se puede enviar el presupuesto',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'Debes ingresar la duración total estimada del tratamiento y seleccionar su unidad antes de enviarlo al paciente.',
            style: TextStyle(
              fontSize: 13.5,
              color: Color(0xFF334155),
              height: 1.4,
            ),
          ),
          actions: [
            ElevatedButton(
              key: const Key('duration_validation_dialog_ok_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );

      return; // DETENER OPERACIÓN. NUNCA ENVIAR SIN DURACIÓN VÁLIDA.
    }

    setState(() {
      _amountErrorText = null;
      _unitErrorText = null;
      _isSending = true;
    });

    try {
      // 1. Confirmar que el presupuesto corresponde al paciente actual
      if (_budget!.patientId != widget.patientId) {
        throw Exception('El presupuesto no corresponde al paciente actual (${widget.patientName}).');
      }

      // 2. Comprobar que existe un presupuesto válido con ítems
      if (_budget!.items.isEmpty) {
        throw Exception('El presupuesto no contiene tratamientos para enviar.');
      }

      final normalizedUnit = ProcedureDurationFormatter.normalizeUnit(rawUnit);

      // 3. Persistir duración total estimada en el borrador antes de su emisión formal
      final savedBudget = await _budgetRepo.updateBudget(
        budgetId: _budget!.id,
        radiographId: widget.radiographId ?? _budget!.radiographId,
        analysisId: widget.analysisId ?? _budget!.analysisId,
        treatmentDurationValue: parsedVal,
        treatmentDurationUnit: normalizedUnit,
        clearDuration: false,
      );

      // 4. Comprobar que el presupuesto a enviar contiene exactamente esa cantidad y unidad
      if (savedBudget.treatmentDurationValue != parsedVal ||
          savedBudget.treatmentDurationUnit?.toLowerCase().trim() != normalizedUnit.toLowerCase().trim()) {
        throw Exception('Error de confirmación de la duración total antes del envío.');
      }

      // 5. Actualizar estado del presupuesto en el backend a SENT
      final updatedBudget = await _budgetRepo.sendBudget(savedBudget.id);

      // 6. Mapear cada procedimiento con sus metadatos reales e inmutables
      final itemsData = updatedBudget.items.map((item) {
        final meta = _getMetadataForItem(item);
        final sev = meta['severity']?.toString();
        final prio = meta['priority']?.toString();
        final duration = meta['duration']?.toString() ?? '30 minutos';
        final isGeneral = item.toothNumber == null || meta['is_general_service'] == true;

        return {
          'id': item.id,
          'treatment_id': item.treatmentId,
          'procedure_name': item.procedureName,
          'tooth_number': isGeneral ? null : item.toothNumber,
          'tooth_fdi': isGeneral ? null : item.toothNumber,
          'severity': isGeneral ? null : sev,
          'priority': isGeneral ? null : prio,
          'duration': duration,
          'unit_price': item.unitPrice,
          'quantity': item.quantity,
          'subtotal': item.subtotal,
          'notes': item.notes ?? meta['notes']?.toString(),
          'is_general_service': isGeneral,
        };
      }).toList();

      final effectiveDurationVal = updatedBudget.treatmentDurationValue ?? parsedVal;
      final effectiveDurationUnit = updatedBudget.treatmentDurationUnit ?? normalizedUnit;
      final formattedTotalDuration = ProcedureDurationFormatter.format(effectiveDurationVal, effectiveDurationUnit);

      final budgetMetadata = {
        'type': 'TREATMENT_BUDGET',
        'budget_id': updatedBudget.id,
        'plan_id': updatedBudget.planId,
        'parent_budget_id': updatedBudget.parentBudgetId,
        'radiograph_id': updatedBudget.radiographId ?? widget.radiographId,
        'analysis_id': updatedBudget.analysisId ?? widget.analysisId,
        'is_current': updatedBudget.isCurrent,
        'title': updatedBudget.title,
        'version': updatedBudget.version,
        'patient_id': widget.patientId,
        'patient_name': widget.patientName,
        'status': updatedBudget.status,
        'currency': updatedBudget.currency,
        'total_amount': updatedBudget.totalAmount,
        'subtotal': updatedBudget.subtotal,
        'treatment_duration_value': effectiveDurationVal,
        'treatment_duration_unit': effectiveDurationUnit,
        'treatment_duration_formatted': formattedTotalDuration,
        'sent_at': updatedBudget.sentAt ?? DateTime.now().toIso8601String(),
        'items_count': updatedBudget.items.length,
        'items': itemsData,
      };

      // 7. Enviar mensaje formal estructurado al chat del paciente vía CommunicationRepository
      await _commRepo.sendMessage(
        widget.patientId,
        content: 'Presupuesto Final (v${updatedBudget.version}) · S/ ${updatedBudget.totalAmount.toStringAsFixed(2)}',
        messageType: 'TREATMENT_BUDGET',
        metadata: budgetMetadata,
      );

      if (mounted) {
        setState(() {
          _budget = updatedBudget;
          _isSending = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✓ Presupuesto enviado exitosamente al paciente ${widget.patientName}',
            ),
            backgroundColor: const Color(0xFF16A34A),
            duration: const Duration(seconds: 3),
          ),
        );

        // 8. Navegar al chat del paciente (O-013) con retorno asegurado a Dashboard al presionar Atrás
        final isUpdate = updatedBudget.version > 1;
        final prevVersion = updatedBudget.version - 1;

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (ctx) => O070PatientChatScreen(
              patientId: widget.patientId,
              patientName: widget.patientName,
              repository: _commRepo,
              returnToDashboardOnBack: true,
              showBudgetUpdatedModal: isUpdate,
              previousBudgetVersion: prevVersion,
              newBudgetVersion: updatedBudget.version,
              newBudgetTotal: updatedBudget.totalAmount,
            ),
          ),
          (route) => route.isFirst,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al enviar presupuesto: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  void _onDownloadPdf() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => O072ClinicalReportScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          radiographId: widget.radiographId,
          analysisId: widget.analysisId,
          budgetId: _budget?.id,
          budgetRepository: _budgetRepo,
          treatmentRepository: widget.treatmentRepository,
          communicationRepository: _commRepo,
          itemMetadata: widget.itemMetadata,
        ),
      ),
    );
  }

  Color _getSeverityColor(String? severity) {
    switch (severity?.toUpperCase()) {
      case 'D4':
        return const Color(0xFFDC2626);
      case 'D3':
        return const Color(0xFFEA580C);
      case 'D2':
        return const Color(0xFFD97706);
      case 'D1':
        return const Color(0xFF2563EB);
      default:
        return const Color(0xFF64748B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDraft = _budget?.status == 'DRAFT';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        leading: IconButton(
          key: const Key('o012_back_btn'),
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Presupuesto de Tratamiento',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        centerTitle: false,
        actions: [
          if (_budget != null)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDraft ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDraft ? const Color(0xFFF59E0B) : const Color(0xFF16A34A),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    isDraft ? 'BORRADOR (v${_budget!.version})' : 'ENVIADO (v${_budget!.version})',
                    style: TextStyle(
                      color: isDraft ? const Color(0xFFB45309) : const Color(0xFF15803D),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                key: Key('loading_indicator'),
                color: Color(0xFF0284C7),
              ),
            )
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(_errorMessage!),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadBudget,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                )
              : _buildContent(),
      bottomNavigationBar: _budget == null || _isLoading
          ? null
          : _buildBottomActions(),
    );
  }

  Widget _buildContent() {
    final b = _budget!;

    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // SECCIÓN A: DETALLES DEL PACIENTE
          _buildPatientDetailsCard(b),
          const SizedBox(height: 16),

          // SECCIÓN B: DESGLOSE DE COSTOS
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'DESGLOSE DE COSTOS',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Color(0xFF475569),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${b.items.length} ${b.items.length == 1 ? 'ítem' : 'ítems'}',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (b.items.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Text(
                'No hay procedimientos en este presupuesto.',
                style: TextStyle(color: Colors.grey),
              ),
            )
          else
            ...b.items.map((item) => _buildBudgetItemCard(item)),

          const SizedBox(height: 16),

          // SECCIÓN: DURACIÓN DEL TRATAMIENTO
          _buildDurationSection(b),

          const SizedBox(height: 16),

          // SECCIÓN C: COSTO TOTAL ESTIMADO
          _buildTotalCard(b),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildDurationSection(TreatmentBudgetModel b) {
    final isDraft = b.status == 'DRAFT';
    final hasDuration = _treatmentDurationValue != null &&
        _treatmentDurationValue! > 0 &&
        _treatmentDurationUnit != null &&
        _treatmentDurationUnit!.isNotEmpty;
    final formattedDuration = hasDuration
        ? ProcedureDurationFormatter.format(_treatmentDurationValue, _treatmentDurationUnit)
        : null;

    return KeyedSubtree(
      key: _durationSectionKey,
      child: Container(
        key: const Key('o012_treatment_duration_section'),
        padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (_amountErrorText != null || _unitErrorText != null)
              ? const Color(0xFFFCA5A5)
              : const Color(0xFFE2E8F0),
          width: (_amountErrorText != null || _unitErrorText != null) ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.schedule_outlined,
                  size: 20,
                  color: Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'DURACIÓN DEL TRATAMIENTO',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: Color(0xFF475569),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tiempo estimado para completar el plan de tratamiento',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (isDraft) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Campo numérico editable
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    key: const Key('treatment_duration_input'),
                    controller: _durationValController,
                    focusNode: _durationFocusNode,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Cantidad',
                      hintText: 'Ej. 3',
                      errorText: _amountErrorText,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: _amountErrorText != null ? const Color(0xFFDC2626) : const Color(0xFFCBD5E1),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
                      ),
                    ),
                    onChanged: (text) {
                      final trimmed = text.trim();
                      final val = int.tryParse(trimmed);
                      setState(() {
                        _treatmentDurationValue = (trimmed.isNotEmpty && val != null && val > 0) ? val : null;
                        if (_treatmentDurationValue != null) {
                          _amountErrorText = null;
                        }
                      });
                      _updateDuration(_treatmentDurationValue, _treatmentDurationUnit);
                    },
                  ),
                ),
                const SizedBox(width: 12),

                // Selector de unidad
                Expanded(
                  flex: 4,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: ValueKey('treatment_duration_unit_selector_$_treatmentDurationUnit'),
                    initialValue: _treatmentDurationUnit,
                    hint: const Text(
                      'Seleccionar unidad',
                      style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                    ),
                    decoration: InputDecoration(
                      labelText: 'Unidad',
                      errorText: _unitErrorText,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: _unitErrorText != null ? const Color(0xFFDC2626) : const Color(0xFFCBD5E1),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF0284C7), width: 1.5),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
                      ),
                    ),
                    items: ProcedureDurationFormatter.units.map((unit) {
                      return DropdownMenuItem<String>(
                        value: unit,
                        child: Text(
                          unit[0].toUpperCase() + unit.substring(1),
                          style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                        ),
                      );
                    }).toList(),
                    onChanged: (unit) {
                      setState(() {
                        _treatmentDurationUnit = unit;
                        if (unit != null && unit.isNotEmpty) {
                          _unitErrorText = null;
                        }
                      });
                      _updateDuration(_treatmentDurationValue, unit);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          // Estado visual / Vista previa dinámica
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: hasDuration ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: hasDuration ? const Color(0xFFBAE6FD) : const Color(0xFFCBD5E1),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  hasDuration ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
                  size: 16,
                  color: hasDuration ? const Color(0xFF0284C7) : const Color(0xFF64748B),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasDuration
                        ? 'Duración total estimada: $formattedDuration'
                        : 'Duración total no especificada',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: hasDuration ? FontWeight.bold : FontWeight.w500,
                      color: hasDuration ? const Color(0xFF0369A1) : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),);
  }

  Widget _buildPatientDetailsCard(TreatmentBudgetModel b) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFFE0F2FE),
                child: const Icon(Icons.person, color: Color(0xFF0284C7)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.patientName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID Paciente: ${widget.patientId}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24, color: Color(0xFFF1F5F9)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('PRESUPUESTO', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(b.id, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)), overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('MONEDA', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text('${b.currency} (Soles)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _getMetadataForItem(BudgetItemModel item) {
    if (widget.itemMetadata.containsKey(item.id)) {
      return widget.itemMetadata[item.id]!;
    }
    if (item.treatmentId != null && widget.itemMetadata.containsKey(item.treatmentId)) {
      return widget.itemMetadata[item.treatmentId]!;
    }
    for (final m in widget.itemMetadata.values) {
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

  Color _getPriorityColor(String prio) {
    final p = prio.toUpperCase();
    if (p == 'ALTA') return const Color(0xFFDC2626);
    if (p == 'MEDIA') return const Color(0xFFD97706);
    if (p == 'BAJA') return const Color(0xFF15803D);
    return const Color(0xFF6D28D9);
  }

  Color _getPriorityBg(String prio) {
    final p = prio.toUpperCase();
    if (p == 'ALTA') return const Color(0xFFFEE2E2);
    if (p == 'MEDIA') return const Color(0xFFFEF3C7);
    if (p == 'BAJA') return const Color(0xFFDCFCE7);
    return const Color(0xFFEDE9FE);
  }

  Widget _buildBudgetItemCard(BudgetItemModel item) {
    final meta = _getMetadataForItem(item);
    final sev = meta['severity']?.toString();
    final prio = meta['priority']?.toString();
    final duration = meta['duration']?.toString();
    final noteText = (item.notes != null && item.notes!.isNotEmpty) ? item.notes : meta['notes']?.toString();

    return Container(
      key: Key('budget_item_${item.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.procedureName,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'S/ ${item.unitPrice.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0284C7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.toothNumber != null ? 'Pieza FDI ${item.toothNumber}' : 'Servicio General',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                ),
              ),
              if (item.toothNumber != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(sev).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    (sev != null && sev.isNotEmpty)
                        ? 'Severidad $sev'
                        : 'Sin severidad · Por definir',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _getSeverityColor(sev),
                    ),
                  ),
                ),
              if (item.toothNumber != null && prio != null && prio.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _getPriorityBg(prio),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Prioridad $prio',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _getPriorityColor(prio)),
                  ),
                ),
              if (duration != null && duration.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.timer_outlined, size: 11, color: Color(0xFF64748B)),
                      const SizedBox(width: 3),
                      Text(
                        duration,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (noteText != null && noteText.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                noteText,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTotalCard(TreatmentBudgetModel b) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'COSTO TOTAL ESTIMADO',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: Color(0xFF166534),
                ),
              ),
              Text(
                'S/ ${b.totalAmount.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF15803D),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Divider(height: 14, color: Color(0xFFBBF7D0)),
          const Text(
            '* Presupuesto estimado sujeto a evolución clínica. La vigencia de precios es de 30 días calendario.',
            style: TextStyle(fontSize: 11, color: Color(0xFF15803D)),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('back_to_edit_prices_btn'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: Color(0xFF0284C7)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF0284C7)),
                    label: const Text(
                      'Volver a editar precio',
                      style: TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('download_pdf_btn'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: Color(0xFFDC2626)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _onDownloadPdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18, color: Color(0xFFDC2626)),
                    label: const Text(
                      'Descargar PDF',
                      style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('send_budget_to_patient_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 1,
                ),
                onPressed: _isSending ? null : _onSendBudgetToPatient,
                icon: _isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, size: 19),
                label: Text(
                  _isSending ? 'Enviando presupuesto...' : 'Enviar Presupuesto al Paciente',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
