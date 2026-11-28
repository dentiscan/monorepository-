import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/patient_3d_model.dart';
import '../../data/patient_3d_repository.dart';
import '../widgets/longitudinal_progress_bar_widget.dart';
import '../widgets/tooth_3d_card_widget.dart';
import 'p050_buccal_evolution_modal.dart';
import 'p072_about_3d_view_modal.dart';

/// Pantalla P-020: Modelo Dental 3D Evolutivo del Paciente (Figma 1984:3883)
/// Presenta:
/// - Carrusel con perspectiva de profundidad (tarjeta principal al frente, laterales superpuestas detrás).
/// - Flechas integradas a los lados del carrusel.
/// - Rotación automática diferenciada: Arcada Superior hacia la DERECHA (>), Arcada Inferior hacia la IZQUIERDA (<).
/// - Vista clínica conjunta agregada de todos los planes pagados/habilitados del paciente simultáneamente.
/// - Colores de prioridad segmentados (50/50 o 33/33/33) en piezas con múltiples planes.
/// - Barra temporal colocada inmediatamente debajo del carrusel con fechas reales y selector de plan temporal.
/// - Botón circular verde Play/Pausa en la sección inferior de Progreso de Alineación.
/// - Sección "Ver Plan de Tratamiento" que lista todos los planes habilitados con identificadores de comprobante y enlace a P-015 (o reporte O-051 para odontólogo).
class P020Evolutionary3DModelScreen extends StatefulWidget {
  final String? patientId;
  final String? patientName;
  final bool isDentistView;
  final VoidCallback? onBack;
  final VoidCallback? onNavigateToPayments;
  final VoidCallback? onNavigateToScans;
  final VoidCallback? onNavigateToAppointments;
  final VoidCallback? onNavigateToClinic;
  final Patient3DRepository? repository;

  const P020Evolutionary3DModelScreen({
    super.key,
    this.patientId,
    this.patientName,
    this.isDentistView = false,
    this.onBack,
    this.onNavigateToPayments,
    this.onNavigateToScans,
    this.onNavigateToAppointments,
    this.onNavigateToClinic,
    this.repository,
  });

  @override
  State<P020Evolutionary3DModelScreen> createState() => _P020Evolutionary3DModelScreenState();
}

class _P020Evolutionary3DModelScreenState extends State<P020Evolutionary3DModelScreen>
    with SingleTickerProviderStateMixin {
  late Patient3DRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  String? _resolvedPatientName;

  bool _isUnlocked = false;
  List<PatientUnlockedPlanModel> _unlockedPlans = [];
  Map<int, ToothEvolutionItem> _aggregatedTeeth = {};
  final Map<int, ToothSeverity3D> _selectedToothSeverity = {};

  // Índice del plan seleccionado para la barra de tiempo longitudinal
  int _selectedTimelinePlanIndex = 0;

  // Maxilar seleccionado: 'S' para Superior, 'I' para Inferior
  String _selectedMaxilla = 'S';

  // 16 piezas adultas permanentes por arcada en orden FDI anatómico
  static const List<int> _superiorFDI = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
  static const List<int> _inferiorFDI = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];

  // Control de posición y profundidad del carrusel
  double _carouselPosition = 0.0;
  int _focusedIndex = 0;

  // Control de reproducción automática de rotación
  bool _isPlaying = true;
  Timer? _autoPlayTimer;
  AnimationController? _animController;
  Animation<double>? _animPosition;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? Patient3DRepository();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _load3DModel();
  }

  @override
  void didUpdateWidget(covariant P020Evolutionary3DModelScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientId != widget.patientId || oldWidget.repository != widget.repository) {
      if (widget.repository != null) {
        _repository = widget.repository!;
      }
      _load3DModel();
    }
  }

  @override
  void dispose() {
    _stopAutoPlay();
    _animController?.dispose();
    super.dispose();
  }

  Future<void> _load3DModel() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _unlockedPlans = [];
      _aggregatedTeeth = {};
      _selectedToothSeverity.clear();
      _selectedTimelinePlanIndex = 0;
    });

    try {
      final res = await _repository.fetchEvolutionary3DModel(patientId: widget.patientId);
      final unlocked = res['unlocked'] == true;
      final plans = (res['plans'] as List<PatientUnlockedPlanModel>?) ?? [];
      final aggTeeth = (res['aggregated_teeth'] as Map<int, ToothEvolutionItem>?) ?? {};
      final bName = res['patient_name'] as String?;

      setState(() {
        _resolvedPatientName = (widget.patientName != null && widget.patientName!.trim().isNotEmpty)
            ? widget.patientName
            : (bName != null && bName.trim().isNotEmpty ? bName : null);
        _isUnlocked = unlocked && plans.isNotEmpty;
        _unlockedPlans = plans;
        _aggregatedTeeth = aggTeeth;
        _selectedTimelinePlanIndex = 0;
        _isLoading = false;
      });

      if (_isUnlocked) {
        _startAutoPlay();
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  void _startAutoPlay() {
    _stopAutoPlay();
    if (!_isPlaying) return;

    _autoPlayTimer = Timer.periodic(const Duration(milliseconds: 3200), (timer) {
      if (!mounted) return;

      // Rotación por arcada (Requisito 3):
      // Superior: avanza visualmente a la DERECHA (decrementa offset continuo o rota a la derecha)
      // Inferior: avanza visualmente a la IZQUIERDA (incrementa offset continuo o rota a la izquierda)
      final step = _selectedMaxilla == 'S' ? -1 : 1;
      _animateToStep(step);
    });
  }

  void _stopAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
  }

  void _togglePlayPause() {
    setState(() {
      _isPlaying = !_isPlaying;
    });
    if (_isPlaying) {
      _startAutoPlay();
    } else {
      _stopAutoPlay();
    }
  }

  void _animateToStep(int step) {
    if (!mounted || _animController == null) return;
    final currentList = _selectedMaxilla == 'S' ? _superiorFDI : _inferiorFDI;
    final targetPos = _carouselPosition + step;
    final startPos = _carouselPosition;

    _animController!.stop();
    _animController!.reset();
    _animPosition = Tween<double>(begin: startPos, end: targetPos).animate(
      CurvedAnimation(parent: _animController!, curve: Curves.easeInOutCubic),
    )..addListener(() {
        if (!mounted) return;
        setState(() {
          _carouselPosition = _animPosition!.value;
          final normalized = (_carouselPosition.round() % currentList.length + currentList.length) % currentList.length;
          _focusedIndex = normalized;
        });
      });

    _animController!.forward();
  }

  void _manualNext() {
    _stopAutoPlay();
    // Botón siguiente (flecha derecha): avanza hacia la derecha
    _animateToStep(1);
  }

  void _manualPrevious() {
    _stopAutoPlay();
    // Botón anterior (flecha izquierda): retrocede hacia la izquierda
    _animateToStep(-1);
  }

  void _onMaxillaChanged(String newMaxilla) {
    if (_selectedMaxilla == newMaxilla) return;
    setState(() {
      _selectedMaxilla = newMaxilla;
      _carouselPosition = 0.0;
      _focusedIndex = 0;
    });
    if (_isPlaying) {
      _startAutoPlay();
    }
  }

  void _onTimelinePlanChanged(int index) {
    if (_selectedTimelinePlanIndex == index) return;
    setState(() {
      _selectedTimelinePlanIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          widget.isDentistView
              ? (_resolvedPatientName != null ? 'Modelo 3D · $_resolvedPatientName' : 'Modelo Dental 3D del Paciente')
              : 'Modelo Dental 3D Evolutivo',
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
        ),
        backgroundColor: cardBg,
        foregroundColor: textPrimary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (widget.onBack != null) {
              widget.onBack!();
            } else if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else if (widget.isDentistView && widget.patientId != null) {
              context.go('/patients/${widget.patientId}');
            }
          },
        ),
        actions: [
          IconButton(
            tooltip: 'Sobre la vista 3D',
            icon: const Icon(Icons.help_outline_rounded, color: Color(0xFF0284C7)),
            onPressed: () {
              _stopAutoPlay();
              P072About3DViewModal.show(context).then((_) {
                if (_isPlaying) _startAutoPlay();
              });
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorView(textPrimary, textSecondary)
              : !_isUnlocked
                  ? _buildLockedView(context, isDark, cardBg, borderCol, textPrimary, textSecondary)
                  : _buildUnlocked3DView(context, isDark, cardBg, borderCol, textPrimary, textSecondary),
    );
  }

  Widget _buildErrorView(Color textPrimary, Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFEF4444)),
            const SizedBox(height: 14),
            Text(
              'No se pudo cargar el Modelo 3D',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'Error desconocido',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: textSecondary),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: _load3DModel,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
              ),
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLockedView(
    BuildContext context,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    if (widget.isDentistView) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 30),
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderCol),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.view_in_ar_outlined,
                      size: 52,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Sin Planes Clínicos Habilitados',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Este paciente no cuenta actualmente con planes de tratamiento aprobados con pago confirmado o cuotas activas para generar la evolución dental 3D.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        if (widget.onBack != null) {
                          widget.onBack!();
                        } else if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        } else if (widget.patientId != null) {
                          context.go('/patients/${widget.patientId}');
                        }
                      },
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Volver al Perfil Clínico'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textPrimary,
                        side: BorderSide(color: borderCol),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 30),
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderCol),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_clock_rounded,
                    size: 52,
                    color: Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Modelo 3D Evolutivo Bloqueado',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'El Modelo 3D Evolutivo se desbloquea únicamente cuando cuentas con un plan de tratamiento aprobado con pago confirmado o cuotas activas.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (widget.isDentistView && widget.patientId != null && widget.patientId!.isNotEmpty) {
                        context.push(
                          '/chat/${widget.patientId}',
                          extra: {
                            'patient_name': widget.patientName,
                            'current_user_role': 'DENTIST',
                          },
                        );
                      } else {
                        final pid = widget.patientId;
                        if (pid != null && pid.isNotEmpty) {
                          context.push(
                            '/chat/$pid',
                            extra: {
                              'patient_name': widget.patientName,
                              'current_user_role': 'PATIENT',
                            },
                          );
                        } else {
                          context.push('/patient/chat');
                        }
                      }
                    },
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text(widget.isDentistView ? 'Ir al Chat con el Paciente' : 'Ir al Chat con tu Odontólogo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      if (widget.onNavigateToPayments != null) {
                        widget.onNavigateToPayments!();
                      } else {
                        context.push('/patient/payments');
                      }
                    },
                    icon: const Icon(Icons.payment_rounded),
                    label: const Text('Ir a Planes y Pagos'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderCol),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Vista interactiva principal del Modelo 3D Evolutivo (P-020)
  Widget _buildUnlocked3DView(
    BuildContext context,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    final currentFdiList = _selectedMaxilla == 'S' ? _superiorFDI : _inferiorFDI;
    final focusedFdi = currentFdiList[_focusedIndex.clamp(0, currentFdiList.length - 1)];

    // Obtener la pieza desde la vista conjunta agregada (todos los planes)
    final focusedTooth = _aggregatedTeeth[focusedFdi] ??
        ToothEvolutionItem(
          fdi: focusedFdi,
          anatomicalName: 'Pieza $focusedFdi',
          maxilla: _selectedMaxilla,
          condition: 'Sin hallazgos activos registrados',
        );

    // Plan activo para la barra temporal longitudinal
    final timelinePlan = _unlockedPlans[_selectedTimelinePlanIndex.clamp(0, _unlockedPlans.length - 1)];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Selector de Maxilar: Arcada Superior (16) vs Arcada Inferior (16)
          Row(
            children: [
              Expanded(
                child: _buildMaxillaTab(
                  label: 'Arcada Superior (16)',
                  isSelected: _selectedMaxilla == 'S',
                  color: const Color(0xFF0284C7),
                  onTap: () => _onMaxillaChanged('S'),
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMaxillaTab(
                  label: 'Arcada Inferior (16)',
                  isSelected: _selectedMaxilla == 'I',
                  color: const Color(0xFF7C3AED),
                  onTap: () => _onMaxillaChanged('I'),
                  isDark: isDark,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // 2. Zona del Carrusel con perspectiva de profundidad y flechas laterales integradas
          // Flecha Izquierda — Carrusel con profundidad superpuesta — Flecha Derecha
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Flecha Izquierda integrada
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 22),
                tooltip: 'Pieza anterior',
                color: isDark ? Colors.white70 : const Color(0xFF334155),
                onPressed: _manualPrevious,
              ),

              // Carrusel de perspectiva superpuesta
              Expanded(
                child: SizedBox(
                  height: 240,
                  child: _buildDepthCarousel(currentFdiList, isDark),
                ),
              ),

              // Flecha Derecha integrada
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 22),
                tooltip: 'Pieza siguiente',
                color: isDark ? Colors.white70 : const Color(0xFF334155),
                onPressed: _manualNext,
              ),
            ],
          ),

          const SizedBox(height: 6),

          // 3. Identificación de la arcada y pieza actualmente en el centro
          Center(
            child: Column(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _selectedMaxilla == 'S'
                            ? const Color(0xFF0284C7).withValues(alpha: 0.15)
                            : const Color(0xFF7C3AED).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _selectedMaxilla == 'S' ? 'Maxilar Superior' : 'Mandíbula Inferior',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: _selectedMaxilla == 'S' ? const Color(0xFF0284C7) : const Color(0xFF7C3AED),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'FDI: Pieza $focusedFdi',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  focusedTooth.anatomicalName,
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Barra Temporal: Colocada INMEDIATAMENTE DEBAJO del carrusel (Requisito 7)
          // Selector de plan temporal (si hay más de 1) para consultar su duración sin alterar las piezas
          if (_unlockedPlans.length > 1) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Seguimiento Temporal por Plan:',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textSecondary),
                ),
                Text(
                  '(${_unlockedPlans.length} planes habilitados)',
                  style: TextStyle(fontSize: 10, color: textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _unlockedPlans.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final p = _unlockedPlans[idx];
                  final isSelected = idx == _selectedTimelinePlanIndex;
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${p.receiptLabel} (${p.durationFormatted})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected
                            ? Colors.white
                            : (isDark ? Colors.white70 : const Color(0xFF334155)),
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: const Color(0xFF0284C7),
                    backgroundColor: cardBg,
                    side: BorderSide(color: isSelected ? const Color(0xFF0284C7) : borderCol),
                    onSelected: (val) {
                      if (val) _onTimelinePlanChanged(idx);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Barra Longitudinal de Progreso con fechas reales y cálculo estricto de calendario
          LongitudinalProgressBarWidget(
            totalMonths: timelinePlan.totalMonths,
            elapsedMonths: timelinePlan.elapsedMonths,
            durationFormatted: timelinePlan.durationFormatted,
            temporalStatusLabel: timelinePlan.temporalStatusLabel,
            completedProcedures: timelinePlan.completedProceduresCount,
            totalProcedures: timelinePlan.totalProceduresCount,
          ),

          const SizedBox(height: 18),

          // 5. Sección Inferior: Progreso de Alineación / Seguimiento Clínico (Requisito 5)
          // Botón circular Play/Pausa reubicado a la derecha de esta cabecera
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Progreso de Alineación',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Seguimiento clínico por pieza dental',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),

              // Botón Circular Verde Play/Pausa (Figma P-020)
              InkWell(
                onTap: _togglePlayPause,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981), // Verde Figma oficial
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Tarjeta de tratamientos y observaciones clínicas de la pieza seleccionada
          _buildToothClinicalCard(
            context,
            focusedTooth,
            timelinePlan,
            isDark,
            cardBg,
            borderCol,
            textPrimary,
            textSecondary,
          ),

          const SizedBox(height: 22),

          // 6. Sección: "Ver Plan de Tratamiento" (Requisito 13)
          // Muestra TODOS los planes clínicos pagados o financieramente habilitados
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Ver Plan de Tratamiento',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_unlockedPlans.length} planes habilitados',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0284C7),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Lista vertical dinámica con todos los planes pagados/habilitados del paciente
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _unlockedPlans.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, idx) {
              final plan = _unlockedPlans[idx];
              return _buildPlanCardItem(
                context,
                plan,
                isDark,
                cardBg,
                borderCol,
                textPrimary,
                textSecondary,
              );
            },
          ),

          const SizedBox(height: 28),
        ],
      ),
    );
  }

  /// Construye el carrusel de tarjetas con perspectiva de profundidad y orden z correcto
  Widget _buildDepthCarousel(List<int> fdiList, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final centerX = w / 2;
        const cardBaseWidth = 165.0;
        const cardBaseHeight = 215.0;
        const spacing = 95.0;

        // Calcular la distancia de cada tarjeta al centro
        final List<Map<String, dynamic>> visibleCards = [];
        final count = fdiList.length;

        for (int i = 0; i < count; i++) {
          double diff = (i - _carouselPosition) % count;
          if (diff > count / 2) diff -= count;
          if (diff < -count / 2) diff += count;

          // Renderizar tarjetas en un rango visible de [-2.6, 2.6]
          if (diff.abs() <= 2.6) {
            final scale = (1.0 - diff.abs() * 0.18).clamp(0.62, 1.0);
            final opacity = (1.0 - diff.abs() * 0.22).clamp(0.20, 1.0);
            final offsetX = centerX + diff * spacing * (1.0 - diff.abs() * 0.12);

            visibleCards.add({
              'index': i,
              'fdi': fdiList[i],
              'diff': diff,
              'diffAbs': diff.abs(),
              'scale': scale,
              'opacity': opacity,
              'offsetX': offsetX,
            });
          }
        }

        // Orden de pintado (Depth Sort): Las tarjetas con mayor distancia al centro se pintan primero
        // La tarjeta central (diffAbs cercana a 0) se pinta AL FINAL para que quede EN PRIMER PLANO
        visibleCards.sort((a, b) => (b['diffAbs'] as double).compareTo(a['diffAbs'] as double));

        return GestureDetector(
          onHorizontalDragStart: (_) => _stopAutoPlay(),
          onHorizontalDragUpdate: (details) {
            setState(() {
              _carouselPosition -= details.primaryDelta! / spacing;
              final normalized = (_carouselPosition.round() % count + count) % count;
              _focusedIndex = normalized;
            });
          },
          onHorizontalDragEnd: (details) {
            // Ajustar al índice entero más cercano
            final target = _carouselPosition.roundToDouble();
            _animateToPosition(target);
            if (_isPlaying) {
              _startAutoPlay();
            }
          },
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: visibleCards.map((c) {
              final idx = c['index'] as int;
              final fdi = c['fdi'] as int;
              final scale = c['scale'] as double;
              final opacity = c['opacity'] as double;
              final offsetX = c['offsetX'] as double;
              final isFocused = idx == _focusedIndex;

              final tooth = _aggregatedTeeth[fdi] ??
                  ToothEvolutionItem(
                    fdi: fdi,
                    anatomicalName: 'Pieza $fdi',
                    maxilla: _selectedMaxilla,
                    condition: 'Sin hallazgos activos registrados',
                  );

              return Positioned(
                left: offsetX - (cardBaseWidth * scale) / 2,
                top: (h - cardBaseHeight * scale) / 2,
                width: cardBaseWidth * scale,
                height: cardBaseHeight * scale,
                child: Opacity(
                  opacity: opacity,
                  child: Tooth3DCardWidget(
                    tooth: tooth,
                    isSelected: isFocused,
                    overrideSeverity: _selectedToothSeverity[tooth.fdi],
                    isTest: widget.repository?.isTest == true,
                    onTap: () {
                      _stopAutoPlay();
                      if (isFocused) {
                        // Tocar la tarjeta frontal abre el modal P-050
                        P050BuccalEvolutionModal.show(
                          context,
                          tooth: tooth,
                          planId: _unlockedPlans.isNotEmpty ? _unlockedPlans.first.planId : '',
                          budgetId: _unlockedPlans.isNotEmpty ? _unlockedPlans.first.id : '',
                          patientId: widget.patientId ?? '',
                          isDentistView: widget.isDentistView,
                        ).then((_) {
                          if (_isPlaying) _startAutoPlay();
                        });
                      } else {
                        // Tocar una tarjeta lateral la trae al centro
                        _animateToPosition(idx.toDouble());
                      }
                    },
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  void _animateToPosition(double target) {
    if (!mounted || _animController == null) return;
    final currentList = _selectedMaxilla == 'S' ? _superiorFDI : _inferiorFDI;
    final start = _carouselPosition;

    _animController!.stop();
    _animController!.reset();
    _animPosition = Tween<double>(begin: start, end: target).animate(
      CurvedAnimation(parent: _animController!, curve: Curves.easeOutCubic),
    )..addListener(() {
        if (!mounted) return;
        setState(() {
          _carouselPosition = _animPosition!.value;
          final normalized = (_carouselPosition.round() % currentList.length + currentList.length) % currentList.length;
          _focusedIndex = normalized;
        });
      });

    _animController!.forward();
  }

  Widget _buildMaxillaTab({
    required String label,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? color
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  /// Tarjeta con tratamientos y diagnósticos clínicos de la pieza seleccionada (soporta múltiples planes)
  Widget _buildToothClinicalCard(
    BuildContext context,
    ToothEvolutionItem tooth,
    PatientUnlockedPlanModel plan,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    final severityColor = tooth.getSeverityColor(isDark);
    final multiColors = tooth.getMultiPriorityColors(isDark);
    final primaryPrioColor = multiColors.first;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: tooth.hasFindings ? primaryPrioColor.withValues(alpha: 0.6) : borderCol,
          width: tooth.hasFindings ? 1.6 : 1.0,
        ),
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
          // Cabecera: Pieza FDI y Botón Detalle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: tooth.hasFindings ? severityColor : Colors.grey,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Pieza ${tooth.fdi} · ${tooth.anatomicalName}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () {
                  _stopAutoPlay();
                  P050BuccalEvolutionModal.show(
                    context,
                    tooth: tooth,
                    planId: plan.planId,
                    budgetId: plan.id,
                    patientId: widget.patientId ?? '',
                    isDentistView: widget.isDentistView,
                  ).then((_) {
                    if (_isPlaying) _startAutoPlay();
                  });
                },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('P-050', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                    SizedBox(width: 2),
                    Icon(Icons.open_in_new_rounded, size: 14, color: Color(0xFF0284C7)),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Chips de Severidad e Indicador de Prioridades
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (tooth.planEntries.length > 1) ...[
                for (final e in tooth.planEntries) ...[
                  InkWell(
                    key: Key('p020_select_severity_${tooth.fdi}_${e.planShortId}'),
                    onTap: () {
                      setState(() {
                        _selectedToothSeverity[tooth.fdi] = e.severity;
                      });
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: (_selectedToothSeverity[tooth.fdi] ?? tooth.severity) == e.severity
                            ? e.getPriorityColor().withValues(alpha: 0.28)
                            : e.getPriorityColor().withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: (_selectedToothSeverity[tooth.fdi] ?? tooth.severity) == e.severity
                              ? e.getPriorityColor()
                              : e.getPriorityColor().withValues(alpha: 0.4),
                          width: (_selectedToothSeverity[tooth.fdi] ?? tooth.severity) == e.severity ? 1.6 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if ((_selectedToothSeverity[tooth.fdi] ?? tooth.severity) == e.severity) ...[
                            Icon(Icons.check_circle_rounded, size: 12, color: e.getPriorityColor()),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            '${e.severityLabel} · Plan #${e.planShortId} (${e.priority})',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: e.getPriorityColor(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ] else if (tooth.hasFindings) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: severityColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: severityColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    tooth.severityLabel,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: severityColor),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: primaryPrioColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tooth.priorityLabel,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primaryPrioColor),
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white12 : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'D0 · Sin hallazgo activo',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textSecondary),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 10),

          // Lista de procedimientos si hay múltiples planes
          if (tooth.planEntries.length > 1) ...[
            for (final entry in tooth.planEntries) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 3),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: entry.getPriorityColor(),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '[Plan #${entry.planShortId} v${entry.planVersion}] ${entry.treatmentName ?? entry.condition}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textPrimary),
                          ),
                          Text(
                            entry.dentistNotes,
                            style: TextStyle(fontSize: 11, color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ] else ...[
            Text(
              tooth.hasFindings
                  ? '${tooth.condition}: ${tooth.treatmentName ?? "Tratamiento planificado"}'
                  : 'Pieza dental sana en la valoración clínica vigente.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tooth.dentistNotes,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Tarjeta de plan clínico habilitado dentro de "Ver Plan de Tratamiento"
  Widget _buildPlanCardItem(
    BuildContext context,
    PatientUnlockedPlanModel plan,
    bool isDark,
    Color cardBg,
    Color borderCol,
    Color textPrimary,
    Color textSecondary,
  ) {
    final isPaid = plan.paymentStatus == 'PAID';
    final badgeColor = isPaid ? const Color(0xFF10B981) : const Color(0xFF0284C7);

    return InkWell(
      key: Key('p020_plan_card_${plan.planId}'),
      onTap: () {
        _stopAutoPlay();
        if (widget.isDentistView) {
          final pid = widget.patientId ?? '';
          if (pid.isNotEmpty && plan.id.isNotEmpty) {
            final planItems = <Map<String, dynamic>>[];
            for (final t in plan.teeth.values) {
              if (t.hasFindings || (t.treatmentName != null && t.treatmentName!.isNotEmpty)) {
                planItems.add({
                  'id': t.fdi.toString(),
                  'procedure_name': t.treatmentName ?? t.condition,
                  'tooth_fdi': t.fdi,
                  'severity': t.severity.name.toUpperCase(),
                  'unit_price': 0.0,
                  'subtotal': 0.0,
                  'notes': t.dentistNotes,
                  'status': t.clinicalStatus,
                });
              }
            }
            for (final g in plan.generalProcedures) {
              planItems.add(g);
            }

            context.push(
              '/patients/$pid/treatment-plan/${plan.planId}',
              extra: {
                'patient_id': pid,
                'patient_name': _resolvedPatientName ?? widget.patientName ?? 'Paciente',
                'plan_id': plan.planId,
                'version': plan.version,
                'total_amount': plan.totalAmount,
                'budgetId': plan.id,
                'title': plan.title,
                'treatmentDurationValue': plan.durationValue,
                'treatmentDurationUnit': plan.durationUnit,
                'treatmentDurationFormatted': plan.durationFormatted,
                'clinicName': plan.clinicName,
                'items': planItems,
              },
            );
          }
        } else {
          context.push('/patient/recovery', extra: {
            'patient_id': widget.patientId ?? '',
            'patient_name': _resolvedPatientName ?? widget.patientName ?? 'Paciente',
            'plan_id': plan.planId,
            'version': plan.version,
            'total_amount': plan.totalAmount,
            'budgetId': plan.id,
            'title': plan.title,
          });
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.assignment_turned_in_rounded, color: badgeColor, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        plan.receiptLabel,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          plan.statusBadgeLabel,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${plan.title} · Duración: ${plan.durationFormatted}',
                    style: TextStyle(fontSize: 11.5, color: textSecondary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Total: S/ ${plan.totalAmount.toStringAsFixed(2)} | Pagado: S/ ${plan.paidAmount.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isPaid ? const Color(0xFF10B981) : const Color(0xFF0284C7),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }
}
