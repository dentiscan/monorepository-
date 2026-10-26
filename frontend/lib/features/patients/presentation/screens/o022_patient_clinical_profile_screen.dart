import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/patient_record_repository.dart';
import '../../../communications/presentation/o071_create_clinical_order_modal.dart';

class O022PatientClinicalProfileScreen extends StatefulWidget {
  final String patientId;
  final PatientRecordRepository? repository;

  const O022PatientClinicalProfileScreen({
    super.key,
    required this.patientId,
    this.repository,
  });

  @override
  State<O022PatientClinicalProfileScreen> createState() => _O022PatientClinicalProfileScreenState();
}

class _O022PatientClinicalProfileScreenState extends State<O022PatientClinicalProfileScreen> {
  late final PatientRecordRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  bool _isUnauthorized = false;
  Map<String, dynamic>? _profile;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientRecordRepository();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorized = false;
    });

    try {
      final data = await _repository.getPatientProfile(widget.patientId);
      if (mounted) {
        setState(() {
          _profile = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final errText = e.toString();
        setState(() {
          _isLoading = false;
          if (errText.contains('403') || errText.contains('no autorizado')) {
            _isUnauthorized = true;
            _errorMessage = 'Acceso bloqueado: No tienes autorización para ver el expediente clínico de este paciente.';
          } else {
            _errorMessage = errText.replaceAll('Exception: ', '');
          }
        });
      }
    }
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
              context.go('/patients');
            }
          },
        ),
        title: const Text(
          'Perfil Clínico',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _loadProfile,
          ),
        ],
      ),
      body: _buildBody(primaryColor, cardBg, surfaceBorder),
    );
  }

  Widget _buildBody(Color primaryColor, Color cardBg, Color surfaceBorder) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF007A8C)),
      );
    }

    if (_isUnauthorized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_outline, size: 54, color: Colors.redAccent),
              ),
              const SizedBox(height: 16),
              const Text(
                'Expediente Clínico Protegido',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ?? 'Acceso denegado por políticas de privacidad entre clínicas.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => context.go('/patients'),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Volver al Directorio'),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null || _profile == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.amber),
              const SizedBox(height: 12),
              Text(
                _errorMessage ?? 'Error al cargar perfil',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                onPressed: _loadProfile,
                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    final p = _profile!;
    final fullName = p['full_name'] ?? 'Sin nombre';
    final phone = p['phone'] ?? 'Sin teléfono';
    final priorityLabel = p['priority_label'] ?? 'Normal';
    final priority = p['priority'] ?? 'NORMAL';
    final treatmentStatus = p['treatment_status'] ?? 'EN_EVALUACION';
    final paymentStatus = p['payment_status'] ?? 'AL_DIA';
    final clinicName = p['clinic_name'] ?? 'Clínica Asociada';
    final bloodType = p['blood_type'] ?? 'O+';
    final allergies = p['allergies'] ?? 'Ninguna';
    final systemicConditions = p['systemic_conditions'] ?? 'Ninguna';
    final currentBalance = (p['current_balance'] as num?)?.toDouble() ?? 0.0;
    final nextAppointment = p['next_appointment_date'];
    final treatmentSummary = p['treatment_summary'] ?? 'Sin observaciones previas.';
    final recentEvents = (p['recent_events'] as List<dynamic>?) ?? [];

    Color priorityColor = Colors.grey;
    if (priority == 'ALTA') priorityColor = const Color(0xFFE53935);
    if (priority == 'MEDIA') priorityColor = Colors.orange;

    return RefreshIndicator(
      onRefresh: _loadProfile,
      color: primaryColor,
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Tarjeta de Identificación Principal (HU0052 CA1)
          Container(
            padding: const EdgeInsets.all(16.0),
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
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: primaryColor.withValues(alpha: 0.25),
                      child: Text(
                        fullName.isNotEmpty ? fullName[0].toUpperCase() : 'P',
                        style: TextStyle(color: primaryColor, fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fullName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            clinicName,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            phone,
                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Badges de estado clínico (HU0052 CA1)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: priorityColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: priorityColor.withValues(alpha: 0.6)),
                      ),
                      child: Text(
                        priorityLabel,
                        style: TextStyle(color: priorityColor, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        treatmentStatus.replaceAll('_', ' '),
                        style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 12),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.teal.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.teal.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        paymentStatus.replaceAll('_', ' '),
                        style: const TextStyle(color: Colors.tealAccent, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                Divider(color: surfaceBorder, height: 24),
                // Métricas de Balance y Próxima Visita (HU0052 CA1)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Balance Actual', style: TextStyle(color: Colors.white54, fontSize: 11)),
                          const SizedBox(height: 2),
                          Text(
                            'S/. ${currentBalance.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Próxima Visita', style: TextStyle(color: Colors.white54, fontSize: 11)),
                          const SizedBox(height: 2),
                          Text(
                            nextAppointment != null
                                ? nextAppointment.toString().substring(0, 10)
                                : 'No programada',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Botones de Acciones Principales (HU0052 CA2)
          const Text(
            'Acciones Clínicas',
            style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.3,
            children: [
              _buildActionButton(
                icon: Icons.grid_view_outlined,
                label: 'Odontograma',
                color: Colors.cyanAccent,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push('/patients/${widget.patientId}/odontogram'),
              ),
              _buildActionButton(
                icon: Icons.photo_library_outlined,
                label: 'Radiografías',
                color: Colors.indigoAccent,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push('/patients/${widget.patientId}/radiographs'),
              ),
              _buildActionButton(
                icon: Icons.view_in_ar_outlined,
                label: 'Evolución 3D',
                color: Colors.deepPurpleAccent,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push('/patients/${widget.patientId}/dental-evolution'),
              ),
              _buildActionButton(
                icon: Icons.calendar_month_outlined,
                label: 'Agendar Cita',
                color: Colors.lightBlue,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push('/appointments'),
              ),
              _buildActionButton(
                icon: Icons.chat_bubble_outline,
                label: 'Chat Seguro',
                color: Colors.teal,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push(
                  '/chat/${widget.patientId}',
                  extra: {'patient_name': fullName},
                ),
              ),
              _buildActionButton(
                icon: Icons.receipt_long_outlined,
                label: 'Orden Clínica',
                color: Colors.amber,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () async {
                  final order = await O071CreateClinicalOrderModal.show(
                    context,
                    patientId: widget.patientId,
                    patientName: fullName,
                  );
                  if (order != null && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Orden ${order.orderNumber} emitida por S/. ${order.amount.toStringAsFixed(2)}'),
                        backgroundColor: const Color(0xFF00B4D8),
                      ),
                    );
                    _loadProfile();
                  }
                },
              ),
              _buildActionButton(
                icon: Icons.request_quote_outlined,
                label: 'Presupuesto',
                color: Colors.amberAccent,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push('/patients/${widget.patientId}/budget'),
              ),
              _buildActionButton(
                icon: Icons.payments_outlined,
                label: 'Pagos y Saldo',
                color: Colors.greenAccent,
                cardBg: cardBg,
                surfaceBorder: surfaceBorder,
                onTap: () => context.push(
                  '/patients/${widget.patientId}/payments',
                  extra: {'patient_name': fullName},
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Antecedentes Médicos
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: surfaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.medical_information_outlined, size: 18, color: Colors.white70),
                    SizedBox(width: 8),
                    Text(
                      'Antecedentes y Salud General',
                      style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildInfoRow('Grupo Sanguíneo', bloodType),
                _buildInfoRow('Alergias Conocidas', allergies),
                _buildInfoRow('Condiciones Sistémicas', systemicConditions),
                _buildInfoRow('Observaciones', treatmentSummary),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Resumen de Eventos Recientes con "Ver todo" (HU0052 CA3)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Eventos Recientes',
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
              ),
              TextButton(
                onPressed: () => context.push('/patients/${widget.patientId}/timeline'),
                child: const Text(
                  'Ver todo',
                  style: TextStyle(color: Color(0xFF007A8C), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (recentEvents.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: surfaceBorder),
              ),
              child: const Center(
                child: Text(
                  'No hay eventos registrados recientemente.',
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
              ),
            )
          else
            ...recentEvents.map(
              (ev) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(_getEventIcon(ev['event_type']), color: primaryColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ev['title'] ?? 'Evento Clínico',
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ev['description'] ?? '',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      ev['created_at'] != null ? ev['created_at'].toString().substring(0, 10) : '',
                      style: const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required Color cardBg,
    required Color surfaceBorder,
    required VoidCallback onTap,
  }) {
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: surfaceBorder),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  IconData _getEventIcon(String? type) {
    switch (type) {
      case 'EVALUATION':
        return Icons.search;
      case 'CLINICAL_ORDER':
        return Icons.description_outlined;
      case 'XRAY':
        return Icons.photo_size_select_actual_outlined;
      case 'TREATMENT_PLAN':
        return Icons.medical_services_outlined;
      case 'BUDGET':
        return Icons.request_quote_outlined;
      case 'PAYMENT':
        return Icons.payments_outlined;
      default:
        return Icons.event_note_outlined;
    }
  }
}
