import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

import '../../data/treatment_repository.dart';

import 'o080_procedure_modal.dart';

import '../../utils/procedure_duration_formatter.dart';



/// Pantalla Oficial Figma: O-010 · Búsqueda del Catálogo

/// Muestra los procedimientos reales del catálogo del odontólogo.

/// Permite búsqueda en tiempo real, selección y creación de nuevos procedimientos.

class O010CatalogSearchScreen extends StatefulWidget {

  final TreatmentRepository treatmentRepository;

  final String? initialSearch;



  const O010CatalogSearchScreen({

    super.key,

    required this.treatmentRepository,

    this.initialSearch,

  });



  @override

  State<O010CatalogSearchScreen> createState() => _O010CatalogSearchScreenState();

}



class _O010CatalogSearchScreenState extends State<O010CatalogSearchScreen> {

  late final TextEditingController _searchController;

  final FocusNode _focusNode = FocusNode();



  List<Map<String, dynamic>> _allProcedures = [];

  List<Map<String, dynamic>> _filteredProcedures = [];

  bool _isLoading = true;

  String? _errorMessage;



  @override

  void initState() {

    super.initState();

    _searchController = TextEditingController(text: widget.initialSearch ?? '');

    _loadCatalog();

  }



  @override

  void dispose() {

    _searchController.dispose();

    _focusNode.dispose();

    super.dispose();

  }



  String _normalize(String text) {

    var s = text.toLowerCase().trim();

    s = s.replaceAll(RegExp(r'[áàäâ]'), 'a');

    s = s.replaceAll(RegExp(r'[éèëê]'), 'e');

    s = s.replaceAll(RegExp(r'[íìïî]'), 'i');

    s = s.replaceAll(RegExp(r'[óòöô]'), 'o');

    s = s.replaceAll(RegExp(r'[úùüû]'), 'u');

    return s;

  }



  Future<void> _loadCatalog() async {

    setState(() {

      _isLoading = true;

      _errorMessage = null;

    });



    try {

      final list = await widget.treatmentRepository.getProcedures(activeOnly: true);

      if (mounted) {

        setState(() {

          _allProcedures = list;

          _applyFilter(_searchController.text);

          _isLoading = false;

        });

        // Auto-focus para abrir teclado en dispositivo móvil

        WidgetsBinding.instance.addPostFrameCallback((_) {

          if (mounted) _focusNode.requestFocus();

        });

      }

    } catch (e) {

      if (mounted) {

        setState(() {

          _isLoading = false;

          _errorMessage = 'Error al cargar catálogo de procedimientos. Verifica tu conexión.';

        });

      }

    }

  }



  void _applyFilter(String query) {

    final normQuery = _normalize(query);

    if (normQuery.isEmpty) {

      _filteredProcedures = List.from(_allProcedures);

    } else {

      _filteredProcedures = _allProcedures.where((p) {

        final name = _normalize(p['name']?.toString() ?? '');

        final cat = _normalize(p['category']?.toString() ?? '');

        final desc = _normalize(p['description']?.toString() ?? '');

        return name.contains(normQuery) || cat.contains(normQuery) || desc.contains(normQuery);

      }).toList();

    }

  }



  void _onSearchChanged(String val) {

    setState(() {

      _applyFilter(val);

    });

  }



  String _formatDuration(Map<String, dynamic> proc) {

    return ProcedureDurationFormatter.format(

      proc['duration_value'],

      proc['duration_unit'],

      proc['estimated_duration_minutes'],

    );

  }



  void _selectProcedure(Map<String, dynamic> procedure) {

    Navigator.of(context).pop(procedure);

  }



  Future<void> _openCreateProcedureModal(String initialName) async {

    final result = await showModalBottomSheet<Map<String, dynamic>>(

      context: context,

      isScrollControlled: true,

      backgroundColor: AppColors.isDark(context) ? AppColors.figmaDarkCard : Colors.white,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),

      ),

      builder: (ctx) {

        return O080ProcedureModal(

          initialProcedure: {

            'name': initialName.trim(),

            'price': 100.0,

            'estimated_duration_minutes': 45,

            'category': 'GENERAL',

          },

          onSave: (data) async {

            final created = await widget.treatmentRepository.createProcedure(

              name: data['name'],

              category: data['category'] ?? 'GENERAL',

              price: (data['price'] as num).toDouble(),

              duration: (data['estimated_duration_minutes'] as num?)?.toInt() ?? 45,

              durationValue: (data['duration_value'] as num?)?.toInt(),

              durationUnit: data['duration_unit']?.toString() ?? 'minutos',

              description: data['description'],

            );

            data['id'] = created['id'];

          },

        );

      },

    );



    if (result != null && mounted) {

      // Retornar directamente el procedimiento creado a O-009

      Navigator.of(context).pop(result);

    }

  }



  @override

  Widget build(BuildContext context) {

    final isDark = AppColors.isDark(context);

    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    final primaryColor = const Color(0xFF0284C7);

    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);



    final currentQuery = _searchController.text.trim();

    final bool hasExactMatch = _allProcedures.any(

      (p) => _normalize(p['name']?.toString() ?? '') == _normalize(currentQuery),

    );

    final bool showAddOption = currentQuery.length >= 2 && !hasExactMatch;



    return Scaffold(

      backgroundColor: bgColor,

      resizeToAvoidBottomInset: true,

      appBar: AppBar(

        backgroundColor: cardColor,

        elevation: 0,

        leading: IconButton(

          key: const Key('o010_back_btn'),

          icon: Icon(Icons.arrow_back, color: textDark),

          onPressed: () => Navigator.of(context).pop(),

        ),

        title: Text(

          'Catálogo de Procedimientos',

          style: TextStyle(

            fontSize: 16,

            fontWeight: FontWeight.bold,

            color: textDark,

          ),

        ),

        actions: [

          TextButton(

            key: const Key('o010_cancel_btn'),

            onPressed: () => Navigator.of(context).pop(),

            child: Text(

              'Cancelar',

              style: TextStyle(

                color: primaryColor,

                fontWeight: FontWeight.w600,

              ),

            ),

          ),

        ],

      ),

      body: Column(

        children: [

          // Barra de Búsqueda enfocada en la parte superior

          Container(

            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),

            decoration: BoxDecoration(

              color: cardColor,

              border: Border(

                bottom: BorderSide(

                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),

                ),

              ),

            ),

            child: TextField(

              key: const Key('o010_search_input'),

              controller: _searchController,

              focusNode: _focusNode,

              autofocus: true,

              style: TextStyle(fontSize: 14, color: textDark),

              decoration: InputDecoration(

                filled: true,

                fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),

                prefixIcon: const Icon(Icons.search, color: Color(0xFF0284C7), size: 20),

                suffixIcon: currentQuery.isNotEmpty

                    ? IconButton(

                        icon: const Icon(Icons.clear, size: 18),

                        onPressed: () {

                          _searchController.clear();

                          _onSearchChanged('');

                        },

                      )

                    : null,

                hintText: 'Buscar en catálogo (ej. Extracción, Resina...)',

                hintStyle: TextStyle(

                  fontSize: 13,

                  color: isDark ? Colors.white38 : Colors.grey.shade500,

                ),

                contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),

                border: OutlineInputBorder(

                  borderRadius: BorderRadius.circular(12),

                  borderSide: BorderSide.none,

                ),

              ),

              onChanged: _onSearchChanged,

            ),

          ),



          // Indicador de estado de carga o error

          if (_isLoading)

            const Expanded(

              child: Center(

                child: CircularProgressIndicator(),

              ),

            )

          else if (_errorMessage != null)

            Expanded(

              child: Center(

                child: Padding(

                  padding: const EdgeInsets.all(24),

                  child: Column(

                    mainAxisSize: MainAxisSize.min,

                    children: [

                      const Icon(Icons.error_outline, size: 40, color: Colors.redAccent),

                      const SizedBox(height: 12),

                      Text(

                        _errorMessage!,

                        textAlign: TextAlign.center,

                        style: const TextStyle(fontSize: 13, color: Colors.grey),

                      ),

                      const SizedBox(height: 16),

                      ElevatedButton.icon(

                        onPressed: _loadCatalog,

                        icon: const Icon(Icons.refresh, size: 16),

                        label: const Text('Reintentar'),

                      ),

                    ],

                  ),

                ),

              ),

            )

          else

            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                children: [

                  // Opción de Agregar Procedimiento cuando no existe o como creación directa

                  if (showAddOption) ...[

                    Material(

                      color: isDark ? const Color(0xFF1E293B) : Colors.white,

                      borderRadius: BorderRadius.circular(12),

                      elevation: 1,

                      child: InkWell(

                        key: const Key('o010_add_custom_procedure_btn'),

                        borderRadius: BorderRadius.circular(12),

                        onTap: () => _openCreateProcedureModal(currentQuery),

                        child: Padding(

                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),

                          child: Row(

                            children: [

                              Container(

                                width: 36,

                                height: 36,

                                decoration: BoxDecoration(

                                  color: primaryColor.withValues(alpha: 0.12),

                                  shape: BoxShape.circle,

                                ),

                                child: Icon(Icons.add, color: primaryColor, size: 20),

                              ),

                              const SizedBox(width: 14),

                              Expanded(

                                child: Column(

                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [

                                    Text(

                                      'Agregar procedimiento',

                                      style: TextStyle(

                                        fontSize: 14,

                                        fontWeight: FontWeight.bold,

                                        color: primaryColor,

                                      ),

                                    ),

                                    const SizedBox(height: 2),

                                    Text(

                                      '«$currentQuery» se guardará en tu catálogo de Ajustes',

                                      style: TextStyle(

                                        fontSize: 11,

                                        color: isDark ? Colors.white60 : Colors.grey.shade600,

                                      ),

                                      maxLines: 1,

                                      overflow: TextOverflow.ellipsis,

                                    ),

                                  ],

                                ),

                              ),

                              Icon(Icons.chevron_right, color: primaryColor, size: 20),

                            ],

                          ),

                        ),

                      ),

                    ),

                    const SizedBox(height: 10),

                  ],



                  if (_filteredProcedures.isEmpty && !showAddOption)

                    Padding(

                      padding: const EdgeInsets.symmetric(vertical: 40),

                      child: Center(

                        child: Text(

                          'No se encontraron procedimientos en el catálogo.',

                          style: TextStyle(

                            fontSize: 13,

                            color: isDark ? Colors.white54 : Colors.grey.shade600,

                          ),

                        ),

                      ),

                    ),



                  // Lista vertical de resultados reales del catálogo

                  ..._filteredProcedures.map((proc) {

                    final pid = proc['id']?.toString() ?? '';

                    final name = proc['name']?.toString() ?? 'Sin nombre';

                    final price = (proc['price'] as num?)?.toDouble() ?? 0.0;

                    final durationStr = _formatDuration(proc);

                    final category = proc['category']?.toString() ?? 'GENERAL';



                    return Container(

                      key: Key('catalog_item_$pid'),

                      margin: const EdgeInsets.only(bottom: 8),

                      decoration: BoxDecoration(

                        color: cardColor,

                        borderRadius: BorderRadius.circular(12),

                        border: Border.all(

                          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),

                        ),

                        boxShadow: [

                          BoxShadow(

                            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),

                            blurRadius: 4,

                            offset: const Offset(0, 1),

                          ),

                        ],

                      ),

                      child: InkWell(

                        borderRadius: BorderRadius.circular(12),

                        onTap: () => _selectProcedure(proc),

                        child: Padding(

                          padding: const EdgeInsets.all(14),

                          child: Row(

                            children: [

                              Expanded(

                                child: Column(

                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [

                                    Text(

                                      name,

                                      style: TextStyle(

                                        fontSize: 14.5,

                                        fontWeight: FontWeight.bold,

                                        color: textDark,

                                      ),

                                    ),

                                    const SizedBox(height: 4),

                                                                        Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        if (durationStr.isNotEmpty)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.access_time,
                                                size: 13,
                                                color: isDark ? Colors.white60 : Colors.grey.shade600,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                durationStr,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: isDark ? Colors.white60 : Colors.grey.shade600,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: primaryColor.withValues(alpha: 0.08),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            category,
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w600,
                                              color: primaryColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),

                                  ],

                                ),

                              ),

                              const SizedBox(width: 12),

                              Text(

                                'S/ ${price.toStringAsFixed(2)}',

                                style: const TextStyle(

                                  fontSize: 16,

                                  fontWeight: FontWeight.w800,

                                  color: Color(0xFF0284C7),

                                ),

                              ),

                            ],

                          ),

                        ),

                      ),

                    );

                  }),

                ],
              ),
            ),

        ],

      ),

    );

  }

}



