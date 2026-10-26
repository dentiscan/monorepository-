import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../data/communication_repository.dart';

class O008NotificationsCenterScreen extends StatefulWidget {
  final CommunicationRepository? repository;

  const O008NotificationsCenterScreen({
    super.key,
    this.repository,
  });

  @override
  State<O008NotificationsCenterScreen> createState() => _O008NotificationsCenterScreenState();
}

class _O008NotificationsCenterScreenState extends State<O008NotificationsCenterScreen> {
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
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      await _repo.markAllNotificationsAsRead();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Todas las notificaciones marcadas como leídas')),
        );
        _loadNotifications();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _onNotificationTap(UserNotificationModel notif) async {
    if (!notif.isRead) {
      await _repo.markNotificationAsRead(notif.id);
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

    // Deep navigation según tipo de recurso
    final resType = notif.resourceType;
    final resId = notif.resourceId ?? '';

    if (resType == 'CHAT') {
      context.push('/chat/$resId');
    } else if (resType == 'APPOINTMENT') {
      context.push('/appointments');
    } else if (resType == 'BUDGET') {
      context.push('/patients/$resId/budget');
    } else if (resType == 'ORDER') {
      context.push('/chat/$resId');
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF00B4D8);
    const darkBg = Color(0xFF0F172A);
    const cardBg = Color(0xFF1E293B);
    const surfaceBorder = Color(0xFF334155);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 1,
        title: Row(
          children: [
            const Text(
              'Notificaciones',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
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
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _unreadCount > 0 ? _markAllAsRead : null,
            child: Text(
              'Leer todas',
              style: TextStyle(
                color: _unreadCount > 0 ? primaryColor : Colors.white24,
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
            color: darkBg,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Todas'),
                  selected: !_filterOnlyUnread,
                  selectedColor: primaryColor.withValues(alpha: 0.25),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: !_filterOnlyUnread ? primaryColor : Colors.white70,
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
                  label: Text('No leídas ($_unreadCount)'),
                  selected: _filterOnlyUnread,
                  selectedColor: primaryColor.withValues(alpha: 0.25),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: _filterOnlyUnread ? primaryColor : Colors.white70,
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
                  ? const Center(child: CircularProgressIndicator(color: primaryColor))
                  : _errorMessage != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error_outline, color: Colors.redAccent, size: 36),
                              const SizedBox(height: 10),
                              Text(_errorMessage!, style: const TextStyle(color: Colors.white70)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: _loadNotifications,
                                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        )
                      : _notifications.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.notifications_off_outlined,
                                      size: 52, color: Colors.white.withValues(alpha: 0.2)),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'No tienes notificaciones pendientes.',
                                    style: TextStyle(color: Colors.white54, fontSize: 14),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              itemCount: _notifications.length,
                              separatorBuilder: (context, index) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final n = _notifications[index];
                                return _buildNotificationTile(n, cardBg, surfaceBorder, primaryColor);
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
    Color surfaceBorder,
    Color primaryColor,
  ) {
    IconData iconData = Icons.notifications_none;
    Color iconColor = primaryColor;

    if (n.notificationType == 'CHAT_MESSAGE') {
      iconData = Icons.chat_bubble_outline;
      iconColor = const Color(0xFF00B4D8);
    } else if (n.notificationType == 'APPOINTMENT_REMINDER') {
      iconData = Icons.calendar_month_outlined;
      iconColor = Colors.orangeAccent;
    } else if (n.notificationType == 'BUDGET_SENT') {
      iconData = Icons.monetization_on_outlined;
      iconColor = Colors.greenAccent;
    } else if (n.notificationType == 'CLINICAL_ORDER') {
      iconData = Icons.receipt_long;
      iconColor = Colors.purpleAccent;
    }

    return InkWell(
      onTap: () => _onNotificationTap(n),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: n.isRead ? cardBg : const Color(0xFF1E3250),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: n.isRead ? surfaceBorder : primaryColor.withValues(alpha: 0.5),
            width: n.isRead ? 1 : 1.5,
          ),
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
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: n.isRead ? FontWeight.w500 : FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!n.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00B4D8),
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    n.body,
                    style: TextStyle(
                      color: n.isRead ? Colors.white60 : Colors.white70,
                      fontSize: 13,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _formatNotificationTime(n.createdAt),
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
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
      final dt = DateTime.parse(dateStr);
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } catch (_) {
      return 'Reciente';
    }
  }
}
