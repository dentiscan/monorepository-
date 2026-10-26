import 'package:flutter/material.dart';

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
  bool _isLoading = false;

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
    _durationController = TextEditingController(
      text: p?['estimated_duration_minutes'] != null
          ? (p!['estimated_duration_minutes'] as num).toString()
          : '45',
    );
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

    setState(() => _isLoading = true);
    try {
      final price = double.tryParse(_priceController.text.trim()) ?? 0.0;
      final duration = int.tryParse(_durationController.text.trim()) ?? 45;

      final data = {
        'name': _nameController.text.trim(),
        'category': _selectedCategory,
        'price': price,
        'estimated_duration_minutes': duration,
        'description': _descriptionController.text.trim(),
      };

      await widget.onSave(data);
      if (mounted) Navigator.of(context).pop(data);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF0284C7);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const surfaceBorder = Color(0xFFE2E8F0);
    const inputFill = Color(0xFFF8FAFC);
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
                      style: const TextStyle(
                        color: textDark,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(color: surfaceBorder),
              const SizedBox(height: 12),

              // Nombre
              const Text('Nombre del Procedimiento *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _nameController,
                key: const Key('procedure_name_field'),
                style: const TextStyle(color: textDark),
                decoration: InputDecoration(
                  hintText: 'Ej. Resina Compuesta Fotocurable',
                  hintStyle: const TextStyle(color: textMuted),
                  filled: true,
                  fillColor: inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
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
              const Text('Categoría *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _selectedCategory,
                key: const Key('procedure_category_dropdown'),
                dropdownColor: Colors.white,
                style: const TextStyle(color: textDark),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                ),
                items: _categories.map((c) {
                  return DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(color: textDark)));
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
                        const Text('Precio (S/.) *', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _priceController,
                          key: const Key('procedure_price_field'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(color: textDark),
                          decoration: InputDecoration(
                            prefixText: 'S/. ',
                            prefixStyle: const TextStyle(color: primaryColor, fontWeight: FontWeight.bold),
                            hintText: '120.00',
                            hintStyle: const TextStyle(color: textMuted),
                            filled: true,
                            fillColor: inputFill,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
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
                        const Text('Duración (min)', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _durationController,
                          key: const Key('procedure_duration_field'),
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: textDark),
                          decoration: InputDecoration(
                            suffixText: 'min',
                            suffixStyle: const TextStyle(color: textMuted),
                            hintText: '45',
                            hintStyle: const TextStyle(color: textMuted),
                            filled: true,
                            fillColor: inputFill,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Descripción
              const Text('Descripción Clínica (opcional)', style: TextStyle(color: textDark, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _descriptionController,
                key: const Key('procedure_description_field'),
                maxLines: 2,
                style: const TextStyle(color: textDark),
                decoration: InputDecoration(
                  hintText: 'Notas o especificaciones del procedimiento...',
                  hintStyle: const TextStyle(color: textMuted),
                  filled: true,
                  fillColor: inputFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: surfaceBorder)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                ),
              ),
              const SizedBox(height: 14),

              // Nota de no retroactividad (HU0031 CA2)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F9FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, color: primaryColor, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Los cambios de tarifa aplican a futuras cotizaciones y no alteran presupuestos históricos.',
                        style: TextStyle(color: Color(0xFF0369A1), fontSize: 11, fontWeight: FontWeight.w500),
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
