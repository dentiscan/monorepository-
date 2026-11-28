import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:go_router/go_router.dart';
import '../../radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import '../data/communication_repository.dart';

class O008NotificationsCenterScreen extends ConsumerStatefulWidget {
  final CommunicationRepository? repository;

  const O008NotificationsCenterScreen({
    super.key,
    this.repository,
  });

  @override
  ConsumerState<O008NotificationsCenterScreen> createState() => _O008NotificationsCenterScreenState();
}

class _O008NotificationsCenterScreenState extends ConsumerState<O008NotificationsCenterScreen> {
  late final CommunicationRepository _repo;

  bool _isLoading = true;
  bool _filterOnlyUnread = false;
  String? _errorMessage;

  List<UserNotificationModel> _notifications = [];
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CommunicationRepository();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repo.getNotifications(unreadOnly: _filterOnlyUnread);
      if (mounted) {
        setState(() {
          _notifications = res['notifications'] as List<UserNotificationModel>;
          _unreadCount = res['unread_count'] as int;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No pudimos cargar tus notificaciones. Comprueba tu conexión e inténtalo nuevamente.';
        });
      }
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      await _repo.markAllNotificationsAsRead();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Todas las notificaciones marcadas como leídas'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        _loadNotifications();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron marcar las notificaciones como leídas.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  String _extractPatientName(UserNotificationModel n, String fallback) {
    final title = n.title;
    if (title.contains(' de ')) {
      final name = title.split(' de ').last.trim();
      if (name.isNotEmpty) return name;
    }
    if (title.contains(' con ')) {
      final name = title.split(' con ').last.trim();
      if (name.isNotEmpty) return name;
    }
    if (title.contains('para ')) {
      final name = title.split('para ').last.split('(').first.trim();
      if (name.isNotEmpty) return name;
    }
    return fallback;
  }

  Future<void> _onNotificationTap(UserNotificationModel notif) async {
    if (!notif.isRead) {
      try {
        await _repo.markNotificationAsRead(notif.id);
      } catch (_) {}
      setState(() {
        final idx = _notifications.indexWhere((n) => n.id == notif.id);
        if (idx >= 0) {
          final curr = _notifications[idx];
          _notifications[idx] = UserNotificationModel(
            id: curr.id,
            clinicId: curr.clinicId,
            recipientUserId: curr.recipientUserId,
            recipientRole: curr.recipientRole,
            notificationType: curr.notificationType,
            title: curr.title,
            body: curr.body,
            resourceType: curr.resourceType,
            resourceId: curr.resourceId,
            isRead: true,
            createdAt: curr.createdAt,
          );
          if (_unreadCount > 0) _unreadCount--;
        }
      });
    }

    if (!mounted) return;

    final authState = ref.read(authControllerProvider);
    final isPatient = (authState.userRole?.toUpperCase() ?? 'PATIENT') == 'PATIENT' ||
        notif.recipientRole.toUpperCase() == 'PATIENT';
    final resolvedPatientId = authState.patientId ??
        (notif.recipientRole.toUpperCase() == 'PATIENT' ? notif.recipientUserId : (notif.resourceId ?? ''));

    final nType = notif.notificationType.toUpperCase();
    final resType = notif.resourceType?.toUpperCase() ?? '';
    final rawResId = notif.resourceId ?? '';
    final parts = rawResId.split(':');
    final pName = _extractPatientName(notif, authState.patientName ?? 'Paciente');

    try {
      // 1. Notificaciones de Chat (Tipo 1: Nuevo mensaje del paciente)
      if (nType == 'CHAT_MESSAGE' || resType == 'CHAT') {
        final targetPid = parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : resolvedPatientId;
        context.push(
          '/chat/$targetPid',
          extra: {
            'patient_name': pName,
            'current_user_role': isPatient ? 'PATIENT' : 'DENTIST',
            'returnToDashboardOnBack': true,
          },
        );
        return;
      }

      // 2. Notificaciones de Citas Odontológicas (Tipo 2: Citas y recordatorios)
      if (nType.startsWith('APPOINTMENT_') || resType == 'APPOINTMENT') {
        if (isPatient) {
          context.push('/patient/agenda');
        } else {
          final patientId = parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : null;
          final appointmentId = parts.length > 1 ? parts[1] : (parts.isNotEmpty ? parts[0] : null);
          context.push(
            '/appointments',
            extra: {
              'patient_id': patientId,
              'appointment_id': appointmentId,
              'patient_name': pName,
            },
          );
        }
        return;
      }

      // 3. Notificaciones de Radiografía y Análisis IA (Tipo 3: Radiografía y análisis IA finalizado)
      if (nType == 'RADIOGRAPH_ANALYSIS_COMPLETED' ||
          nType == 'RADIOGRAPH_AVAILABLE' ||
          nType == 'PANORAMIC_XRAY' ||
          resType == 'RADIOGRAPH' ||
          resType == 'SCAN') {
        if (isPatient) {
          context.push('/patient/dashboard?tab=1');
        } else {
          final patientId = parts.isNotEmpty ? parts[0] : '';
          final radiographId = parts.length > 1 ? parts[1] : (parts.isNotEmpty ? parts[0] : '');

          if (radiographId.isNotEmpty) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (ctx) => O032AiPanoramicViewerScreen(
                  radiographId: radiographId,
                  patientId: patientId,
                  patientName: pName,
                  imageUrl: '1050.png',
                ),
              ),
            );
          } else if (patientId.isNotEmpty) {
            context.push('/patients/$patientId/radiographs');
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Estudio radiográfico no disponible.'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
        return;
      }

      // 4. Notificaciones de Pagos de Tratamiento (Tipo 4: Pago confirmado de tratamiento)
      if (nType == 'TREATMENT_PAYMENT_CONFIRMED' ||
          nType == 'PAYMENT_RECEIVED' ||
          nType == 'PAYMENT_REMINDER' ||
          resType == 'PAYMENT') {
        if (isPatient) {
          context.push('/patient/dashboard?tab=3');
        } else {
          final patientId = parts.isNotEmpty ? parts[0] : '';
          if (patientId.isNotEmpty) {
            context.push(
              '/patients/$patientId/finances',
              extra: {'patient_name': pName},
            );
          } else {
            context.push('/finances');
          }
        }
        return;
      }

      // 5. Notificaciones de Orden Clínica (Tipo 5: Pago confirmado de orden clínica)
      if (nType == 'CLINICAL_ORDER_PAID' ||
          nType == 'CLINICAL_ORDER' ||
          resType == 'ORDER') {
        if (isPatient) {
          final orderId = parts.length > 1 ? parts[1] : (parts.isNotEmpty ? parts[0] : '');
          if (orderId.isNotEmpty) {
            context.push('/patient/orders/$orderId/confirmed');
          } else {
            context.push('/patient/dashboard');
          }
        } else {
          final patientId = parts.isNotEmpty ? parts[0] : '';
          final orderId = parts.length > 1 ? parts[1] : (parts.isNotEmpty ? parts[0] : '');
          if (patientId.isNotEmpty && orderId.isNotEmpty) {
            context.push('/patients/$patientId/orders/$orderId');
          } else if (patientId.isNotEmpty) {
            context.push('/patients/$patientId');
          } else {
            context.push('/finances');
          }
        }
        return;
      }

      // 6. Notificaciones de Evaluación Intraoral (Tipo 6: Evaluación intraoral enviada por el paciente)
      if (nType == 'INTRAORAL_EVALUATION_SUBMITTED' ||
          nType == 'PRELIMINARY_EVALUATION' ||
          resType == 'INTRAORAL_EVALUATION' ||
          resType == 'EVALUATION') {
        if (isPatient) {
          context.push('/patient/dashboard?tab=1');
        } else {
          final patientId = parts.isNotEmpty ? parts[0] : '';
          final evalId = parts.length > 1 ? parts[1] : (parts.isNotEmpty ? parts[0] : '');
          if (patientId.isNotEmpty && evalId.isNotEmpty) {
            context.push('/patients/$patientId/evaluations/$evalId');
          } else if (patientId.isNotEmpty) {
            context.push('/patients/$patientId');
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Evaluación preliminar no disponible.'),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        }
        return;
      }

      // 7. Notificaciones de Presupuestos y Planes (Chat/Presupuestos)
      if (nType == 'BUDGET_SENT' ||
          nType == 'BUDGET_UPDATED' ||
          nType == 'TREATMENT_PLAN' ||
          resType == 'BUDGET') {
        context.push(
          '/chat/$resolvedPatientId',
          extra: {
            'patient_name': pName,
            'current_user_role': isPatient ? 'PATIENT' : 'DENTIST',
          },
        );
        return;
      }

      // Fallback genérico
      if (isPatient) {
        context.push('/patient/dashboard');
      } else {
        context.push('/dashboard');
      }
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo acceder al recurso seleccionado.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    final textMuted = isDark ? AppColors.figmaDarkTextMuted : AppColors.lightTextMuted;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final unreadCardBg = isDark ? const Color(0xFF1B2A3E) : const Color(0xFFEFF6FF);
    final primaryColor = AppColors.primaryBlue;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        title: Row(
          children: [
            Text(
              'Notificaciones',
              style: TextStyle(
                color: textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$_unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: const Key('mark_all_read_button'),
            onPressed: _unreadCount > 0 ? _markAllAsRead : null,
            child: Text(
              'Leer todas',
              style: TextStyle(
                color: _unreadCount > 0 ? primaryColor : textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Filtros
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: scaffoldBg,
            child: Row(
              children: [
                ChoiceChip(
                  key: const Key('filter_all_notifications'),
                  label: const Text('Todas'),
                  selected: !_filterOnlyUnread,
                  selectedColor: primaryColor.withValues(alpha: 0.15),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: !_filterOnlyUnread ? primaryColor : textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  side: BorderSide(
                    color: !_filterOnlyUnread ? primaryColor : surfaceBorder,
                  ),
                  onSelected: (val) {
                    if (val) {
                      setState(() => _filterOnlyUnread = false);
                      _loadNotifications();
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  key: const Key('filter_unread_notifications'),
                  label: Text('No leídas ($_unreadCount)'),
                  selected: _filterOnlyUnread,
                  selectedColor: primaryColor.withValues(alpha: 0.15),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: _filterOnlyUnread ? primaryColor : textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  side: BorderSide(
                    color: _filterOnlyUnread ? primaryColor : surfaceBorder,
                  ),
                  onSelected: (val) {
                    if (val) {
                      setState(() => _filterOnlyUnread = true);
                      _loadNotifications();
                    }
                  },
                ),
              ],
            ),
          ),

          // Lista de notificaciones
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadNotifications,
              color: primaryColor,
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: primaryColor))
                  : _errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 48),
                                const SizedBox(height: 14),
                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: textSecondary,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                ElevatedButton.icon(
                                  key: const Key('retry_notifications_button'),
                                  onPressed: _loadNotifications,
                                  icon: const Icon(Icons.refresh_rounded, size: 18, color: Colors.white),
                                  label: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _notifications.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 32),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _filterOnlyUnread
                                          ? Icons.mark_email_read_outlined
                                          : Icons.notifications_off_outlined,
                                      size: 54,
                                      color: textMuted.withValues(alpha: 0.4),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      _filterOnlyUnread
                                          ? 'No tienes notificaciones sin leer'
                                          : 'No tienes notificaciones por ahora',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _filterOnlyUnread
                                          ? 'Estás al día con todos tus avisos y mensajes.'
                                          : 'Te avisaremos cuando tengas novedades sobre tus citas, tratamientos y pagos.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: textMuted,
                                        fontSize: 13,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              itemCount: _notifications.length,
                              separatorBuilder: (context, index) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final n = _notifications[index];
                                return _buildNotificationTile(
                                  n,
                                  cardBg,
                                  unreadCardBg,
                                  surfaceBorder,
                                  primaryColor,
                                  textPrimary,
                                  textSecondary,
                                  textMuted,
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationTile(
    UserNotificationModel n,
    Color cardBg,
    Color unreadCardBg,
    Color surfaceBorder,
    Color primaryColor,
    Color textPrimary,
    Color textSecondary,
    Color textMuted,
  ) {
    IconData iconData = Icons.notifications_none_outlined;
    Color iconColor = primaryColor;

    final nType = n.notificationType.toUpperCase();
    final resType = n.resourceType?.toUpperCase() ?? '';

    if (nType == 'CHAT_MESSAGE' || resType == 'CHAT') {
      iconData = Icons.chat_bubble_outline_rounded;
      iconColor = const Color(0xFF00B4D8);
    } else if (nType == 'APPOINTMENT_SCHEDULED' ||
        nType == 'APPOINTMENT_CONFIRMED' ||
        nType == 'APPOINTMENT_REMINDER' ||
        resType == 'APPOINTMENT') {
      if (nType == 'APPOINTMENT_CONFIRMED') {
        iconData = Icons.event_available_outlined;
        iconColor = const Color(0xFF10B981);
      } else if (nType == 'APPOINTMENT_REMINDER') {
        iconData = Icons.alarm_rounded;
        iconColor = Colors.orangeAccent;
      } else {
        iconData = Icons.calendar_month_outlined;
        iconColor = const Color(0xFF3B82F6);
      }
    } else if (nType == 'APPOINTMENT_RESCHEDULED') {
      iconData = Icons.edit_calendar_outlined;
      iconColor = const Color(0xFFF59E0B);
    } else if (nType == 'APPOINTMENT_CANCELLED') {
      iconData = Icons.event_busy_outlined;
      iconColor = const Color(0xFFEF4444);
    } else if (nType == 'TREATMENT_PAYMENT_CONFIRMED' || nType == 'PAYMENT_RECEIVED' || resType == 'PAYMENT') {
      iconData = Icons.receipt_long_outlined;
      iconColor = const Color(0xFF10B981);
    } else if (nType == 'CLINICAL_ORDER_PAID' || nType == 'CLINICAL_ORDER' || resType == 'ORDER') {
      iconData = Icons.assignment_outlined;
      iconColor = const Color(0xFF8B5CF6);
    } else if (nType == 'RADIOGRAPH_ANALYSIS_COMPLETED' || nType == 'RADIOGRAPH_AVAILABLE' || nType == 'PANORAMIC_XRAY' || resType == 'RADIOGRAPH' || resType == 'SCAN') {
      iconData = Icons.document_scanner_outlined;
      iconColor = const Color(0xFF06B6D4);
    } else if (nType == 'INTRAORAL_EVALUATION_SUBMITTED' || nType == 'PRELIMINARY_EVALUATION' || resType == 'INTRAORAL_EVALUATION' || resType == 'EVALUATION') {
      iconData = Icons.health_and_safety_outlined;
      iconColor = const Color(0xFF14B8A6);
    } else if (nType == 'BUDGET_SENT' || nType == 'BUDGET_UPDATED' || nType == 'TREATMENT_PLAN') {
      iconData = Icons.monetization_on_outlined;
      iconColor = const Color(0xFF10B981);
    }

    return InkWell(
      key: Key('notification_card_${n.id}'),
      onTap: () => _onNotificationTap(n),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: n.isRead ? cardBg : unreadCardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: n.isRead ? surfaceBorder : primaryColor.withValues(alpha: 0.5),
            width: n.isRead ? 1 : 1.5,
          ),
          boxShadow: [
            if (!n.isRead)
              BoxShadow(
                color: primaryColor.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(iconData, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 14,
                            fontWeight: n.isRead ? FontWeight.w500 : FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!n.isRead) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    n.body,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 13,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _formatNotificationTime(n.createdAt),
                    style: TextStyle(color: textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatNotificationTime(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 'Reciente';
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      final now = DateTime.now();
      final difference = now.difference(dt);

      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');

      if (difference.inDays == 0 && dt.day == now.day) {
        return 'Hoy, $hour:$minute';
      } else if (difference.inDays <= 1 && dt.day == now.subtract(const Duration(days: 1)).day) {
        return 'Ayer, $hour:$minute';
      } else {
        final day = dt.day.toString().padLeft(2, '0');
        final month = dt.month.toString().padLeft(2, '0');
        return '$day/$month/${dt.year}, $hour:$minute';
      }
    } catch (_) {
      return 'Reciente';
    }
  }
}
