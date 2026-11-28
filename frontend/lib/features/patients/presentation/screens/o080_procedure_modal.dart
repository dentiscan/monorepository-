import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/errors/app_error_handler.dart';
import '../../../../core/guards/membership_guard.dart';
import '../../utils/procedure_duration_formatter.dart';

class O080ProcedureModal extends StatefulWidget {
  final Map<String, dynamic>? initialProcedure;
  final Future<void> Function(Map<String, dynamic> data) onSave;

  const O080ProcedureModal({
    super.key,
    this.initialProcedure,
    required this.onSave,
  });

  @override
  State<O080ProcedureModal> createState() => _O080ProcedureModalState();
}

class _O080ProcedureModalState extends State<O080ProcedureModal> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _priceController;
  late TextEditingController _durationController;
  late TextEditingController _descriptionController;
  late String _selectedCategory;
  late String _selectedDurationUnit;
  bool _isLoading = false;

  final List<String> _durationUnits = ProcedureDurationFormatter.units;

  final List<String> _categories = [
    'OPERATORIA',
    'ENDODONCIA',
    'PREVENCION',
    'ESTETICA',
    'REHABILITACION',
    'CIRUGIA',
    'ORTODONCIA',
    'GENERAL',
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.initialProcedure;
    _nameController = TextEditingController(text: p?['name'] ?? '');
    _priceController = TextEditingController(
      text: p?['price'] != null ? (p!['price'] as num).toStringAsFixed(2) : '',
    );
    if (p?['duration_value'] != null) {
      _durationController = TextEditingController(text: p!['duration_value'].toString());
      _selectedDurationUnit = ProcedureDurationFormatter.normalizeUnit(p['duration_unit']?.toString());
    } else if (p?['estimated_duration_minutes'] != null) {
      final mins = (p!['estimated_duration_minutes'] as num).toInt();
      if (mins >= 60 && mins % 60 == 0) {
        _durationController = TextEditingController(text: (mins ~/ 60).toString());
        _selectedDurationUnit = 'horas';
      } else {
        _durationController = TextEditingController(text: mins.toString());
        _selectedDurationUnit = 'minutos';
      }
    } else {
      _durationController = TextEditingController(text: '45');
      _selectedDurationUnit = 'minutos';
    }
    _descriptionController = TextEditingController(text: p?['description'] ?? '');
    _selectedCategory = p?['category'] ?? 'OPERATORIA';
    if (!_categories.contains(_selectedCategory)) {
      _selectedCategory = 'GENERAL';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _durationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    if (!MembershipGuard.canPerform(context, operationName: 'Guardar procedimiento en catálogo')) {
      return;
    }

    setState(() => _isLoading = true);
    try {
      final price = double.tryParse(_priceController.text.trim()) ?? 0.0;
      final durationVal = int.tryParse(_durationController.text.trim()) ?? 45;
      final estMins = ProcedureDurationFormatter.calculateEstimatedMinutes(durationVal, _selectedDurationUnit);

      final data = {
        'name': _nameController.text.trim(),
        'category': _selectedCategory,
        'price': price,
        'duration_value': durationVal,
        'duration_unit': _selectedDurationUnit,
        'estimated_duration_minutes': estMins,
        'description': _descriptionController.text.trim(),
      };

      await widget.onSave(data);
      if (mounted) Navigator.of(context).pop(data);
    } catch (e) {
      if (mounted) {
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Guardar procedimiento en catálogo',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF0284C7);
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final inputFill = isDark ? AppColors.figmaDarkInput : const Color(0xFFF8FAFC);
    final dropdownBg = isDark ? AppColors.figmaDarkElevated : Colors.white;
    final infoBg = isDark ? const Color(0xFF1E2D42) : const Color(0xFFF0F9FF);
    final infoBorder = isDark ? const Color(0xFF2E4360) : const Color(0xFFBAE6FD);
    final infoText = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);
    final isEditing = widget.initialProcedure != null;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing ? 'Editar Procedimiento' : 'Nuevo Procedimiento',
                      style: TextStyle(
                        color: textDark,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Divider(color: surfaceBorder),
              const SizedBox(height: 12),

              // Nombre
              Text('Nombre del Procedimiento *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _nameController,
                key: const Key('procedure_name_field'),
                style: TextStyle(color: textDark),
                decoration: InputDecoration(
                  hintText: 'Ej. Resina Compuesta Fotocurable',
                  hintStyle: TextStyle(color: textMuted),
                  filled: true,
                  fillColor: inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'El nombre es obligatorio';
                  if (val.trim().length < 3) return 'Mínimo 3 caracteres';
                  return null;
                },
              ),
              const SizedBox(height: 14),

              // Categoría
              Text('Categoría *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _selectedCategory,
                key: const Key('procedure_category_dropdown'),
                dropdownColor: dropdownBg,
                style: TextStyle(color: textDark),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                ),
                items: _categories.map((c) {
                  return DropdownMenuItem(value: c, child: Text(c, style: TextStyle(color: textDark)));
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedCategory = val);
                },
              ),
              const SizedBox(height: 14),

              // Precio y Duración
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Precio (S/.) *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _priceController,
                          key: const Key('procedure_price_field'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: TextStyle(color: textDark),
                          decoration: InputDecoration(
                            prefixText: 'S/. ',
                            prefixStyle: const TextStyle(color: primaryColor, fontWeight: FontWeight.bold),
                            hintText: '120.00',
                            hintStyle: TextStyle(color: textMuted),
                            filled: true,
                            fillColor: inputFill,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) return 'Requerido';
                            final num = double.tryParse(val.trim());
                            if (num == null || num < 0) return 'Precio inválido';
                            return null;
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
                        Text('Duración *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: inputFill,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: surfaceBorder),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 44,
                                child: TextFormField(
                                  controller: _durationController,
                                  key: const Key('procedure_duration_field'),
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(color: textDark, fontWeight: FontWeight.bold, fontSize: 14),
                                  decoration: InputDecoration(
                                    hintText: '45',
                                    hintStyle: TextStyle(color: textMuted),
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedDurationUnit,
                                    key: const Key('procedure_duration_unit_dropdown'),
                                    dropdownColor: dropdownBg,
                                    isExpanded: true,
                                    icon: Icon(Icons.arrow_drop_down, color: textMuted, size: 20),
                                    style: TextStyle(color: textDark, fontSize: 12),
                                    items: _durationUnits.map((u) {
                                      return DropdownMenuItem(value: u, child: Text(u, style: TextStyle(color: textDark, fontSize: 12)));
                                    }).toList(),
                                    onChanged: (val) {
                                      if (val != null) setState(() => _selectedDurationUnit = val);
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
              const SizedBox(height: 14),

              // Descripción
              Text('Descripción Clínica (opcional)', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _descriptionController,
                key: const Key('procedure_description_field'),
                maxLines: 2,
                style: TextStyle(color: textDark),
                decoration: InputDecoration(
                  hintText: 'Notas o especificaciones del procedimiento...',
                  hintStyle: TextStyle(color: textMuted),
                  filled: true,
                  fillColor: inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: surfaceBorder)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                ),
              ),
              const SizedBox(height: 14),

              // Nota de no retroactividad (HU0031 CA2)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: infoBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: infoBorder),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: primaryColor, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Los cambios de tarifa aplican a futuras cotizaciones y no alteran presupuestos históricos.',
                        style: TextStyle(color: infoText, fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Botón Guardar
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  key: const Key('save_procedure_button'),
                  onPressed: _isLoading ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(
                          isEditing ? 'Actualizar Tarifa' : 'Crear Procedimiento',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
