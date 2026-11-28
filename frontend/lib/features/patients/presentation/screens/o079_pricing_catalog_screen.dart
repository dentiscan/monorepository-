import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';

import '../../data/treatment_repository.dart';

import 'o080_procedure_modal.dart';

import '../../utils/procedure_duration_formatter.dart';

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

      backgroundColor: AppColors.isDark(context) ? AppColors.figmaDarkCard : Colors.white,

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

                durationValue: data['duration_value'],

                durationUnit: data['duration_unit'],

                description: data['description'],

              );

            } else {

              await _repository.createProcedure(

                name: data['name'],

                category: data['category'],

                price: data['price'],

                duration: data['estimated_duration_minutes'],

                durationValue: data['duration_value'],

                durationUnit: data['duration_unit'],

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

    final isDark = AppColors.isDark(context);

    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);

    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;

    const primaryBlue = Color(0xFF0284C7);

    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);

    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final inputBg = isDark ? AppColors.figmaDarkInput : const Color(0xFFF8FAFC);

    final chipBg = isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC);



    return Scaffold(

      backgroundColor: bgColor,

      appBar: AppBar(

        backgroundColor: cardBg,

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

          icon: Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),

          label: Text(

            'Volver',

            style: TextStyle(

              color: textDark,

              fontSize: 14,

              fontWeight: FontWeight.w600,

            ),

          ),

        ),

        title: Text(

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

            icon: Icon(Icons.refresh_rounded, color: textMuted),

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

            decoration: BoxDecoration(

              color: cardBg,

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

                        color: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),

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

                Text(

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

                Text(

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

                  style: TextStyle(color: textDark, fontSize: 14),

                  onChanged: (_) => _loadProcedures(),

                  decoration: InputDecoration(

                    hintText: 'Buscar por procedimiento o código...',

                    hintStyle: TextStyle(color: textMuted, fontSize: 14),

                    prefixIcon: const Icon(Icons.search_rounded, color: primaryBlue, size: 20),

                    suffixIcon: _searchController.text.isNotEmpty

                        ? IconButton(

                            icon: Icon(Icons.clear, size: 18, color: textMuted),

                            onPressed: () {

                              _searchController.clear();

                              _loadProcedures();

                            },

                          )

                        : null,

                    filled: true,

                    fillColor: inputBg,

                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

                    border: OutlineInputBorder(

                      borderRadius: BorderRadius.circular(12),

                      borderSide: BorderSide(color: borderColor),

                    ),

                    enabledBorder: OutlineInputBorder(

                      borderRadius: BorderRadius.circular(12),

                      borderSide: BorderSide(color: borderColor),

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

                          backgroundColor: chipBg,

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

                              decoration: BoxDecoration(

                                color: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),

                                shape: BoxShape.circle,

                              ),

                              child: const Icon(Icons.receipt_long_outlined, color: primaryBlue, size: 40),

                            ),

                            const SizedBox(height: 14),

                            Text(

                              'No hay procedimientos registrados',

                              style: TextStyle(color: textDark, fontSize: 16, fontWeight: FontWeight.w700),

                            ),

                            const SizedBox(height: 6),

                            Text(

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




                            return Container(

                              key: Key('procedure_item_${item['id']}'),

                              padding: const EdgeInsets.all(16),

                              decoration: BoxDecoration(

                                color: cardBg,

                                borderRadius: BorderRadius.circular(16),

                                border: Border.all(color: borderColor),

                                boxShadow: [

                                  BoxShadow(

                                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),

                                    blurRadius: 10,

                                    offset: const Offset(0, 3),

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

                                          color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF0F9FF),

                                          borderRadius: BorderRadius.circular(12),

                                          border: Border.all(color: isDark ? const Color(0xFF2E4360) : const Color(0xFFBAE6FD)),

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

                                                    style: TextStyle(

                                                      color: textDark,

                                                      fontSize: 15,

                                                      fontWeight: FontWeight.w700,

                                                    ),

                                                  ),

                                                ),

                                                Container(

                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),

                                                  decoration: BoxDecoration(

                                                    color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFEFF6FF),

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

                                                Icon(Icons.schedule_rounded, color: textMuted, size: 14),

                                                const SizedBox(width: 4),

                                                Text(

                                                  ProcedureDurationFormatter.format(item['duration_value'], item['duration_unit'], item['estimated_duration_minutes']),

                                                  style: TextStyle(color: textMuted, fontSize: 12),

                                                ),

                                                const Spacer(),

                                                Text(

                                                  'S/. ${price.toStringAsFixed(2)}',

                                                  style: TextStyle(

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

                                                style: TextStyle(color: textMuted, fontSize: 12),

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

                                  Divider(height: 1, thickness: 1, color: borderColor),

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

                                            color: isDark ? const Color(0xFF3B1D1D) : const Color(0xFFFEF2F2),

                                            borderRadius: BorderRadius.circular(8),

                                            border: Border.all(color: isDark ? const Color(0xFF5C2626) : const Color(0xFFFECACA)),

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

                                            color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF1F5F9),

                                            borderRadius: BorderRadius.circular(8),

                                            border: Border.all(color: borderColor),

                                          ),

                                          child: Row(

                                            mainAxisSize: MainAxisSize.min,

                                            children: [

                                              Icon(Icons.edit_outlined, color: textMuted, size: 16),

                                              const SizedBox(width: 6),

                                              Text(

                                                'Editar',

                                                style: TextStyle(

                                                  color: textDark,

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

          Container(

            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),

            decoration: BoxDecoration(

              color: cardBg,

              border: Border(top: BorderSide(color: borderColor)),

              boxShadow: [

                BoxShadow(

                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),

                  blurRadius: 8,

                  offset: const Offset(0, -2),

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

                        backgroundColor: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF0F9FF),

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

