// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../../../core/constants/app_colors.dart';
import '../../appointments/data/appointment_repository.dart';
import '../../communications/data/communication_repository.dart';
import '../../finances/data/patient_payment_repository.dart';
import 'p066_slot_occupied_screen.dart';
import 'p067_appointment_confirmed_screen.dart';

/// P-024: Agendar y Pagar (Figma Nodo 1984-47741)
/// Permite al paciente seleccionar fecha, horario de 60 minutos y método de pago (Yape o Tarjeta)
/// para confirmar y pagar su Orden Clínica Inicial de Radiografía Panorámica.
class P024ScheduleAndPayScreen extends StatefulWidget {
  final String orderId;
  final String? patientId;
  final String? patientName;
  final double initialAmount;
  final String? clinicName;
  final AppointmentRepository? appointmentRepository;
  final CommunicationRepository? communicationRepository;
  final PatientPaymentRepository? paymentRepository;

  const P024ScheduleAndPayScreen({
    super.key,
    required this.orderId,
    this.patientId,
    this.patientName,
    this.initialAmount = 60.0,
    this.clinicName = 'Clínica Dental Controlada QA',
    this.appointmentRepository,
    this.communicationRepository,
    this.paymentRepository,
  });

  @override
  State<P024ScheduleAndPayScreen> createState() => _P024ScheduleAndPayScreenState();
}

class _P024ScheduleAndPayScreenState extends State<P024ScheduleAndPayScreen> {
  late final AppointmentRepository _apptRepo;
  late final CommunicationRepository _commRepo;
  late final PatientPaymentRepository _payRepo;

  double _amount = 60.0;
  String _orderNumber = 'ORD';
  String _orderStatus = 'PENDIENTE';
  bool _isLoadingOrder = true;

  // Fechas y Horarios
  late List<DateTime> _availableDates;
  int _selectedDateIndex = 0;
  List<Map<String, dynamic>> _slots = [];
  bool _isLoadingSlots = false;
  String? _selectedSlotTime; // e.g. "10:00"

  // Métodos de pago (Yape vs Card)
  String _selectedPaymentMethod = 'YAPE'; // "YAPE" or "CARD"
  List<PatientPaymentMethod> _paymentMethods = [];
  bool _isLoadingPaymentMethods = false;

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _apptRepo = widget.appointmentRepository ?? AppointmentRepository();
    _commRepo = widget.communicationRepository ?? CommunicationRepository();
    _payRepo = widget.paymentRepository ?? PatientPaymentRepository();

    _amount = widget.initialAmount;

    // Generar próximos 14 días a partir de hoy
    final now = DateTime.now();
    _availableDates = List.generate(14, (i) => now.add(Duration(days: i + 1)));

    _loadOrderDetails();
    _loadPaymentMethods();
    _loadSlotsForDate(_availableDates[_selectedDateIndex]);
  }

  Future<void> _loadOrderDetails() async {
    try {
      final order = await _commRepo.getClinicalOrder(widget.orderId);
      if (mounted) {
        setState(() {
          _amount = order.amount;
          _orderNumber = order.orderNumber;
          _orderStatus = order.status;
          _isLoadingOrder = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingOrder = false);
      }
    }
  }

  Future<void> _loadPaymentMethods() async {
    setState(() => _isLoadingPaymentMethods = true);
    try {
      final res = await _payRepo.fetchPaymentMethods();
      if (mounted) {
        setState(() {
          _paymentMethods = (res['methods'] as List<PatientPaymentMethod>? ?? []);
          _isLoadingPaymentMethods = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingPaymentMethods = false);
      }
    }
  }

  Future<void> _loadSlotsForDate(DateTime date) async {
    setState(() {
      _isLoadingSlots = true;
      _slots = [];
      _selectedSlotTime = null;
      _errorMessage = null;
    });

    final dateStr = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

    try {
      final res = await _apptRepo.getAvailableSlots(
        appointmentDate: dateStr,
        durationMinutes: 60, // Estrictamente 60 minutos
      );

      if (mounted) {
        setState(() {
          _slots = res.where((s) => s['is_available'] != false && s['available'] != false).toList();
          _isLoadingSlots = false;
          if (_slots.isNotEmpty) {
            _selectedSlotTime = _slots.first['start_time']?.toString() ?? _slots.first['time']?.toString();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingSlots = false;
          _errorMessage = 'No se pudieron cargar los horarios para esta fecha';
        });
      }
    }
  }

  PatientPaymentMethod? get _linkedYape {
    try {
      return _paymentMethods.firstWhere((m) => m.isYape);
    } catch (_) {
      return null;
    }
  }

  PatientPaymentMethod? get _linkedCard {
    try {
      return _paymentMethods.firstWhere((m) => m.isCard);
    } catch (_) {
      return null;
    }
  }

  String _formatSlotDisplay(String raw) {
    if (raw.length >= 5) {
      final start = raw.substring(0, 5);
      final parts = start.split(':');
      final h = int.tryParse(parts[0]) ?? 0;
      final m = parts[1];
      final endH = (h + 1) % 24;
      return '$start – ${endH.toString().padLeft(2, '0')}:$m';
    }
    return raw;
  }

  String _formatDateShort(DateTime dt) {
    const days = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    const months = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Set', 'Oct', 'Nov', 'Dic'];
    final dayName = days[dt.weekday - 1];
    final mName = months[dt.month - 1];
    return '$dayName ${dt.day} $mName';
  }

  Future<void> _handleConfirmAndPay() async {
    if (_selectedSlotTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor selecciona un horario disponible.')),
      );
      return;
    }

    final selectedDate = _availableDates[_selectedDateIndex];
    final dateStr = '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';

    // Calcular end_time (60 minutos)
    final sParts = _selectedSlotTime!.split(':');
    final sH = int.tryParse(sParts[0]) ?? 9;
    final sM = sParts.length > 1 ? sParts[1] : '00';
    final eH = (sH + 1) % 24;
    final endTimeStr = '${eH.toString().padLeft(2, '0')}:$sM';

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final res = await _commRepo.payAndScheduleOrder(
        widget.orderId,
        appointmentDate: dateStr,
        startTime: _selectedSlotTime!,
        endTime: endTimeStr,
        paymentMethod: _selectedPaymentMethod,
        yapePhone: _linkedYape?.phoneNumber ?? '987654321',
        cardLastFour: _linkedCard?.lastFour ?? '4242',
        cardBrand: _linkedCard?.brand ?? 'Visa',
        notes: 'Pago Orden Clínica: Radiografía Panorámica',
      );

      if (!mounted) return;

      // Navegar a P-067 Cita Confirmada
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (ctx) => P067AppointmentConfirmedScreen(
            date: _formatDateShort(selectedDate),
            time: '$_selectedSlotTime – $endTimeStr (60 min)',
            reason: 'Radiografía Panorámica',
            status: 'Confirmada',
            clinicName: widget.clinicName ?? 'Clínica Dental Controlada QA',
            orderNumber: res['order_number']?.toString() ?? _orderNumber,
            amount: _amount,
          ),
        ),
      );
    } on DioException catch (dioErr) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (dioErr.response?.statusCode == 409) {
        // Conflicto de horario: abrir P-066
        final action = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            builder: (ctx) => P066SlotOccupiedScreen(
              requestedDate: _formatDateShort(selectedDate),
              requestedTime: '$_selectedSlotTime – $endTimeStr',
              reason: 'Radiografía Panorámica',
            ),
          ),
        );

        // Recargar horarios disponibles tras el conflicto
        _loadSlotsForDate(selectedDate);

        if (action == 'CALENDAR') {
          // El usuario desea revisar otra fecha
          setState(() => _selectedSlotTime = null);
        }
      } else {
        final detail = dioErr.response?.data?['detail'] ?? dioErr.message;
        setState(() => _errorMessage = detail.toString());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF0284C7);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Agendar y Pagar',
              style: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              'Paso 1: Evaluación Inicial',
              style: TextStyle(color: textSecondary, fontSize: 12),
            ),
          ],
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Resumen de Orden Figma P-024
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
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
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'ORDEN CLÍNICA INICIAL',
                              style: TextStyle(color: Color(0xFF0369A1), fontSize: 10.5, fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_isLoadingOrder)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else if (_orderStatus == 'PAGADA')
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'PAGADA',
                              style: TextStyle(color: Color(0xFF15803D), fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          )
                        else
                          Text(
                            _orderNumber,
                            style: TextStyle(color: textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Radiografía Panorámica',
                      style: TextStyle(color: textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.clinicName ?? 'Clínica Dental Controlada QA',
                      style: TextStyle(color: textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    Divider(color: surfaceBorder, height: 1),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Total a pagar:',
                            style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ),
                        Text(
                          'S/ ${_amount.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: primaryColor,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 2. Carrusel: Selecciona la Fecha
              Text(
                'Selecciona la Fecha',
                style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _availableDates.length,
                  separatorBuilder: (ctx, i) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final d = _availableDates[idx];
                    final isSelected = idx == _selectedDateIndex;
                    const days = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
                    final dayLabel = days[d.weekday - 1];

                    return GestureDetector(
                      onTap: () {
                        setState(() => _selectedDateIndex = idx);
                        _loadSlotsForDate(d);
                      },
                      child: Container(
                        width: 60,
                        decoration: BoxDecoration(
                          color: isSelected ? primaryColor : cardBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected ? primaryColor : surfaceBorder,
                            width: isSelected ? 1.8 : 1.0,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              dayLabel,
                              style: TextStyle(
                                color: isSelected ? Colors.white70 : textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${d.day}',
                              style: TextStyle(
                                color: isSelected ? Colors.white : textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 22),

              // 3. Horarios: Selecciona el Horario (Duración 60 minutos)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Selecciona el Horario',
                      style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Duración: 60 min',
                      style: TextStyle(color: Color(0xFF0369A1), fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (_isLoadingSlots)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(color: primaryColor, strokeWidth: 2),
                  ),
                )
              else if (_slots.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: surfaceBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, color: Color(0xFFD97706), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No hay horarios libres de 60 minutos para esta fecha (clínica cerrada o jornada completa).',
                          style: TextStyle(color: textSecondary, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _slots.map((s) {
                    final sTime = s['start_time']?.toString() ?? s['time']?.toString() ?? '';
                    final isSel = sTime == _selectedSlotTime;
                    final displayLabel = _formatSlotDisplay(sTime);

                    return ChoiceChip(
                      label: Text(
                        displayLabel,
                        style: TextStyle(
                          color: isSel ? Colors.white : textPrimary,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: primaryColor,
                      backgroundColor: cardBg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isSel ? primaryColor : surfaceBorder,
                        ),
                      ),
                      onSelected: (val) {
                        if (val) {
                          setState(() => _selectedSlotTime = sTime);
                        }
                      },
                    );
                  }).toList(),
                ),
              const SizedBox(height: 24),

              // 4. Método de Pago (Yape vs Tarjeta - Sin Cuotas)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Método de Pago',
                    style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  if (_isLoadingPaymentMethods)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // Opción Yape (P-025)
              GestureDetector(
                onTap: () async {
                  setState(() => _selectedPaymentMethod = 'YAPE');
                  if (_linkedYape == null) {
                    final linked = await context.push('/patient/payments/link-yape');
                    if (linked == true) _loadPaymentMethods();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _selectedPaymentMethod == 'YAPE'
                        ? const Color(0xFF732282).withValues(alpha: 0.08)
                        : cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _selectedPaymentMethod == 'YAPE'
                          ? const Color(0xFF732282)
                          : surfaceBorder,
                      width: _selectedPaymentMethod == 'YAPE' ? 1.8 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF732282),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.smartphone_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Yape Autopago',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                            ),
                            Text(
                              _linkedYape != null
                                  ? 'Vinculado: ${_linkedYape!.phoneNumber ?? 'Celular registrado'}'
                                  : 'Toca para vincular tu cuenta Yape (P-025)',
                              style: TextStyle(color: textSecondary, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Radio<String>(
                        value: 'YAPE',
                        groupValue: _selectedPaymentMethod,
                        activeColor: const Color(0xFF732282),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedPaymentMethod = val);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Opción Tarjeta (P-026)
              GestureDetector(
                onTap: () async {
                  setState(() => _selectedPaymentMethod = 'CARD');
                  if (_linkedCard == null) {
                    final added = await context.push('/patient/payments/add-card');
                    if (added == true) _loadPaymentMethods();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _selectedPaymentMethod == 'CARD'
                        ? primaryColor.withValues(alpha: 0.08)
                        : cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _selectedPaymentMethod == 'CARD'
                          ? primaryColor
                          : surfaceBorder,
                      width: _selectedPaymentMethod == 'CARD' ? 1.8 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.credit_card_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tarjeta de Crédito / Débito',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                            ),
                            Text(
                              _linkedCard != null
                                  ? '${_linkedCard!.brand ?? 'Tarjeta'} •••• ${_linkedCard!.lastFour ?? '4242'}'
                                  : 'Toca para agregar tarjeta (P-026)',
                              style: TextStyle(color: textSecondary, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Radio<String>(
                        value: 'CARD',
                        groupValue: _selectedPaymentMethod,
                        activeColor: primaryColor,
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedPaymentMethod = val);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              if (_errorMessage != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),

              // Botón final: Confirmar y Pagar — S/ [importe real]
              ElevatedButton(
                key: const Key('p024_confirm_and_pay_button'),
                onPressed: (_isSubmitting || _selectedSlotTime == null) ? null : _handleConfirmAndPay,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        'Confirmar y Pagar — S/ ${_amount.toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
