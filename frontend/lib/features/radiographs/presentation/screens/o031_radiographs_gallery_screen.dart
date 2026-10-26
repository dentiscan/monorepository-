import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/radiograph_repository.dart';

class O031RadiographsGalleryScreen extends StatefulWidget {
  final String patientId;
  final String? patientName;
  final RadiographRepository? repository;

  const O031RadiographsGalleryScreen({
    super.key,
    required this.patientId,
    this.patientName,
    this.repository,
  });

  @override
  State<O031RadiographsGalleryScreen> createState() => _O031RadiographsGalleryScreenState();
}

class _O031RadiographsGalleryScreenState extends State<O031RadiographsGalleryScreen> {
  late final RadiographRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  List<dynamic> _radiographs = [];
  int? _selectedYear;

  final List<int?> _yearOptions = [null, 2026, 2025, 2024];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? RadiographRepository();
    _loadRadiographs();
  }

  Future<void> _loadRadiographs() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.getPatientRadiographs(
        widget.patientId,
        year: _selectedYear,
      );
      if (mounted) {
        setState(() {
          _radiographs = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _onYearChanged(int? year) {
    setState(() {
      _selectedYear = year;
    });
    _loadRadiographs();
  }

  void _openFullscreenViewer(Map<String, dynamic> rad) {
    // HU0027 CA2: Visor a pantalla completa con zoom interactivo
    final filename = rad['original_filename'] ?? 'Radiografía';
    final dateStr = rad['created_at'] != null ? rad['created_at'].toString().substring(0, 10) : '';

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.95),
      builder: (ctx) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.black54,
            elevation: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(filename, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                Text('Fecha: $dateStr • Zoom interactivo habilitado', style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              boundaryMargin: const EdgeInsets.all(20),
              minScale: 0.8,
              maxScale: 6.0,
              child: Container(
                margin: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F1722),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40.0, horizontal: 20.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.photo_size_select_actual_outlined, size: 90, color: Colors.cyanAccent),
                          SizedBox(height: 16),
                          Text(
                            'Visor Radiográfico de Alta Definición',
                            style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Usa el gesto de pellizco para acercar y explorar detalles radiculares.',
                            style: TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Color(0xFF131D27),
                        borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Estado: ${rad['ai_status'] ?? 'Sin Odontograma IA'}', style: const TextStyle(color: Colors.amber, fontSize: 12)),
                          const Text('Anonimizado (HU0007)', style: TextStyle(color: Colors.tealAccent, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF007A8C);
    const darkBg = Color(0xFF0A1118);
    const cardBg = Color(0xFF131D27);
    const surfaceBorder = Color(0xFF1E2D3D);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients/${widget.patientId}');
            }
          },
        ),
        title: Text(
          widget.patientName != null ? 'Galería: ${widget.patientName}' : 'Galería Radiográfica',
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _loadRadiographs,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryColor,
        icon: const Icon(Icons.add_a_photo, color: Colors.white),
        label: const Text('Subir Placa', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        onPressed: () async {
          await context.push('/patients/${widget.patientId}/radiographs/new');
          _loadRadiographs();
        },
      ),
      body: Column(
        children: [
          // Barra de Filtro Temporal por Año (HU0027 CA3)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: cardBg,
              border: Border(bottom: BorderSide(color: surfaceBorder)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.filter_list, size: 18, color: Colors.white70),
                    SizedBox(width: 8),
                    Text('Filtrar por Año:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
                DropdownButton<int?>(
                  value: _selectedYear,
                  dropdownColor: const Color(0xFF1A2634),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  underline: const SizedBox(),
                  icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white70),
                  items: _yearOptions.map((y) {
                    return DropdownMenuItem<int?>(
                      value: y,
                      child: Text(y == null ? 'Todos los años' : '$y'),
                    );
                  }).toList(),
                  onChanged: _onYearChanged,
                ),
              ],
            ),
          ),

          // Grilla de Radiografías (HU0027 CA1)
          Expanded(
            child: _buildGalleryContent(primaryColor, cardBg, surfaceBorder),
          ),
        ],
      ),
    );
  }

  Widget _buildGalleryContent(Color primaryColor, Color cardBg, Color surfaceBorder) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFF007A8C)));
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.amber),
              const SizedBox(height: 12),
              Text(_errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                onPressed: _loadRadiographs,
                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    if (_radiographs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_library_outlined, size: 54, color: Colors.white.withValues(alpha: 0.3)),
              const SizedBox(height: 14),
              const Text(
                'No hay radiografías registradas',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                _selectedYear != null
                    ? 'No se encontraron placas correspondientes al año $_selectedYear.'
                    : 'Usa el botón "Subir Placa" para agregar la primera radiografía del paciente.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadRadiographs,
      color: primaryColor,
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.82,
        ),
        itemCount: _radiographs.length,
        itemBuilder: (context, index) {
          final rad = _radiographs[index];
          final filename = rad['original_filename'] ?? 'Radiografía';
          final format = rad['file_format'] ?? 'PNG';
          final dateStr = rad['created_at'] != null ? rad['created_at'].toString().substring(0, 10) : '';
          final aiStatus = rad['ai_status'] ?? 'NO_AI_ANALYSIS';

          return InkWell(
            onTap: () => _openFullscreenViewer(rad),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: surfaceBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Miniatura
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1722),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(Icons.photo_size_select_actual_outlined, size: 48, color: Colors.white24),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                format,
                                style: const TextStyle(color: Colors.cyanAccent, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 6,
                            right: 6,
                            child: Icon(Icons.zoom_in, color: Colors.white.withValues(alpha: 0.7), size: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Metadatos y Estado (HU0027 CA4)
                  Padding(
                    padding: const EdgeInsets.all(10.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          filename,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(dateStr, style: const TextStyle(color: Colors.white54, fontSize: 10)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                aiStatus == 'NO_AI_ANALYSIS' ? 'Sin IA' : 'Procesado',
                                style: const TextStyle(color: Colors.amber, fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
