import 'package:flutter/material.dart';
import '../data/communication_repository.dart';
import 'o071_create_clinical_order_modal.dart';

class O070PatientChatScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final CommunicationRepository? repository;

  const O070PatientChatScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.repository,
  });

  @override
  State<O070PatientChatScreen> createState() => _O070PatientChatScreenState();
}

class _O070PatientChatScreenState extends State<O070PatientChatScreen> {
  late final CommunicationRepository _repo;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = true;
  bool _isSending = false;
  String? _errorMessage;

  ChatThreadModel? _thread;
  List<ChatMessageModel> _messages = [];

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CommunicationRepository();
    _loadChat();
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadChat() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _repo.getPatientChat(widget.patientId);
      final thread = data['thread'] as ChatThreadModel;
      final messages = data['messages'] as List<ChatMessageModel>;

      if (mounted) {
        setState(() {
          _thread = thread;
          _messages = messages;
          _isLoading = false;
        });

        // Marcar como leído
        if (thread.id.isNotEmpty) {
          _repo.markThreadAsRead(thread.id).catchError((_) => false);
        }

        _scrollToBottom();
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

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    _textController.clear();
    setState(() => _isSending = true);

    try {
      final newMsg = await _repo.sendMessage(
        widget.patientId,
        content: text,
        messageType: 'TEXT',
      );

      if (mounted) {
        setState(() {
          _messages.add(newMsg);
          _isSending = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al enviar: $e')),
        );
      }
    }
  }

  Future<void> _openCreateOrderModal() async {
    final createdOrder = await O071CreateClinicalOrderModal.show(
      context,
      patientId: widget.patientId,
      patientName: _thread?.patientName ?? widget.patientName,
      repository: _repo,
    );

    if (createdOrder != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Orden ${createdOrder.orderNumber} emitida correctamente'),
          backgroundColor: const Color(0xFF00B4D8),
        ),
      );
      // Recargar chat para reflejar el mensaje inyectado
      _loadChat();
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF00B4D8);
    const darkBg = Color(0xFF0F172A);
    const cardBg = Color(0xFF1E293B);
    const surfaceBorder = Color(0xFF334155);

    final displayName = _thread?.patientName.isNotEmpty == true
        ? _thread!.patientName
        : widget.patientName;

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 1,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: primaryColor.withValues(alpha: 0.25),
              child: Text(
                displayName.isNotEmpty ? displayName[0].toUpperCase() : 'P',
                style: const TextStyle(color: primaryColor, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 12, color: Colors.greenAccent),
                      SizedBox(width: 4),
                      Text(
                        'Canal Clínico Seguro • Encriptado',
                        style: TextStyle(color: Colors.greenAccent, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Emitir Orden Clínica',
            icon: const Icon(Icons.receipt_long, color: primaryColor),
            onPressed: _openCreateOrderModal,
          ),
          IconButton(
            tooltip: 'Actualizar chat',
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _loadChat,
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner de aviso de trazabilidad clínica (HU0028 CA1)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF162032),
            child: const Row(
              children: [
                Icon(Icons.lock_outline, size: 14, color: Colors.white54),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mensajería auditada vinculada al expediente del paciente.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),

          // Área de Mensajes
          Expanded(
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
                              onPressed: _loadChat,
                              style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                              child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      )
                    : _messages.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.chat_bubble_outline, size: 48, color: Colors.white.withValues(alpha: 0.2)),
                                const SizedBox(height: 12),
                                const Text(
                                  'Inicia una conversación segura con el paciente.',
                                  style: TextStyle(color: Colors.white54, fontSize: 14),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final msg = _messages[index];
                              return _buildMessageItem(msg, cardBg, surfaceBorder, primaryColor);
                            },
                          ),
          ),

          // Barra de Redacción de Mensaje
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: cardBg,
              border: Border(top: BorderSide(color: surfaceBorder)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Emitir Orden Clínica',
                    icon: const Icon(Icons.add_circle, color: primaryColor, size: 28),
                    onPressed: _openCreateOrderModal,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Escribe un mensaje seguro...',
                        hintStyle: const TextStyle(color: Colors.white38),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        filled: true,
                        fillColor: darkBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: const BoxDecoration(
                      color: primaryColor,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: _isSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send, color: Colors.white, size: 20),
                      onPressed: _isSending ? null : _sendMessage,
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

  Widget _buildMessageItem(
    ChatMessageModel msg,
    Color cardBg,
    Color surfaceBorder,
    Color primaryColor,
  ) {
    final isMe = msg.senderRole == 'DENTIST';
    final isOrder = msg.messageType == 'CLINICAL_ORDER';

    if (isOrder) {
      return _buildClinicalOrderCard(msg, isMe, cardBg, surfaceBorder, primaryColor);
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFF005F73) : cardBg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          border: isMe ? null : Border.all(color: surfaceBorder),
        ),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              msg.content,
              style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(msg.createdAt),
                  style: const TextStyle(color: Colors.white54, fontSize: 10),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Icon(
                    msg.isRead ? Icons.done_all : Icons.done,
                    size: 13,
                    color: msg.isRead ? Colors.lightBlueAccent : Colors.white54,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClinicalOrderCard(
    ChatMessageModel msg,
    bool isMe,
    Color cardBg,
    Color surfaceBorder,
    Color primaryColor,
  ) {
    final meta = msg.metadataJson ?? {};
    final orderNumber = meta['order_number']?.toString() ?? 'ORD';
    final concept = meta['concept']?.toString() ?? msg.content;
    final amount = (meta['amount'] as num?)?.toDouble() ?? 0.0;
    final status = meta['status']?.toString() ?? 'PENDING';

    Color statusColor = Colors.orange;
    String statusLabel = 'Pendiente de Pago';
    if (status == 'PAID') {
      statusColor = Colors.greenAccent;
      statusLabel = 'Pagada';
    } else if (status == 'CANCELLED') {
      statusColor = Colors.redAccent;
      statusLabel = 'Cancelada';
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1B2A4A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryColor.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.receipt_long, color: primaryColor, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    orderNumber,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            concept,
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total a cancelar:',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              Text(
                'S/. ${amount.toStringAsFixed(2)}',
                style: TextStyle(
                  color: primaryColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatTime(msg.createdAt),
                style: const TextStyle(color: Colors.white38, fontSize: 10),
              ),
              const Row(
                children: [
                  Icon(Icons.verified, size: 12, color: Colors.greenAccent),
                  SizedBox(width: 4),
                  Text(
                    'Orden Clínica Certificada',
                    style: TextStyle(color: Colors.white54, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTime(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final dt = DateTime.parse(dateStr);
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } catch (_) {
      return '';
    }
  }
}
