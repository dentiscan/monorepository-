import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/treatment_repository.dart';
import 'o080_procedure_modal.dart';
import 'o081_delete_procedure_dialog.dart';
import 'o114_procedure_added_dialog.dart';
import 'o115_procedure_retired_dialog.dart';

class O079PricingCatalogScreen extends StatefulWidget {
  final TreatmentRepository? repository;

  const O079PricingCatalogScreen({super.key, this.repository});

  @override
  State<O079PricingCatalogScreen> createState() => _O079PricingCatalogScreenState();
}

class _O079PricingCatalogScreenState extends State<O079PricingCatalogScreen> {
  late final TreatmentRepository _repository;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _procedures = [];
  bool _isLoading = true;
  String _selectedCategory = 'TODOS';

  final List<String> _categories = [
    'TODOS',
    'OPERATORIA',
    'ENDODONCIA',
    'PREVENCION',
    'ESTETICA',
    'REHABILITACION',
    'CIRUGIA',
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? TreatmentRepository();
    _loadProcedures();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProcedures() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.getProcedures(
        category: _selectedCategory == 'TODOS' ? null : _selectedCategory,
        search: _searchController.text.trim(),
        activeOnly: true,
      );
      if (mounted) {
        setState(() {
          _procedures = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openProcedureModal({Map<String, dynamic>? procedure}) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return O080ProcedureModal(
          initialProcedure: procedure,
          onSave: (data) async {
            if (procedure != null) {
              await _repository.updateProcedure(
                procedure['id'],
                name: data['name'],
                category: data['category'],
                price: data['price'],
                duration: data['estimated_duration_minutes'],
                description: data['description'],
              );
            } else {
              await _repository.createProcedure(
                name: data['name'],
                category: data['category'],
                price: data['price'],
                duration: data['estimated_duration_minutes'],
                description: data['description'],
              );
            }
          },
        );
      },
    );

    if (result != null && mounted) {
      _loadProcedures();
      if (procedure == null) {
        _showProcedureAddedDialog(result['name'] ?? '');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Procedimiento actualizado correctamente.'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
      }
    }
  }

  void _confirmDelete(Map<String, dynamic> procedure) {
    showDialog(
      context: context,
      builder: (ctx) {
        return O081DeleteProcedureDialog(
          procedureName: procedure['name'] ?? '',
          procedure: procedure,
          onConfirm: () async {
            final success = await _repository.deleteProcedure(procedure['id']);
            if (mounted && success) {
              _showProcedureRetiredDialog(procedure['name'] ?? '');
            } else if (mounted) {
              _loadProcedures();
            }
          },
        );
      },
    );
  }

  Future<void> _showProcedureRetiredDialog(String procedureName) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return O115ProcedureRetiredDialog(
          procedureName: procedureName,
          onReturn: () {},
        );
      },
    );
    if (mounted) {
      _loadProcedures();
    }
  }

  Future<void> _showProcedureAddedDialog(String procedureName) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return O114ProcedureAddedDialog(
          procedureName: procedureName,
          onReturn: () {},
        );
      },
    );
    if (mounted) {
      _loadProcedures();
    }
  }

  Future<void> _handleSaveCatalogChanges() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.getProcedures(activeOnly: true);
      if (mounted) {
        setState(() {
          _procedures = list;
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Catálogo sincronizado correctamente.'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );
        if (context.canPop()) {
          context.pop();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al sincronizar con el catálogo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const primaryBlue = Color(0xFF0284C7);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const borderColor = Color(0xFFE2E8F0);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 100,
        leading: TextButton.icon(
          key: const Key('catalog_back_button'),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            }
          },
          icon: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: const Text(
            'Volver',
            style: TextStyle(
              color: textDark,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: const Text(
          'Catálogo de Precios y Tarifas',
          style: TextStyle(
            color: textDark,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: textMuted),
            tooltip: 'Actualizar',
            onPressed: _loadProcedures,
          ),
        ],
      ),
      body: Column(
        children: [
          // Header Clean Banner matching Figma O-079
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Clinic Tag
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'CLÍNICA DENTAL DENTISCAN CENTRAL · GESTIÓN CLÍNICA',
                        style: TextStyle(
                          color: primaryBlue,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Main Heading
                const Text(
                  'Procedimientos y tarifas',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: textDark,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),

                // Note
                const Text(
                  'Los cambios solo se aplican a presupuestos nuevos.',
                  style: TextStyle(
                    fontSize: 12,
                    color: textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 14),

                // Search Field
                TextField(
                  controller: _searchController,
                  key: const Key('catalog_search_field'),
                  style: const TextStyle(color: textDark, fontSize: 14),
                  onChanged: (_) => _loadProcedures(),
                  decoration: InputDecoration(
                    hintText: 'Buscar por procedimiento o código...',
                    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                    prefixIcon: const Icon(Icons.search_rounded, color: primaryBlue, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18, color: textMuted),
                            onPressed: () {
                              _searchController.clear();
                              _loadProcedures();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: primaryBlue, width: 1.5),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Category Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _categories.map((cat) {
                      final isSelected = _selectedCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: Key('category_chip_$cat'),
                          label: Text(
                            cat,
                            style: TextStyle(
                              color: isSelected ? Colors.white : textMuted,
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: primaryBlue,
                          backgroundColor: const Color(0xFFF8FAFC),
                          side: BorderSide(
                            color: isSelected ? primaryBlue : borderColor,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          showCheckmark: false,
                          onSelected: (_) {
                            setState(() => _selectedCategory = cat);
                            _loadProcedures();
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // Procedures List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: primaryBlue))
                : _procedures.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: const BoxDecoration(
                                color: Color(0xFFE0F2FE),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.receipt_long_outlined, color: primaryBlue, size: 40),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'No hay procedimientos registrados',
                              style: TextStyle(color: textDark, fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Presiona "+ Agregar procedimiento" para registrar uno nuevo.',
                              style: TextStyle(color: textMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadProcedures,
                        color: primaryBlue,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                          itemCount: _procedures.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final item = _procedures[index];
                            final price = (item['price'] as num?)?.toDouble() ?? 0.0;
                            final duration = item['estimated_duration_minutes'] ?? 45;

                            return Container(
                              key: Key('procedure_item_${item['id']}'),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: borderColor),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x06000000),
                                    blurRadius: 10,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Diamond / procedure icon
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF0F9FF),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: const Color(0xFFBAE6FD)),
                                        ),
                                        child: const Icon(
                                          Icons.diamond_outlined,
                                          color: primaryBlue,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 14),

                                      // Name, Category & Duration
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    item['name'] ?? '',
                                                    style: const TextStyle(
                                                      color: textDark,
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFEFF6FF),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    item['category'] ?? 'GENERAL',
                                                    style: const TextStyle(
                                                      color: Color(0xFF2563EB),
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                const Icon(Icons.schedule_rounded, color: textMuted, size: 14),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '$duration min',
                                                  style: const TextStyle(color: textMuted, fontSize: 12),
                                                ),
                                                const Spacer(),
                                                Text(
                                                  'S/. ${price.toStringAsFixed(2)}',
                                                  style: const TextStyle(
                                                    color: textDark,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (item['description'] != null &&
                                                (item['description'] as String).isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                item['description'],
                                                style: const TextStyle(color: textMuted, fontSize: 12),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 14),
                                  const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
                                  const SizedBox(height: 10),

                                  // Actions: Eliminar & Editar
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      // Eliminar Button
                                      InkWell(
                                        key: Key('delete_procedure_${item['id']}'),
                                        onTap: () => _confirmDelete(item),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEF2F2),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFFFECACA)),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 16),
                                              SizedBox(width: 6),
                                              Text(
                                                'Eliminar',
                                                style: TextStyle(
                                                  color: Color(0xFFDC2626),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),

                                      // Editar Button
                                      InkWell(
                                        key: Key('edit_procedure_${item['id']}'),
                                        onTap: () => _openProcedureModal(procedure: item),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: borderColor),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.edit_outlined, color: Color(0xFF334155), size: 16),
                                              SizedBox(width: 6),
                                              Text(
                                                'Editar',
                                                style: TextStyle(
                                                  color: Color(0xFF334155),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),

          // Bottom Bar matching Figma O-079:
          // 1. Agregar procedimiento
          // 2. Guardar cambios
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: borderColor)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Button: Agregar procedimiento
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      key: const Key('add_new_procedure_button'),
                      onPressed: () => _openProcedureModal(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text(
                        'Agregar procedimiento',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryBlue,
                        side: const BorderSide(color: primaryBlue, width: 1.5),
                        backgroundColor: const Color(0xFFF0F9FF),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Button: Finalizar y volver a Ajustes
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      key: const Key('save_catalog_changes_button'),
                      onPressed: _handleSaveCatalogChanges,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Finalizar y volver a Ajustes',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
