import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/media_headers.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/utils/dental_spanish_nomenclature.dart';
import 'o046_focused_ai_viewer_screen.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';

/// Pantalla Oficial de Odontograma Visual según Figma O-046 / O-009
/// Presenta:
/// - Buscador FDI reactivo
/// - Radiografía panorámica con marcadores interactivos (Azul = Seleccionada, Verde = Hallazgo Activo, Gris = Sin Hallazgo)
/// - Leyenda de estados clínicos
/// - Carrusel Maxilar Superior (18..11, 21..28)
/// - Carrusel Mandíbula Inferior (48..41, 31..38)
/// - Tarjeta de detalles de pieza seleccionada y botón «Confirmar Selección»
/// - Acceso al Visor Ampliado Focalizado Horizontal
class O046VisualOdontogramScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? radiographId;
  final String? analysisId;
  final int initialToothFdi;
  final Map<String, dynamic>? radiographAnalysis;
  final String? imageUrl;
  final Map<String, Map<String, dynamic>>? reviewedActions;
  final RadiographRepository? radiographRepository;

  const O046VisualOdontogramScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.radiographId,
    this.analysisId,
    this.initialToothFdi = 22,
    this.radiographAnalysis,
    this.imageUrl,
    this.reviewedActions,
    this.radiographRepository,
  });

  @override
  State<O046VisualOdontogramScreen> createState() => _O046VisualOdontogramScreenState();
}

class _O046VisualOdontogramScreenState extends State<O046VisualOdontogramScreen> {
  late int _selectedFdi;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _upperScrollController = ScrollController();
  final ScrollController _lowerScrollController = ScrollController();

  Map<String, dynamic>? _analysis;
  bool _isLoading = false;
  String _effectivePatientName = '';
  String? _searchFeedbackMessage;
  bool _isSearchWarning = false;

  // Secuencia anatómica FDI exacta según Figma y orientación radiográfica:
  // Arcada Superior: Cuadrante 1 (18 al 11) y Cuadrante 2 (21 al 28)
  static const List<int> upperTeeth = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
  // Arcada Inferior: Cuadrante 4 (48 al 41) y Cuadrante 3 (31 al 38)
  static const List<int> lowerTeeth = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];

  @override
  void initState() {
    super.initState();
    _selectedFdi = widget.initialToothFdi;
    _analysis = widget.radiographAnalysis;
    _effectivePatientName = (widget.patientName.isNotEmpty && widget.patientName != 'Paciente') ? widget.patientName : '';
    _resolvePatientName();

    final hasRadId = widget.radiographId != null && widget.radiographId!.isNotEmpty;
    final hasAnaId = widget.analysisId != null && widget.analysisId!.isNotEmpty;
    if (_analysis == null && (hasRadId || hasAnaId)) {
      _loadAnalysisFromRepository();
    } else if ((widget.imageUrl == null || widget.imageUrl!.isEmpty) &&
        (_analysis == null || _analysis!['image_url'] == null || (_analysis!['image_url'] as String).isEmpty)) {
      _loadAnalysisFromRepository();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSelectedTooth(_selectedFdi, animate: false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _upperScrollController.dispose();
    _lowerScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAnalysisFromRepository() async {
    setState(() => _isLoading = true);
    final repo = widget.radiographRepository ?? RadiographRepository();
    try {
      // 1. Identificador de radiografía prioritario del plan
      final targetRadId = (widget.radiographId != null && widget.radiographId!.isNotEmpty)
          ? widget.radiographId!
          : (widget.analysisId ?? '');

      if (_analysis == null && targetRadId.isNotEmpty) {
        try {
          final res = await repo.getRadiographAnalysis(targetRadId);
          if (mounted) {
            setState(() {
              _analysis = res;
            });
          }
        } catch (_) {}
      }

      // 2. Si _analysis aún es nulo y widget.analysisId es distinto a targetRadId, intentar fallback
      if (_analysis == null && widget.analysisId != null && widget.analysisId!.isNotEmpty && widget.analysisId != targetRadId) {
        try {
          final res2 = await repo.getRadiographAnalysis(widget.analysisId!);
          if (mounted) {
            setState(() {
              _analysis = res2;
            });
          }
        } catch (_) {}
      }

      // 3. Resolver la URL de la imagen si aún no está disponible
      String? currentUrl = widget.imageUrl ?? _analysis?['image_url'] ?? _analysis?['raw_image_url'];

      if (currentUrl == null || currentUrl.isEmpty) {
        final specificRadId = widget.radiographId ?? _analysis?['radiograph_id']?.toString();
        if (specificRadId != null && specificRadId.isNotEmpty) {
          try {
            final specificRad = await repo.getRadiographById(specificRadId);
            final specificUrl = specificRad?['image_url']?.toString();
            if (specificUrl != null && specificUrl.isNotEmpty && mounted) {
              setState(() {
                _analysis ??= {};
                _analysis!['image_url'] = specificUrl;
              });
              currentUrl = specificUrl;
            }
          } catch (_) {}
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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

  void _scrollToSelectedTooth(int fdi, {bool animate = true}) {
    const double itemWidth = 52.0;
    if (upperTeeth.contains(fdi)) {
      final idx = upperTeeth.indexOf(fdi);
      final target = (idx * itemWidth - 80.0).clamp(0.0, _upperScrollController.hasClients ? _upperScrollController.position.maxScrollExtent : 1000.0);
      if (_upperScrollController.hasClients) {
        if (animate) {
          _upperScrollController.animateTo(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        } else {
          _upperScrollController.jumpTo(target);
        }
      }
    } else if (lowerTeeth.contains(fdi)) {
      final idx = lowerTeeth.indexOf(fdi);
      final target = (idx * itemWidth - 80.0).clamp(0.0, _lowerScrollController.hasClients ? _lowerScrollController.position.maxScrollExtent : 1000.0);
      if (_lowerScrollController.hasClients) {
        if (animate) {
          _lowerScrollController.animateTo(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        } else {
          _lowerScrollController.jumpTo(target);
        }
      }
    }
  }

  void _onToothSelected(int fdi) {
    setState(() {
      _selectedFdi = fdi;
      _searchFeedbackMessage = null;
      _isSearchWarning = false;
    });
    _scrollToSelectedTooth(fdi, animate: true);
  }

  void _onSearchChanged(String value) {
    final clean = value.trim();
    if (clean.isEmpty) {
      setState(() {
        _searchFeedbackMessage = null;
        _isSearchWarning = false;
      });
      return;
    }

    final queryNum = int.tryParse(clean);
    if (queryNum == null) {
      setState(() {
        _searchFeedbackMessage = 'Introduce un número FDI válido (ej. 36)';
        _isSearchWarning = true;
      });
      return;
    }

    final isUpper = upperTeeth.contains(queryNum);
    final isLower = lowerTeeth.contains(queryNum);

    if (!isUpper && !isLower) {
      setState(() {
        _searchFeedbackMessage = 'Pieza $queryNum no pertenece a la dentición permanente FDI (11 a 48)';
        _isSearchWarning = true;
      });
      return;
    }

    final isDetected = _isToothIdentifiedByAi(queryNum);
    setState(() {
      _selectedFdi = queryNum;
      if (isDetected) {
        _searchFeedbackMessage = 'Pieza $queryNum localizada en el análisis de IA';
        _isSearchWarning = false;
      } else {
        _searchFeedbackMessage = 'Pieza $queryNum no identificada por IA (selección manual)';
        _isSearchWarning = true;
      }
    });

    _scrollToSelectedTooth(queryNum, animate: true);
  }

  List<dynamic> _getTeethList() {
    return List<dynamic>.from(
      _analysis?['teeth'] ??
      _analysis?['teeth_detections'] ?? []
    );
  }

  List<dynamic> _getCariesList() {
    final list = <dynamic>[];
    final seen = <String>{};

    void addAll(dynamic rawList) {
      if (rawList is List) {
        for (var item in rawList) {
          if (item is Map) {
            final id = item['caries_id']?.toString() ?? item['finding_id']?.toString() ?? item['id']?.toString() ?? '';
            final fdi = item['tooth_fdi']?.toString() ?? item['associated_fdi']?.toString() ?? item['tooth_number']?.toString() ?? item['fdi']?.toString() ?? '';
            final key = id.isNotEmpty ? id : 'fdi_$fdi';
            if (key.isNotEmpty && !seen.contains(key)) {
              seen.add(key);
              list.add(item);
            }
          }
        }
      }
    }

    addAll(_analysis?['caries_suspicions']);
    addAll(_analysis?['caries_detections']);
    addAll(_analysis?['caries']);
    addAll(_analysis?['caries_findings']);
    addAll(_analysis?['reviewed_findings']);
    addAll(_analysis?['findings_review']);
    addAll(_analysis?['manual_findings']);
    addAll(_analysis?['findings']);
    return list;
  }

  bool _isToothIdentifiedByAi(int fdi) {
    final teeth = _getTeethList();
    for (var t in teeth) {
      final raw = t['fdi'] ?? t['tooth_fdi'] ?? t['label'];
      if (raw != null && int.tryParse(raw.toString()) == fdi) {
        return true;
      }
    }
    return false;
  }

  bool _isFindingActive(Map<String, dynamic> c) {
    final cid = c['caries_id']?.toString() ?? c['finding_id']?.toString() ?? c['id']?.toString() ?? 'c';
    final action = c['action']?.toString();
    final visual = c['visual_status']?.toString();
    if (action == 'DISCARDED' || visual == 'DISCARDED') {
      return false; // Descartado no es hallazgo activo
    }
    final rev = widget.reviewedActions?[cid];
    if (rev != null && (rev['action'] == 'DISCARDED' || rev['visual_status'] == 'DISCARDED')) {
      return false;
    }
    return true; // PENDING, CONFIRMED o sin descartar son activos
  }

  bool _hasActiveFindingForTooth(int fdi) {
    final caries = _getCariesList();
    for (var c in caries) {
      final rawFdi = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'] ?? c['tooth_number'];
      if (rawFdi != null && int.tryParse(rawFdi.toString()) == fdi) {
        if (_isFindingActive(Map<String, dynamic>.from(c))) return true;
      }
    }
    return false;
  }

  Map<String, dynamic>? _getFindingForTooth(int fdi) {
    final caries = _getCariesList();
    for (var c in caries) {
      final rawFdi = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'] ?? c['tooth_number'];
      if (rawFdi != null && int.tryParse(rawFdi.toString()) == fdi) {
        if (_isFindingActive(Map<String, dynamic>.from(c))) return Map<String, dynamic>.from(c);
      }
    }
    return null;
  }

  void _openFocusedLandscapeViewer() {
    final effectiveUrl = widget.imageUrl ?? _analysis?['image_url'] ?? _analysis?['raw_image_url'];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => O046FocusedAiViewerScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          analysisId: widget.analysisId,
          imageUrl: effectiveUrl,
          selectedToothFdi: _selectedFdi,
          radiographAnalysis: _analysis,
          reviewedActions: widget.reviewedActions,
        ),
      ),
    );
  }

  void _handleRadiographTap(Offset localPos, Size containerSize) {
    final meta = _analysis?['image_metadata'];
    final imgW = (meta?['width'] as num?)?.toDouble() ?? 2048.0;
    final imgH = (meta?['height'] as num?)?.toDouble() ?? 1024.0;
    if (imgW <= 0 || imgH <= 0) return;

    final double scale = (containerSize.width / imgW < containerSize.height / imgH)
        ? (containerSize.width / imgW)
        : (containerSize.height / imgH);
    final double dispW = imgW * scale;
    final double dispH = imgH * scale;
    final double offsetX = (containerSize.width - dispW) / 2.0;
    final double offsetY = (containerSize.height - dispH) / 2.0;

    double toX(double normX) => offsetX + normX * dispW;
    double toY(double normY) => offsetY + normY * dispH;

    final teeth = _getTeethList();
    for (var t in teeth) {
      final norm = t['box_normalized'];
      if (norm != null) {
        final rect = Rect.fromLTRB(
          toX((norm['x1_norm'] as num).toDouble()),
          toY((norm['y1_norm'] as num).toDouble()),
          toX((norm['x2_norm'] as num).toDouble()),
          toY((norm['y2_norm'] as num).toDouble()),
        );
        // Margen de tolerancia táctil
        final expanded = rect.inflate(8.0);
        if (expanded.contains(localPos)) {
          final raw = t['fdi'] ?? t['tooth_fdi'] ?? t['label'];
          final fdi = int.tryParse(raw.toString());
          if (fdi != null) {
            _onToothSelected(fdi);
            return;
          }
        }
      }
    }
  }

  Widget _buildRadiographImage() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = const Color(0xFF0284C7);
    String? fullUrl = widget.imageUrl ?? _analysis?['image_url'] ?? _analysis?['raw_image_url'];

    if (_isLoading) {
      return Container(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        alignment: Alignment.center,
        child: CircularProgressIndicator(color: primaryColor),
      );
    }

    if (fullUrl == null || fullUrl.isEmpty) {
      return Container(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.broken_image_outlined, size: 36, color: Color(0xFF94A3B8)),
            const SizedBox(height: 8),
            const Text(
              'Imagen radiográfica no disponible',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('retry_load_radiograph_btn'),
              onPressed: _loadAnalysisFromRepository,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Reintentar', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      );
    }

    if (fullUrl.startsWith('assets/')) {
      return Image.asset(fullUrl, fit: BoxFit.contain);
    }
    fullUrl = ApiConfig.fullMediaUrl(fullUrl);

    return Image.network(
      fullUrl,
      headers: buildMediaAuthHeaders(fullUrl),
      fit: BoxFit.contain,
      errorBuilder: (ctx, error, stack) {
        return Container(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.broken_image_outlined, size: 36, color: Color(0xFF94A3B8)),
              const SizedBox(height: 8),
              const Text(
                'Error al cargar imagen radiográfica',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _loadAnalysisFromRepository,
                icon: const Icon(Icons.refresh, size: 14),
                label: const Text('Reintentar', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildToothCarouselItem(int fdi, bool isDark) {
    final isSelected = fdi == _selectedFdi;
    final hasActiveFinding = _hasActiveFindingForTooth(fdi);
    final isIdentified = _isToothIdentifiedByAi(fdi);

    // Colores según estados:
    Color bgColor;
    Color borderColor;
    Color textColor;
    double borderWidth = 1.0;

    if (isSelected) {
      bgColor = const Color(0xFF0284C7);
      borderColor = const Color(0xFF0284C7);
      textColor = Colors.white;
      borderWidth = 2.0;
    } else if (hasActiveFinding) {
      bgColor = isDark ? const Color(0xFF064E3B).withValues(alpha: 0.35) : const Color(0xFFDCFCE7);
      borderColor = const Color(0xFF16A34A);
      textColor = isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);
      borderWidth = 1.5;
    } else if (isIdentified) {
      bgColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    } else {
      // No identificada por IA
      bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
      borderColor = isDark ? const Color(0xFF334155).withValues(alpha: 0.5) : const Color(0xFFE2E8F0);
      textColor = isDark ? Colors.white38 : Colors.grey.shade400;
    }

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        key: Key('tooth_btn_$fdi'),
        onTap: () => _onToothSelected(fdi),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: borderWidth),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '$fdi',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.bold,
                  color: textColor,
                ),
              ),
              // Indicador secundario verde si está seleccionada y además tiene hallazgo activo
              if (isSelected && hasActiveFinding)
                Positioned(
                  top: 3,
                  right: 3,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.0),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegendDot(Color color, String text, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final subText = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final teethList = _getTeethList();
    final finding = _getFindingForTooth(_selectedFdi);
    final isSelectedIdentified = _isToothIdentifiedByAi(_selectedFdi);
    final toothName = DentalSpanishNomenclature.getToothName(_selectedFdi);

    final meta = _analysis?['image_metadata'];
    final double aspectRatio = ((meta?['aspect_ratio'] as num?)?.toDouble() ?? 2.0).clamp(1.5, 2.5);
    final double imgW = (meta?['width'] as num?)?.toDouble() ?? 2048.0;
    final double imgH = (meta?['height'] as num?)?.toDouble() ?? 1024.0;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: IconButton(
          key: const Key('odontogram_back_btn'),
          icon: Icon(Icons.arrow_back, color: textDark),
          onPressed: () => Navigator.pop(context, null),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Odontograma',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textDark),
            ),
            Text(
              'Seleccionar Pieza',
              style: TextStyle(fontSize: 12, color: subText),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ===============================================================
                  // B. BUSCADOR FDI
                  // ===============================================================
                  Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderCol),
                    ),
                    child: TextField(
                      key: const Key('odontogram_fdi_search_input'),
                      controller: _searchController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(fontSize: 14, color: textDark),
                      decoration: InputDecoration(
                        hintText: 'Buscar por número (ej. 36)',
                        hintStyle: TextStyle(fontSize: 13, color: isDark ? Colors.white38 : Colors.grey.shade400),
                        prefixIcon: Icon(Icons.search, size: 20, color: subText),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      onChanged: _onSearchChanged,
                    ),
                  ),

                  if (_searchFeedbackMessage != null) ...[
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        _searchFeedbackMessage!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _isSearchWarning ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // ===============================================================
                  // C. RADIOGRAFÍA PANORÁMICA CON MARCADORES INTERACTIVOS
                  // ===============================================================
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        AspectRatio(
                          aspectRatio: aspectRatio,
                          child: LayoutBuilder(
                            builder: (ctx, constraints) {
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: (details) => _handleRadiographTap(details.localPosition, constraints.biggest),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    _buildRadiographImage(),
                                    CustomPaint(
                                      painter: OdontogramRadiographPainter(
                                        teeth: teethList,
                                        selectedToothFdi: _selectedFdi,
                                        activeCariesToothFdis: {
                                          for (var c in _getCariesList())
                                            if (_isFindingActive(c))
                                              int.tryParse(c['associated_fdi']?.toString() ?? c['tooth_fdi']?.toString() ?? '') ?? -1
                                        }..remove(-1),
                                        imageWidth: imgW,
                                        imageHeight: imgH,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),

                        // Botón Ampliar (Esquina Superior Derecha)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: const Key('odontogram_expand_viewer_btn'),
                              onTap: _openFocusedLandscapeViewer,
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: const Color(0xCC0F172A),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white24, width: 0.8),
                                ),
                                child: const Icon(
                                  Icons.fullscreen,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),

                  // ===============================================================
                  // D. LEYENDA CLÍNICA
                  // ===============================================================
                  Center(
                    child: Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        _buildLegendDot(const Color(0xFF64748B), 'Sin hallazgo activo', isDark),
                        _buildLegendDot(const Color(0xFF16A34A), 'Hallazgo IA activo', isDark),
                        _buildLegendDot(const Color(0xFF0284C7), 'Selección actual', isDark),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ===============================================================
                  // 3. CARRUSEL MAXILAR SUPERIOR (18..11, 21..28)
                  // ===============================================================
                  Text(
                    'MAXILAR SUPERIOR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: subText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    controller: _upperScrollController,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: upperTeeth.map((tooth) => _buildToothCarouselItem(tooth, isDark)).toList(),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ===============================================================
                  // 4. CARRUSEL MANDÍBULA INFERIOR (48..41, 31..38)
                  // ===============================================================
                  Text(
                    'MANDÍBULA INFERIOR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: subText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    controller: _lowerScrollController,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: lowerTeeth.map((tooth) => _buildToothCarouselItem(tooth, isDark)).toList(),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ===============================================================
                  // 7. TARJETA INFERIOR DE PIEZA SELECCIONADA
                  // ===============================================================
                  Container(
                    key: const Key('odontogram_selected_tooth_card'),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderCol),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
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
                            Text(
                              'PIEZA SELECCIONADA',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                color: subText,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'FDI $_selectedFdi',
                                style: const TextStyle(
                                  color: Color(0xFF0284C7),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Diente $_selectedFdi · $toothName',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Detalles de hallazgo clínico o normalidad
                        if (finding != null) ...[
                          Builder(
                            builder: (ctx) {
                              final findingTitle = finding['procedure'] ??
                                  finding['name'] ??
                                  finding['finding_type'] ??
                                  finding['custom_description'] ??
                                  finding['condition'] ??
                                  'Caries Dental (YOLO11-Caries)';
                              final isManual = finding['source'] == 'MANUAL' ||
                                  finding['is_manual'] == true ||
                                  finding['action'] == 'MANUAL_ADDED' ||
                                  finding['caries_id']?.toString().startsWith('manual_') == true ||
                                  (finding['confidence'] == null && finding['box'] == null && finding['box_normalized'] == null);
                              final isConfirmed = finding['action'] == 'CONFIRMED' || finding['visual_status'] == 'ACCEPTED';
                              final badgeLabel = isManual
                                  ? 'Hallazgo Clínico (Manual)'
                                  : (isConfirmed ? 'Hallazgo Confirmado por Odontólogo' : 'Hallazgo IA Activo');
                              final badgeColor = isManual ? const Color(0xFFD97706) : const Color(0xFF16A34A);
                              final badgeBg = isManual
                                  ? (isDark ? const Color(0xFF78350F).withValues(alpha: 0.25) : const Color(0xFFFFFBEB))
                                  : (isDark ? const Color(0xFF064E3B).withValues(alpha: 0.25) : const Color(0xFFF0FDF4));
                              final badgeBorder = isManual ? const Color(0xFFFCD34D) : const Color(0xFF86EFAC);

                              return Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: badgeBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          isManual ? Icons.edit_note_rounded : Icons.warning_amber_rounded,
                                          size: 16,
                                          color: isManual ? const Color(0xFFD97706) : const Color(0xFFEA580C),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            findingTitle.toString(),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: isManual ? const Color(0xFFB45309) : const Color(0xFF15803D),
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        if (!isManual && finding['confidence'] != null)
                                          Text(
                                            'Conf: ${DentalSpanishNomenclature.formatConfidence((finding['confidence'] as num).toDouble())}',
                                            style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : const Color(0xFF166534)),
                                          )
                                        else if (isManual)
                                          Text(
                                            'Origen: Odontólogo',
                                            style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : const Color(0xFFB45309)),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: badgeColor.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: badgeColor, width: 0.8),
                                          ),
                                          child: Text(
                                            badgeLabel,
                                            style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            finding['severity'] != null ? '· Severidad ${finding['severity']}' : '· Requiere plan terapéutico',
                                            style: TextStyle(fontSize: 11, color: subText),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ] else if (isSelectedIdentified) ...[
                          Row(
                            children: [
                              const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF10B981)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Sin hallazgos patológicos detectados por IA para esta pieza.',
                                  style: TextStyle(fontSize: 12, color: subText),
                                ),
                              ),
                            ],
                          ),
                        ] else ...[
                          Row(
                            children: [
                              const Icon(Icons.info_outline, size: 16, color: Color(0xFF64748B)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'No identificada por IA en esta radiografía · Selección manual por odontólogo.',
                                  style: TextStyle(fontSize: 12, color: subText),
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 18),

                        // Botón Principal: Confirmar Selección
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            key: const Key('confirm_odontogram_selection_btn'),
                            onPressed: () => Navigator.pop(context, _selectedFdi),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 2,
                            ),
                            child: Text(
                              'Confirmar Selección (Pieza $_selectedFdi)',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}

/// Pintor para la radiografía panorámica en la pantalla de Odontograma
class OdontogramRadiographPainter extends CustomPainter {
  final List<dynamic> teeth;
  final int selectedToothFdi;
  final Set<int> activeCariesToothFdis;
  final double imageWidth;
  final double imageHeight;

  OdontogramRadiographPainter({
    required this.teeth,
    required this.selectedToothFdi,
    required this.activeCariesToothFdis,
    required this.imageWidth,
    required this.imageHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    double dispW = w;
    double dispH = h;
    double offsetX = 0.0;
    double offsetY = 0.0;

    if (imageWidth > 0 && imageHeight > 0) {
      final double scale = (w / imageWidth < h / imageHeight) ? (w / imageWidth) : (h / imageHeight);
      dispW = imageWidth * scale;
      dispH = imageHeight * scale;
      offsetX = (w - dispW) / 2.0;
      offsetY = (h - dispH) / 2.0;
    }

    double toX(double normX) => offsetX + normX * dispW;
    double toY(double normY) => offsetY + normY * dispH;

    for (var t in teeth) {
      final norm = t['box_normalized'];
      if (norm == null) continue;

      final rawFdi = t['fdi'] ?? t['tooth_fdi'] ?? t['label'];
      final fdi = int.tryParse(rawFdi?.toString() ?? '') ?? 0;
      if (fdi <= 0) continue;

      final rect = Rect.fromLTRB(
        toX((norm['x1_norm'] as num).toDouble()),
        toY((norm['y1_norm'] as num).toDouble()),
        toX((norm['x2_norm'] as num).toDouble()),
        toY((norm['y2_norm'] as num).toDouble()),
      );

      final isSelected = fdi == selectedToothFdi;
      final hasActiveFinding = activeCariesToothFdis.contains(fdi);

      // Pintar según estado
      if (isSelected) {
        final boxPaint = Paint()
          ..color = const Color(0xFF0284C7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;
        final fillPaint = Paint()
          ..color = const Color(0xFF0284C7).withValues(alpha: 0.22)
          ..style = PaintingStyle.fill;

        canvas.drawRect(rect, fillPaint);
        canvas.drawRect(rect, boxPaint);

        // Etiqueta destacada de pieza seleccionada
        _drawPill(
          canvas: canvas,
          text: '$fdi',
          center: Offset(rect.center.dx, rect.top - 8),
          bgColor: const Color(0xFF0284C7),
          textColor: Colors.white,
          hasIndicator: hasActiveFinding,
        );
      } else if (hasActiveFinding) {
        final boxPaint = Paint()
          ..color = const Color(0xFF16A34A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8;
        final fillPaint = Paint()
          ..color = const Color(0xFF16A34A).withValues(alpha: 0.16)
          ..style = PaintingStyle.fill;

        canvas.drawRect(rect, fillPaint);
        canvas.drawRect(rect, boxPaint);

        _drawPill(
          canvas: canvas,
          text: '$fdi',
          center: Offset(rect.center.dx, rect.top - 8),
          bgColor: const Color(0xFF16A34A),
          textColor: Colors.white,
          hasIndicator: false,
        );
      } else {
        // Pieza detectada sin hallazgo activo
        final boxPaint = Paint()
          ..color = const Color(0xFF64748B).withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;

        canvas.drawRect(rect, boxPaint);
      }
    }
  }

  void _drawPill({
    required Canvas canvas,
    required String text,
    required Offset center,
    required Color bgColor,
    required Color textColor,
    bool hasIndicator = false,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: textColor, fontSize: 10, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final pillW = textPainter.width + 8;
    final pillH = textPainter.height + 4;
    final pillRect = Rect.fromCenter(center: center, width: pillW, height: pillH);
    final pillRRect = RRect.fromRectAndRadius(pillRect, const Radius.circular(4));

    final paint = Paint()..color = bgColor;
    canvas.drawRRect(pillRRect, paint);
    textPainter.paint(canvas, Offset(center.dx - textPainter.width / 2, center.dy - textPainter.height / 2));

    if (hasIndicator) {
      final dotPaint = Paint()..color = const Color(0xFF22C55E);
      canvas.drawCircle(Offset(pillRect.right, pillRect.top), 3.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant OdontogramRadiographPainter oldDelegate) {
    return oldDelegate.selectedToothFdi != selectedToothFdi ||
        oldDelegate.teeth != teeth ||
        oldDelegate.activeCariesToothFdis != activeCariesToothFdis;
  }
}
