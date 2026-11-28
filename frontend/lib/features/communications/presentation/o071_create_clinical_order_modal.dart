import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_error_handler.dart';
import '../../../core/guards/membership_guard.dart';
import '../data/communication_repository.dart';

/// Modal Figma: O-024 · Orden Clínica / O-034 Emisión de Orden Clínica (Nodo 1984-66108 / 1984-73393)
/// Emisión oficial de Orden Clínica Inicial para Radiografía Panorámica (sin 3D).
/// Permite al odontólogo definir o ajustar el precio antes de enviarlo al chat del paciente.
class O071CreateClinicalOrderModal extends StatefulWidget {
  final String patientId;
  final String patientName;
  final double initialPrice;
  final CommunicationRepository? repository;

  const O071CreateClinicalOrderModal({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.initialPrice = 60.0,
    this.repository,
  });

  static Future<ClinicalOrderModel?> show(
    BuildContext context, {
    required String patientId,
    String patientName = 'Paciente',
    double initialPrice = 60.0,
    CommunicationRepository? repository,
  }) {
    return showModalBottomSheet<ClinicalOrderModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => O071CreateClinicalOrderModal(
        patientId: patientId,
        patientName: patientName,
        initialPrice: initialPrice,
        repository: repository,
      ),
    );
  }

  @override
  State<O071CreateClinicalOrderModal> createState() => _O071CreateClinicalOrderModalState();
}

class _O071CreateClinicalOrderModalState extends State<O071CreateClinicalOrderModal> {
  late final CommunicationRepository _repo;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CommunicationRepository();
    _amountController = TextEditingController(text: widget.initialPrice.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submitOrder() async {
    if (!MembershipGuard.canPerform(context, operationName: 'Emitir orden clínica')) {
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final amountVal = double.tryParse(_amountController.text.trim());
    if (amountVal == null || amountVal <= 0) {
      setState(() => _errorMessage = 'El precio debe ser un número mayor a 0');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final order = await _repo.createClinicalOrder(
        widget.patientId,
        patientName: widget.patientName,
        concept: 'Evaluación Inicial Completa',
        amount: amountVal,
        description: 'Radiografía Panorámica • Toma presencial en clínica',
        sendToChat: true,
      );

      if (mounted) {
        Navigator.of(context).pop(order);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        if (AppErrorHandler.isMembershipExpired(e)) {
          Navigator.of(context).pop();
          AppErrorHandler.handleError(
            context,
            e,
            operationName: 'Emitir orden clínica',
          );
        } else {
          setState(() {
            _errorMessage = AppErrorHandler.getUserFriendlyMessage(e);
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF0284C7);
    final bg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final cardBg = isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    final viewInsets = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: 24 + viewInsets,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Barra superior de arrastre
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Encabezado Figma O-024
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.assignment_outlined, color: primaryColor, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Orden Clínica',
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          widget.patientName,
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 18),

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
                          style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

              // Tarjeta informativa Figma O-024
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'EVALUACIÓN INICIAL COMPLETA',
                              style: TextStyle(
                                color: Color(0xFF0369A1),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.verified_outlined, color: Color(0xFF16A34A), size: 18),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Procedimiento: Radiografía Panorámica
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.medical_services_outlined, color: primaryColor, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Procedimiento',
                                style: TextStyle(color: textSecondary, fontSize: 12),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Radiografía Panorámica',
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Modalidad: Toma presencial en clínica
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on_outlined, color: primaryColor, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Modalidad de atención',
                                style: TextStyle(color: textSecondary, fontSize: 12),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Toma presencial en clínica',
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(color: surfaceBorder, height: 1),
                    const SizedBox(height: 14),

                    // Sección de Precio Editable Figma O-024
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Precio a cobrar (PEN)',
                                style: TextStyle(
                                  color: textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Editable para esta orden individual',
                                style: TextStyle(
                                  color: textSecondary.withValues(alpha: 0.8),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 130,
                          child: TextFormField(
                            key: const Key('o024_order_price_input'),
                            controller: _amountController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                            ],
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: InputDecoration(
                              prefixText: 'S/ ',
                              prefixStyle: const TextStyle(
                                color: primaryColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              filled: true,
                              fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: surfaceBorder, width: 1.2),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: primaryColor, width: 1.8),
                              ),
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) return 'Requerido';
                              final n = double.tryParse(val.trim());
                              if (n == null || n <= 0) return '> 0';
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Botón Enviar Orden al Chat del Paciente
              ElevatedButton.icon(
                key: const Key('o024_send_order_to_chat_button'),
                onPressed: _isLoading ? null : _submitOrder,
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isLoading ? 'Enviando orden...' : 'Enviar Orden al Chat del Paciente',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
