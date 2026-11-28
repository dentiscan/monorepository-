import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/widgets/dentiscan_avatar.dart';
import '../../../core/errors/app_error_handler.dart';
import '../../../core/guards/membership_guard.dart';
import '../../patients/data/budget_repository.dart';
import '../../patients/utils/procedure_duration_formatter.dart';
import '../../patients/presentation/screens/o072_clinical_report_screen.dart';
import '../../patients/presentation/screens/o011_treatment_plan_screen.dart';
import '../data/communication_repository.dart';
import 'o071_create_clinical_order_modal.dart';
import 'p064_treatment_accepted_modal.dart';
import 'p065_outdated_plan_modal.dart';
import 'p074_treatment_plan_document_screen.dart';
import '../../patients/presentation/screens/p015_patient_recovery_screen.dart';
import '../../finances/presentation/p078_treatment_payment_screen.dart';
import '../../finances/presentation/p083_payment_receipt_modal.dart';
import '../../finances/data/patient_payment_repository.dart';

class O070PatientChatScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? currentUserRole;
  final CommunicationRepository? repository;
  final BudgetRepository? budgetRepository;
  final bool returnToDashboardOnBack;
  final bool showBudgetUpdatedModal;
  final int? previousBudgetVersion;
  final int? newBudgetVersion;
  final double? newBudgetTotal;

  const O070PatientChatScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.currentUserRole,
    this.repository,
    this.budgetRepository,
    this.returnToDashboardOnBack = false,
    this.showBudgetUpdatedModal = false,
    this.previousBudgetVersion,
    this.newBudgetVersion,
    this.newBudgetTotal,
  });

  @override
  State<O070PatientChatScreen> createState() => _O070PatientChatScreenState();
}

class _O070PatientChatScreenState extends State<O070PatientChatScreen> {
  late final CommunicationRepository _repo;
  late final BudgetRepository _budgetRepo;
  final PatientPaymentRepository _paymentRepo = PatientPaymentRepository();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _pollingTimer;
  Timer? _modalDismissTimer;

  String _currentUserRole = 'DENTIST';
  bool _isLoading = true;
  bool _isSending = false;
  bool _showBudgetUpdatedModal = false;
  String? _errorMessage;
  int _activeLoadId = 0;

  ChatThreadModel? _thread;
  List<ChatMessageModel> _messages = [];
  Map<String, Map<String, dynamic>> _budgetFinancialStatus = {};

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? CommunicationRepository();
    _budgetRepo = widget.budgetRepository ?? BudgetRepository();
    _currentUserRole = widget.currentUserRole?.toUpperCase() ?? 'DENTIST';
    _resolveUserRole();
    _loadChat();
    _startPolling();

    if (widget.showBudgetUpdatedModal) {
      _showBudgetUpdatedModal = true;
      _modalDismissTimer = Timer(const Duration(milliseconds: 4500), () {
        if (mounted && _showBudgetUpdatedModal) {
          setState(() => _showBudgetUpdatedModal = false);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant O070PatientChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientId != widget.patientId) {
      _thread = null;
      _messages = [];
      _isLoading = true;
      _errorMessage = null;
      _loadChat();
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _modalDismissTimer?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _dismissBudgetUpdatedModal() {
    _modalDismissTimer?.cancel();
    if (mounted && _showBudgetUpdatedModal) {
      setState(() => _showBudgetUpdatedModal = false);
    }
  }

  void _startPolling() {
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        _loadChat(isSilent: true);
      }
    });
  }

  Future<void> _resolveUserRole() async {
    if (widget.currentUserRole != null && widget.currentUserRole!.isNotEmpty) {
      if (mounted)
        setState(
          () => _currentUserRole = widget.currentUserRole!.toUpperCase(),
        );
      return;
    }
    try {
      final role = await TokenStorage().getUserRole();
      if (role != null && role.isNotEmpty && mounted) {
        setState(() => _currentUserRole = role.toUpperCase());
      }
    } catch (_) {}
  }

  Future<void> _loadChat({bool isSilent = false}) async {
    final currentLoadId = ++_activeLoadId;
    final currentPatientId = widget.patientId;

    if (!isSilent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final data = await _repo.getPatientChat(widget.patientId);
      final thread = data['thread'] as ChatThreadModel;
      final messages = data['messages'] as List<ChatMessageModel>;

      if (mounted &&
          _activeLoadId == currentLoadId &&
          widget.patientId == currentPatientId) {
        final previousCount = _messages.length;
        setState(() {
          _thread = thread;
          _messages = messages;
          _isLoading = false;
          _errorMessage = null;
        });

        // Marcar como leído
        if (thread.id.isNotEmpty && !isSilent) {
          _repo.markThreadAsRead(thread.id).catchError((_) => false);
        }

        _loadFinancialStatuses();

        if (!isSilent || messages.length > previousCount) {
          _scrollToBottom();
        }
      }
    } catch (e) {
      if (mounted &&
          _activeLoadId == currentLoadId &&
          widget.patientId == currentPatientId) {
        if (_messages.isEmpty) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'No se pudo cargar la conversación clínica.';
          });
        } else if (!isSilent) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  Future<void> _loadFinancialStatuses() async {
    try {
      final plans = await _paymentRepo.getInstallmentPlans();
      final Map<String, Map<String, dynamic>> statusMap = {};
      for (final plan in plans) {
        final bId = plan.budgetId;
        if (bId.isEmpty) continue;
        final insts = plan.installments;
        final paidCount = insts
            .where((i) => i.status == 'PAID' || i.paidAmount > 0)
            .length;
        final hasInProcess = insts
            .where((i) => i.status == 'IN_PROCESS' || i.status == 'PROCESSING')
            .isNotEmpty;
        final hasRejected = insts
            .where((i) => i.status == 'REJECTED' || i.status == 'FAILED')
            .isNotEmpty;
        final lastPaid = insts.where((i) => i.status == 'PAID').lastOrNull;

        if (plan.status == 'COMPLETED' ||
            plan.pendingBalance <= 0 ||
            (paidCount == plan.numberOfInstallments && paidCount > 0)) {
          statusMap[bId] = {
            'state': 'PAID',
            'total_amount': plan.totalAmount,
            'paid_amount': plan.totalAmount,
            'paid_installments': paidCount,
            'total_installments': plan.numberOfInstallments,
            'receipt_number': 'REC-TX-${lastPaid?.installmentNumber ?? 1}',
            'date':
                lastPaid?.dueDate ??
                DateTime.now().toIso8601String().substring(0, 10),
            'plan_id': plan.id,
            'payment_method': plan.paymentMethodId != null
                ? 'Tarjeta de Crédito'
                : 'Yape / Débito',
          };
        } else if (hasInProcess) {
          statusMap[bId] = {
            'state': 'IN_PROCESS',
            'plan_id': plan.id,
            'total_amount': plan.totalAmount,
            'pending_balance': plan.pendingBalance,
          };
        } else if (hasRejected) {
          statusMap[bId] = {
            'state': 'REJECTED',
            'plan_id': plan.id,
            'total_amount': plan.totalAmount,
            'pending_balance': plan.pendingBalance,
          };
        } else if (paidCount > 0 && plan.pendingBalance > 0) {
          statusMap[bId] = {
            'state': 'ACTIVE_INSTALLMENTS',
            'plan_id': plan.id,
            'total_amount': plan.totalAmount,
            'paid_installments': paidCount,
            'total_installments': plan.numberOfInstallments,
            'pending_balance': plan.pendingBalance,
            'next_installment_number': paidCount + 1,
          };
        } else {
          statusMap[bId] = {
            'state': 'PENDING_PAYMENT',
            'plan_id': plan.id,
            'total_amount': plan.totalAmount,
            'pending_balance': plan.pendingBalance,
          };
        }
      }
      if (mounted) {
        setState(() {
          _budgetFinancialStatus = statusMap;
        });
      }
    } catch (_) {}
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
        senderRole: _currentUserRole,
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
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Enviar mensaje',
        );
      }
    }
  }

  Future<void> _openCreateOrderModal() async {
    if (!MembershipGuard.canPerform(context, operationName: 'Emitir orden clínica')) {
      return;
    }
    final createdOrder = await O071CreateClinicalOrderModal.show(
      context,
      patientId: widget.patientId,
      patientName: _thread?.patientName ?? widget.patientName,
      repository: _repo,
    );

    if (createdOrder != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Orden ${createdOrder.orderNumber} emitida correctamente',
          ),
          backgroundColor: const Color(0xFF00B4D8),
        ),
      );
      // Recargar chat para reflejar el mensaje inyectado
      _loadChat();
    }
  }

  void _handleBackNavigation() {
    if (widget.returnToDashboardOnBack) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      try {
        context.go('/dashboard');
      } catch (_) {}
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      try {
        context.go('/dashboard');
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isDark
        ? AppColors.figmaCyanAccent
        : const Color(0xFF00B4D8);
    final darkBg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark
        ? AppColors.figmaDarkBorder
        : const Color(0xFFE2E8F0);
    final textPrimary = isDark
        ? AppColors.figmaDarkTextPrimary
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? AppColors.figmaDarkTextSecondary
        : const Color(0xFF64748B);
    final inputBg = isDark ? AppColors.figmaDarkInput : const Color(0xFFF1F5F9);
    final bannerBg = isDark ? const Color(0xFF162032) : const Color(0xFFF1F5F9);
    final bannerText = isDark ? Colors.white54 : const Color(0xFF64748B);

    final isPatientUser = _currentUserRole == 'PATIENT';

    String displayName;
    if (isPatientUser) {
      // PACIENTE: El destinatario debe ser el ODONTÓLOGO responsable
      final dentistName = _thread?.dentistName?.trim();
      final recipientName = _thread?.recipientName?.trim();
      if (dentistName != null &&
          dentistName.isNotEmpty &&
          dentistName != 'Odontólogo Responsable') {
        displayName = dentistName;
      } else if (recipientName != null &&
          recipientName.isNotEmpty &&
          recipientName != 'Paciente') {
        displayName = recipientName;
      } else if (_isLoading && _thread == null) {
        displayName = 'Cargando...';
      } else {
        displayName = 'Conversación clínica';
      }
    } else {
      // ODONTÓLOGO: El destinatario debe ser el PACIENTE correspondiente
      final threadPatName = _thread?.patientName?.trim();
      final widgetPatName = widget.patientName.trim();

      if (threadPatName != null &&
          threadPatName.isNotEmpty &&
          threadPatName != 'Paciente' &&
          !threadPatName.startsWith('Dr.')) {
        displayName = threadPatName;
      } else if (widgetPatName.isNotEmpty &&
          widgetPatName != 'Paciente' &&
          !widgetPatName.startsWith('Dr.')) {
        displayName = widgetPatName;
      } else if (_isLoading && _thread == null) {
        displayName = 'Cargando...';
      } else {
        displayName = 'Conversación clínica';
      }
    }

    final initialLetter =
        (displayName.isNotEmpty &&
            displayName != 'Cargando...' &&
            displayName != 'Conversación clínica')
        ? displayName[0].toUpperCase()
        : (isPatientUser ? 'D' : 'P');

    return PopScope(
      canPop: !widget.returnToDashboardOnBack,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Scaffold(
        backgroundColor: darkBg,
        appBar: AppBar(
          backgroundColor: cardBg,
          elevation: 1,
          titleSpacing: 0,
          leading: IconButton(
            key: const Key('chat_appbar_back_button'),
            icon: Icon(Icons.arrow_back, color: textPrimary),
            onPressed: _handleBackNavigation,
          ),
        title: Row(
          children: [
            DentiScanAvatar(
              photoUrl: _thread?.recipientPhotoUrl ??
                  (isPatientUser ? _thread?.dentistPhotoUrl : _thread?.patientPhotoUrl),
              name: displayName,
              initials: initialLetter,
              radius: 18,
              backgroundColor: primaryColor.withValues(alpha: 0.25),
              textColor: primaryColor,
              fontSize: 15,
            ),
            const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          size: 12,
                          color: Colors.greenAccent,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _thread?.clinicName != null &&
                                    _thread!.clinicName!.isNotEmpty
                                ? '${_thread!.clinicName} • Canal Clínico Seguro'
                                : 'Canal Clínico Seguro • Encriptado',
                            style: TextStyle(
                              color: isDark
                                  ? Colors.greenAccent
                                  : const Color(0xFF15803D),
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (!isPatientUser)
              IconButton(
                tooltip: 'Emitir Orden Clínica',
                icon: Icon(Icons.receipt_long, color: primaryColor),
                onPressed: _openCreateOrderModal,
              ),
            IconButton(
              tooltip: 'Actualizar chat',
              icon: Icon(Icons.refresh, color: textSecondary),
              onPressed: () => _loadChat(),
            ),
          ],
        ),
        body: Stack(
          children: [
            Column(
              children: [
                // Banner de aviso de trazabilidad clínica (HU0028 CA1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  color: bannerBg,
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline, size: 14, color: bannerText),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mensajería auditada vinculada al expediente del paciente.',
                          style: TextStyle(color: bannerText, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),

                // Área de Mensajes
                Expanded(
                  child: _isLoading
                      ? Center(
                          child: CircularProgressIndicator(color: primaryColor),
                        )
                      : _errorMessage != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Colors.redAccent,
                                size: 36,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _errorMessage!,
                                style: TextStyle(color: textSecondary),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () => _loadChat(),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryColor,
                                ),
                                child: const Text(
                                  'Reintentar',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        )
                      : _messages.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline,
                                size: 48,
                                color: textSecondary.withValues(alpha: 0.3),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Inicia una conversación segura con el paciente.',
                                style: TextStyle(
                                  color: textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            return _buildMessageItem(
                              msg,
                              cardBg,
                              surfaceBorder,
                              primaryColor,
                              textPrimary,
                            );
                          },
                        ),
                ),

                // Barra de Redacción de Mensaje
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    border: Border(top: BorderSide(color: surfaceBorder)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        if (!isPatientUser)
                          IconButton(
                            tooltip: 'Emitir Orden Clínica',
                            icon: Icon(
                              Icons.add_circle,
                              color: primaryColor,
                              size: 28,
                            ),
                            onPressed: _openCreateOrderModal,
                          ),
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            style: TextStyle(color: textPrimary, fontSize: 14),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: InputDecoration(
                              hintText: 'Escribe un mensaje seguro...',
                              hintStyle: TextStyle(color: textSecondary),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              filled: true,
                              fillColor: inputBg,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            icon: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.send,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                            onPressed: _isSending ? null : _sendMessage,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_showBudgetUpdatedModal) _buildBudgetUpdatedOverlay(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildBudgetUpdatedOverlay(bool isDark) {
    final prevVer = widget.previousBudgetVersion ?? 1;
    final newVer = widget.newBudgetVersion ?? 2;
    final total = widget.newBudgetTotal ?? 0.0;
    final pName = widget.patientName.isNotEmpty
        ? widget.patientName
        : 'Paciente';

    return GestureDetector(
      key: const Key('o096_budget_updated_backdrop'),
      onTap: _dismissBudgetUpdatedModal,
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: Colors.black.withValues(alpha: 0.65),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: GestureDetector(
          onTap: () {},
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFE2E8F0),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.sync_alt_rounded,
                        color: Color(0xFF0284C7),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'DENTISCAN · CLÍNICA',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: Color(0xFF0284C7),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Presupuesto actualizado',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                      onPressed: _dismissBudgetUpdatedModal,
                      tooltip: 'Cerrar',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF162032)
                        : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF1E3A5F)
                          : const Color(0xFFBBF7D0),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline_rounded,
                            size: 16,
                            color: isDark
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFF16A34A),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Se generó una nueva propuesta',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFF15803D),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'El paciente deberá revisar y aceptar la versión vigente, no la anterior.',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B).withValues(alpha: 0.5)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildModalDetailRow('Paciente:', pName, isDark: isDark),
                      const Divider(height: 14),
                      _buildModalDetailRow(
                        'Plan anterior:',
                        'V$prevVer · Sustituido',
                        isDark: isDark,
                        badgeColor: isDark
                            ? const Color(0xFF78350F)
                            : const Color(0xFFFEF3C7),
                        badgeTextColor: isDark
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFF92400E),
                      ),
                      const Divider(height: 14),
                      _buildModalDetailRow(
                        'Nuevo plan:',
                        'V$newVer · S/ ${total.toStringAsFixed(2)}',
                        isDark: isDark,
                        textColor: isDark
                            ? const Color(0xFF4ADE80)
                            : const Color(0xFF16A34A),
                        isBold: true,
                      ),
                      const Divider(height: 14),
                      _buildModalDetailRow(
                        'Estado:',
                        'Enviado al paciente',
                        isDark: isDark,
                        textColor: const Color(0xFF0284C7),
                        isBold: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    key: const Key('o096_budget_updated_accept_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 1,
                    ),
                    onPressed: _dismissBudgetUpdatedModal,
                    child: const Text(
                      'Entendido',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModalDetailRow(
    String label,
    String value, {
    required bool isDark,
    Color? textColor,
    bool isBold = false,
    Color? badgeColor,
    Color? badgeTextColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (badgeColor != null)
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: badgeTextColor,
                ),
              ),
            ),
          )
        else
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                color:
                    textColor ??
                    (isDark ? Colors.white : const Color(0xFF0F172A)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMessageItem(
    ChatMessageModel msg,
    Color cardBg,
    Color surfaceBorder,
    Color primaryColor,
    Color textPrimary,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPatientUser = _currentUserRole == 'PATIENT';
    final isMe = isPatientUser
        ? (msg.senderRole == 'PATIENT')
        : (msg.senderRole != 'PATIENT');
    final isOrder = msg.messageType == 'CLINICAL_ORDER';
    final isReport =
        msg.messageType == 'CLINICAL_REPORT' ||
        msg.messageType == 'FILE' ||
        (msg.metadataJson != null &&
            (msg.metadataJson!['document_url'] != null ||
                msg.metadataJson!['mime'] == 'application/pdf' ||
                msg.metadataJson!['filename']?.toString().endsWith('.pdf') ==
                    true));
    final isBudget =
        msg.messageType == 'BUDGET' ||
        msg.messageType == 'TREATMENT_BUDGET' ||
        (msg.metadataJson != null &&
            (msg.metadataJson!['budget_id'] != null ||
                msg.metadataJson!['items'] != null ||
                msg.metadataJson!['type'] == 'TREATMENT_BUDGET'));
    final bubbleColor = isMe
        ? (isPatientUser
              ? const Color(0xFF0284C7)
              : (isDark
                    ? AppColors.figmaPurpleButton
                    : const Color(0xFF007791)))
        : cardBg;

    if (isOrder) {
      return _buildClinicalOrderCard(
        msg,
        isMe,
        cardBg,
        surfaceBorder,
        primaryColor,
      );
    }

    if (isReport) {
      return _buildClinicalReportCard(
        msg,
        isMe,
        cardBg,
        surfaceBorder,
        primaryColor,
      );
    }

    if (isBudget) {
      return _buildTreatmentBudgetCard(
        msg,
        isMe,
        cardBg,
        surfaceBorder,
        primaryColor,
      );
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
          color: isMe ? bubbleColor : cardBg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          border: isMe ? null : Border.all(color: surfaceBorder),
        ),
        child: Column(
          crossAxisAlignment: isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              msg.content,
              style: TextStyle(
                color: isMe ? Colors.white : textPrimary,
                fontSize: 14,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(msg.createdAt),
                  style: TextStyle(
                    color: isMe ? Colors.white70 : const Color(0xFF94A3B8),
                    fontSize: 10,
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Icon(
                    msg.isRead ? Icons.done_all : Icons.done,
                    size: 13,
                    color: msg.isRead ? Colors.lightBlueAccent : Colors.white70,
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
    final isPatientUser = _currentUserRole == 'PATIENT';
    final meta = msg.metadataJson ?? {};
    final orderId = meta['order_id']?.toString() ?? '';
    final orderNumber = meta['order_number']?.toString() ?? 'ORD';
    final rawStatus = meta['status']?.toString().toUpperCase() ?? 'PENDING';
    final isPaid = rawStatus == 'PAID' || rawStatus == 'PAGADA';
    final isCancelled = rawStatus == 'CANCELLED' || rawStatus == 'CANCELADA';
    final amount = (meta['amount'] as num?)?.toDouble() ?? 60.0;

    Color statusColor = const Color(0xFFD97706);
    String statusLabel = 'Pendiente';
    if (isPaid) {
      statusColor = const Color(0xFF16A34A);
      statusLabel = 'Pagada';
    } else if (isCancelled) {
      statusColor = const Color(0xFFDC2626);
      statusLabel = 'Cancelada';
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPaid
              ? const Color(0xFF16A34A).withValues(alpha: 0.6)
              : const Color(0xFF0284C7).withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (isPaid ? const Color(0xFF16A34A) : const Color(0xFF0284C7))
                .withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: ORDEN CLÍNICA
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.assignment_outlined,
                      color: Color(0xFF38BDF8),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'ORDEN CLÍNICA',
                    style: TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    orderNumber,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Título de evaluación
          const Text(
            'Evaluación Inicial Completa',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),

          // Procedimiento: Radiografía Panorámica
          const Row(
            children: [
              Icon(
                Icons.medical_services_outlined,
                color: Color(0xFF94A3B8),
                size: 15,
              ),
              SizedBox(width: 6),
              Text(
                'Radiografía Panorámica',
                style: TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Modalidad: Toma presencial en clínica
          const Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                color: Color(0xFF94A3B8),
                size: 15,
              ),
              SizedBox(width: 6),
              Text(
                'Toma presencial en clínica',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 10),

          // Precio
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Importe del servicio:',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              Text(
                'S/ ${amount.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: Color(0xFF38BDF8),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Acciones diferenciadas por Rol (Figma O-025 Odontólogo vs P-023 Paciente)
          if (!isPatientUser) ...[
            // Odontólogo: O-025
            if (!isPaid) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('o025_edit_order_button'),
                  onPressed: () =>
                      _showEditOrderDialog(orderId, orderNumber, amount),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: Color(0xFF38BDF8),
                  ),
                  label: const Text(
                    'Editar orden',
                    style: TextStyle(
                      color: Color(0xFF38BDF8),
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF0284C7)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF14532D).withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF16A34A)),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF4ADE80),
                      size: 16,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'PAGADO · CITA AGENDADA',
                      style: TextStyle(
                        color: Color(0xFF4ADE80),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ] else ...[
            // Paciente: P-023
            if (!isPaid) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const Key('p023_schedule_and_pay_button'),
                  onPressed: () {
                    context
                        .push(
                          '/patient/orders/$orderId/schedule-and-pay',
                          extra: {
                            'patient_id': widget.patientId,
                            'patient_name': widget.patientName,
                            'amount': amount,
                            'clinic_name': 'Clínica Dental Controlada QA',
                          },
                        )
                        .then((_) => _loadChat());
                  },
                  icon: const Icon(Icons.calendar_month_outlined, size: 18),
                  label: Text(
                    'Agendar y Pagar S/ ${amount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 1,
                  ),
                ),
              ),
            ] else ...[
              Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14532D).withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF16A34A)),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF4ADE80),
                          size: 16,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'PAGADO · CITA AGENDADA',
                          style: TextStyle(
                            color: Color(0xFF4ADE80),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => context.push('/patient/agenda'),
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: Colors.white70,
                          ),
                          label: const Text(
                            'Ver cita',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            P083PaymentReceiptModal.show(
                              context,
                              planId: orderNumber,
                              budgetId: orderId,
                              version: 1,
                              amountPaid: amount,
                              remainingBalance: 0.0,
                              receiptNumber:
                                  meta['receipt_number']?.toString() ??
                                  'REC-2026-$orderNumber',
                              paymentMethodTitle: 'Pago Online QA',
                              patientName: widget.patientName,
                              clinicName: 'Clínica Dental Controlada QA',
                            );
                          },
                          icon: const Icon(
                            Icons.receipt_outlined,
                            size: 14,
                            color: Color(0xFF38BDF8),
                          ),
                          label: const Text(
                            'Comprobante',
                            style: TextStyle(
                              color: Color(0xFF38BDF8),
                              fontSize: 12,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF0284C7)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _showEditOrderDialog(
    String orderId,
    String orderNumber,
    double currentPrice,
  ) async {
    final controller = TextEditingController(
      text: currentPrice.toStringAsFixed(2),
    );
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;
    String? dialogError;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
          final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
          final textSecondary = isDark
              ? const Color(0xFF94A3B8)
              : const Color(0xFF64748B);

          return AlertDialog(
            backgroundColor: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.edit_note_rounded,
                    color: Color(0xFF0284C7),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Editar orden',
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Paciente: ${widget.patientName}',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Referencia: $orderNumber',
                    style: TextStyle(color: textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Precio vigente: S/ ${currentPrice.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Color(0xFFB45309),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Nuevo precio (PEN):',
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(
                      color: textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: const InputDecoration(
                      prefixText: 'S/ ',
                      prefixStyle: TextStyle(
                        color: Color(0xFF0284C7),
                        fontWeight: FontWeight.bold,
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty)
                        return 'Ingrese un precio';
                      final n = double.tryParse(val.trim());
                      if (n == null || n <= 0)
                        return 'Monto debe ser mayor a 0';
                      return null;
                    },
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      dialogError!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx, false),
                child: Text('Cancelar', style: TextStyle(color: textSecondary)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        final newAmount = double.parse(controller.text.trim());
                        setDialogState(() {
                          isSaving = true;
                          dialogError = null;
                        });
                        try {
                          await _repo.updateClinicalOrder(
                            orderId,
                            amount: newAmount,
                          );
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          setDialogState(() {
                            isSaving = false;
                            dialogError = e.toString().replaceAll(
                              'Exception: ',
                              '',
                            );
                          });
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Guardar cambios'),
              ),
            ],
          );
        },
      ),
    );

    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Precio de la orden clínica actualizado exitosamente'),
          backgroundColor: Color(0xFF16A34A),
        ),
      );
      _loadChat();
    }
  }

  Widget _buildClinicalReportCard(
    ChatMessageModel msg,
    bool isMe,
    Color cardBg,
    Color surfaceBorder,
    Color primaryColor,
  ) {
    final meta = msg.metadataJson ?? {};
    final filename = meta['filename']?.toString() ?? 'Reporte_Clinico.pdf';
    final sizeFormatted =
        meta['size_formatted']?.toString() ??
        (meta['size_bytes'] != null
            ? '${((meta['size_bytes'] as num) / 1024).toStringAsFixed(1)} KB'
            : 'Documento PDF');
    final sha256 = meta['sha256']?.toString() ?? '';
    final shortSha = sha256.length > 16
        ? '${sha256.substring(0, 16)}...'
        : sha256;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: Key('chat_report_card_${msg.id}'),
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: isMe
              ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF0F9FF))
              : (isDark ? const Color(0xFF0F172A) : Colors.white),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isMe ? const Color(0xFF38BDF8) : surfaceBorder,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: Color(0xFFDC2626),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Reporte Clínico PDF',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0284C7),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        filename,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '$sizeFormatted · Documento Oficial',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (shortSha.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 12,
                      color: Color(0xFF15803D),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'SHA-256: $shortSha',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '✓ Documento PDF: $filename ($sizeFormatted)',
                    ),
                    backgroundColor: const Color(0xFF0284C7),
                  ),
                );
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.visibility_outlined,
                      size: 15,
                      color: Colors.white,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Ver Documento Adjunto',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  _formatTime(msg.createdAt),
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 10,
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  Icon(
                    msg.isRead ? Icons.done_all : Icons.done,
                    size: 13,
                    color: msg.isRead
                        ? Colors.lightBlueAccent
                        : const Color(0xFF94A3B8),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTreatmentBudgetCard(
    ChatMessageModel msg,
    bool isMe,
    Color cardBg,
    Color surfaceBorder,
    Color primaryColor,
  ) {
    final meta = msg.metadataJson ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPatientUser = _currentUserRole == 'PATIENT';

    final version = meta['version']?.toString() ?? '1';
    final totalAmount = (meta['total_amount'] as num?)?.toDouble() ?? 0.0;
    final status = meta['status']?.toString() ?? 'ENVIADO';
    final isApproved =
        status.toUpperCase() == 'APPROVED' ||
        status.toUpperCase() == 'ACEPTADO';
    final isPaid =
        status.toUpperCase() == 'PAID' || status.toUpperCase() == 'PAGADO';
    final budgetId = meta['budget_id']?.toString() ?? msg.id;
    final finInfo = _budgetFinancialStatus[budgetId] ?? {};
    final finState =
        finInfo['state'] ??
        (isPaid ? 'PAID' : (isApproved ? 'PENDING_PAYMENT' : 'NOT_ACCEPTED'));
    final isBudgetPaid = finState == 'PAID' || isPaid;

    final durVal = meta['treatment_duration_value'] != null
        ? int.tryParse(meta['treatment_duration_value'].toString())
        : null;
    final durUnit = meta['treatment_duration_unit']?.toString();
    final formattedTotalDuration =
        meta['treatment_duration_formatted']?.toString() ??
        ((durVal != null && durVal > 0)
            ? ProcedureDurationFormatter.format(durVal, durUnit)
            : null);

    // Parse items list, excluyendo ítems marcados como eliminados del borrador
    final rawItems = meta['items'];
    final List<Map<String, dynamic>> items = [];
    if (rawItems is List) {
      for (final it in rawItems) {
        if (it is Map) {
          final m = Map<String, dynamic>.from(it);
          if (m['is_excluded'] != true && m['status'] != 'EXCLUDED') {
            items.add(m);
          }
        }
      }
    }

    // Coherencia de duración: calcular duración sumada de procedimientos activos si está disponible
    int totalCalculatedMins = 0;
    bool hasItemDurations = false;
    for (final it in items) {
      final dStr = it['duration']?.toString() ?? '';
      final dVal =
          it['duration_value'] ??
          it['duration_minutes'] ??
          it['estimated_duration_minutes'];
      if (dVal != null) {
        final v = int.tryParse(dVal.toString());
        if (v != null && v > 0) {
          totalCalculatedMins += v;
          hasItemDurations = true;
          continue;
        }
      }
      final match = RegExp(r'(\d+)\s*min').firstMatch(dStr);
      if (match != null) {
        final v = int.tryParse(match.group(1)!);
        if (v != null) {
          totalCalculatedMins += v;
          hasItemDurations = true;
        }
      }
    }

    // Colores según Figma P-081 y O-013 (Paleta verde menta)
    final mintBg = isDark
        ? const Color(0xFF064E3B).withValues(alpha: 0.25)
        : const Color(0xFFF0FDF4);
    final mintBorder = isDark
        ? const Color(0xFF059669).withValues(alpha: 0.5)
        : const Color(0xFF86EFAC);
    final headerGreen = isDark
        ? const Color(0xFF4ADE80)
        : const Color(0xFF15803D);
    final badgeBg = isDark ? const Color(0xFF065F46) : const Color(0xFFDCFCE7);
    final badgeBorder = isDark
        ? const Color(0xFF059669)
        : const Color(0xFFBBF7D0);
    final textDark = isDark
        ? AppColors.figmaDarkTextPrimary
        : const Color(0xFF0F172A);
    final textMuted = isDark
        ? AppColors.figmaDarkTextSecondary
        : const Color(0xFF475569);
    final totalBoxBg = isDark
        ? const Color(0xFF064E3B).withValues(alpha: 0.45)
        : const Color(0xFFDCFCE7);
    final totalBoxBorder = isDark
        ? const Color(0xFF059669).withValues(alpha: 0.4)
        : const Color(0xFF86EFAC);

    // Título de plan para el paciente
    final rawPlanTitle = meta['plan_title'] ?? meta['title'];
    final planTitle =
        (rawPlanTitle != null &&
            rawPlanTitle.toString().trim().isNotEmpty &&
            rawPlanTitle != 'Presupuesto Integral' &&
            !rawPlanTitle.toString().startsWith('Presupuesto Inicial'))
        ? rawPlanTitle.toString().trim()
        : 'Plan de tratamiento odontológico';

    final int versionNum = int.tryParse(version) ?? 1;
    final planId = meta['plan_id']?.toString();
    final radId = meta['radiograph_id']?.toString();

    // Identificar si esta versión ha sido superada por una posterior en la MISMA serie de plan clínico
    bool hasNewerVersion = false;
    int highestVersionInChat = versionNum;
    String? currentBudgetIdFound;
    double currentTotalFound = totalAmount;

    for (final otherMsg in _messages) {
      final oMeta = otherMsg.metadataJson;
      if (oMeta == null) continue;
      final oType = otherMsg.messageType;
      final isOtherBudget =
          oType == 'BUDGET' ||
          oType == 'TREATMENT_BUDGET' ||
          oMeta['type'] == 'TREATMENT_BUDGET' ||
          oMeta['budget_id'] != null;
      if (!isOtherBudget) continue;

      final oPlanId = oMeta['plan_id']?.toString();
      final oRadId = oMeta['radiograph_id']?.toString();

      final bool isSameSeries;
      if (planId != null &&
          oPlanId != null &&
          planId.isNotEmpty &&
          oPlanId.isNotEmpty) {
        isSameSeries = (planId == oPlanId);
      } else if (radId != null &&
          oRadId != null &&
          radId.isNotEmpty &&
          oRadId.isNotEmpty) {
        isSameSeries = (radId == oRadId);
      } else {
        isSameSeries = false;
      }

      if (isSameSeries) {
        final oVer = int.tryParse(oMeta['version']?.toString() ?? '1') ?? 1;
        if (oVer > highestVersionInChat) {
          highestVersionInChat = oVer;
          hasNewerVersion = true;
          currentBudgetIdFound = oMeta['budget_id']?.toString();
          currentTotalFound =
              (oMeta['total_amount'] as num?)?.toDouble() ?? currentTotalFound;
        }
      }
    }

    final isSuperseded =
        meta['is_current'] == false ||
        status.toUpperCase() == 'SUPERSEDED' ||
        meta['is_superseded'] == true ||
        hasNewerVersion;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: Key('chat_budget_card_${msg.id}'),
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        decoration: BoxDecoration(
          color: isSuperseded
              ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC))
              : mintBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSuperseded
                ? (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1))
                : mintBorder,
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  (isSuperseded
                          ? const Color(0xFF64748B)
                          : const Color(0xFF16A34A))
                      .withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // =========================================================================
            // 1. ENCABEZADO: Figma P-081 (Paciente) vs Figma O-150 / O-012 (Odontólogo)
            // =========================================================================
            if (isPatientUser) ...[
              // ENCABEZADO P-081 PACIENTE: PLAN APROBADO / PLAN SUSTITUIDO + Título de plan + Badges
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isSuperseded
                                ? const Color(0xFFD97706)
                                : const Color(0xFF16A34A),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            isSuperseded
                                ? Icons.history_rounded
                                : Icons.verified_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    isSuperseded
                                        ? 'PLAN SUSTITUIDO'
                                        : 'PLAN APROBADO',
                                    style: TextStyle(
                                      color: isSuperseded
                                          ? (isDark
                                                ? const Color(0xFFFBBF24)
                                                : const Color(0xFFB45309))
                                          : headerGreen,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSuperseded
                                          ? (isDark
                                                ? const Color(0xFF78350F)
                                                : const Color(0xFFFEF3C7))
                                          : badgeBg,
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: isSuperseded
                                            ? const Color(0xFFFDE68A)
                                            : badgeBorder,
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      'v$version',
                                      style: TextStyle(
                                        color: isSuperseded
                                            ? const Color(0xFFB45309)
                                            : headerGreen,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                planTitle,
                                style: TextStyle(
                                  color: textDark,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isSuperseded
                          ? (isDark
                                ? const Color(0xFF78350F)
                                : const Color(0xFFFEF3C7))
                          : isBudgetPaid
                          ? const Color(0xFFDCFCE7)
                          : finState == 'ACTIVE_INSTALLMENTS'
                          ? const Color(0xFFE0F2FE)
                          : finState == 'IN_PROCESS'
                          ? const Color(0xFFFEF3C7)
                          : finState == 'REJECTED'
                          ? const Color(0xFFFEE2E2)
                          : isApproved
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSuperseded
                            ? const Color(0xFFFDE68A)
                            : isBudgetPaid
                            ? const Color(0xFF86EFAC)
                            : finState == 'ACTIVE_INSTALLMENTS'
                            ? const Color(0xFF7DD3FC)
                            : finState == 'IN_PROCESS'
                            ? const Color(0xFFFDE68A)
                            : finState == 'REJECTED'
                            ? const Color(0xFFFCA5A5)
                            : isApproved
                            ? const Color(0xFF86EFAC)
                            : const Color(0xFFFDE68A),
                      ),
                    ),
                    child: Text(
                      isSuperseded
                          ? 'NO VIGENTE'
                          : isBudgetPaid
                          ? 'PAGADO'
                          : finState == 'ACTIVE_INSTALLMENTS'
                          ? 'CUOTAS ACTIVAS'
                          : finState == 'IN_PROCESS'
                          ? 'EN PROCESO'
                          : finState == 'REJECTED'
                          ? 'RECHAZADO'
                          : isApproved
                          ? 'ACEPTADO'
                          : 'ENVIADO',
                      style: TextStyle(
                        color: isSuperseded
                            ? const Color(0xFFB45309)
                            : isBudgetPaid
                            ? const Color(0xFF15803D)
                            : finState == 'ACTIVE_INSTALLMENTS'
                            ? const Color(0xFF0284C7)
                            : finState == 'IN_PROCESS'
                            ? const Color(0xFFB45309)
                            : finState == 'REJECTED'
                            ? const Color(0xFFDC2626)
                            : isApproved
                            ? const Color(0xFF15803D)
                            : const Color(0xFFB45309),
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              // ENCABEZADO O-150 / O-012 ODONTÓLOGO: Presupuesto Final + Versión + Estado
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isSuperseded
                              ? (isDark
                                    ? const Color(0xFF78350F)
                                    : const Color(0xFFFEF3C7))
                              : badgeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.receipt_long_outlined,
                          color: isSuperseded
                              ? const Color(0xFFB45309)
                              : headerGreen,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSuperseded
                                ? 'Presupuesto Anterior'
                                : 'Presupuesto Final',
                            style: TextStyle(
                              color: isSuperseded
                                  ? const Color(0xFFB45309)
                                  : headerGreen,
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                          Text(
                            'Versión $version',
                            style: TextStyle(
                              color: textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isSuperseded
                          ? (isDark
                                ? const Color(0xFF78350F)
                                : const Color(0xFFFEF3C7))
                          : badgeBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSuperseded
                            ? const Color(0xFFFDE68A)
                            : badgeBorder,
                      ),
                    ),
                    child: Text(
                      isSuperseded
                          ? 'SUSTITUIDO'
                          : isBudgetPaid
                          ? 'PAGADO'
                          : finState == 'ACTIVE_INSTALLMENTS'
                          ? 'CUOTAS ACTIVAS'
                          : finState == 'IN_PROCESS'
                          ? 'EN PROCESO'
                          : isApproved
                          ? 'ACEPTADO'
                          : (status.toUpperCase() == 'SENT' ||
                                    status.toUpperCase() == 'ENVIADO'
                                ? 'ENVIADO'
                                : status.toUpperCase()),
                      style: TextStyle(
                        color: isSuperseded
                            ? const Color(0xFFB45309)
                            : headerGreen,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),
            Divider(
              color: isDark ? Colors.white12 : const Color(0xFFBBF7D0),
              height: 1,
              thickness: 1,
            ),
            const SizedBox(height: 12),

            // =========================================================================
            // 2. LISTA DE PROCEDIMIENTOS (Figma P-081 & O-013)
            // =========================================================================
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  msg.content,
                  style: TextStyle(color: textDark, fontSize: 13),
                ),
              )
            else
              ...items.asMap().entries.map((entry) {
                final idx = entry.key;
                final it = entry.value;

                final procName =
                    it['procedure_name']?.toString() ?? 'Procedimiento';
                final price =
                    (it['unit_price'] as num?)?.toDouble() ??
                    (it['subtotal'] as num?)?.toDouble() ??
                    0.0;
                final toothFdi = it['tooth_fdi'] ?? it['tooth_number'];
                final sev = it['severity']?.toString();
                final duration =
                    it['duration']?.toString() ??
                    (it['estimated_duration_minutes'] != null
                        ? '${it['estimated_duration_minutes']} min'
                        : null);
                final isGeneral =
                    it['is_general_service'] == true || toothFdi == null;
                final clinicalNotes =
                    it['notes']?.toString() ??
                    it['custom_description']?.toString();

                final isLast = idx == items.length - 1;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Fila 1: Nombre en negrita y precio a la derecha
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            procName,
                            style: TextStyle(
                              color: textDark,
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'S/ ${price.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: headerGreen,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    // Fila 2: Metadatos clínicos según tipo de servicio
                    if (!isGeneral) ...[
                      // Tratamiento dental con pieza FDI
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: badgeBorder,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              'Pieza FDI $toothFdi',
                              style: TextStyle(
                                color: headerGreen,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (sev != null && sev.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Severidad $sev',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          if (duration != null && duration.isNotEmpty)
                            Text(
                              'Duración: $duration',
                              style: TextStyle(color: textMuted, fontSize: 11),
                            ),
                        ],
                      ),
                    ] else ...[
                      // Servicio general del catálogo (SIN pieza FDI, SIN severidad inventada)
                      if (duration != null && duration.isNotEmpty)
                        Text(
                          'Duración: $duration',
                          style: TextStyle(color: textMuted, fontSize: 11),
                        ),
                    ],

                    if (clinicalNotes != null &&
                        clinicalNotes.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        clinicalNotes.trim(),
                        style: TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: textMuted,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    if (!isLast) ...[
                      const SizedBox(height: 10),
                      Divider(
                        color: isDark
                            ? Colors.white10
                            : const Color(0xFFE2E8F0),
                        height: 1,
                        thickness: 0.8,
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              }),

            const SizedBox(height: 12),

            // =========================================================================
            // 3. COSTO TOTAL DEL PLAN (Figma P-081)
            // =========================================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: totalBoxBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: totalBoxBorder, width: 1),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isPatientUser
                            ? 'Costo Total del Plan:'
                            : 'Costo Total Estimado:',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFF166534),
                        ),
                      ),
                      Text(
                        (formattedTotalDuration != null &&
                                formattedTotalDuration.trim().isNotEmpty)
                            ? 'Duración total: ${formattedTotalDuration.trim()}'
                            : 'Duración total no especificada',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF86EFAC).withValues(alpha: 0.85)
                              : const Color(0xFF15803D),
                        ),
                      ),
                      if (hasItemDurations && totalCalculatedMins > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Tiempo acumulado de procedimientos: ${ProcedureDurationFormatter.format(totalCalculatedMins, 'minutos')}',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: isDark
                                  ? const Color(
                                      0xFF86EFAC,
                                    ).withValues(alpha: 0.75)
                                  : const Color(0xFF166534),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    'S/ ${totalAmount.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: headerGreen,
                    ),
                  ),
                ],
              ),
            ),

            // =========================================================================
            // 4. ACCIONES: PACIENTE (Figma P-081) vs ODONTÓLOGO (Figma O-013 / O-150)
            // =========================================================================
            if (isPatientUser) ...[
              const SizedBox(height: 14),

              // Botón 1: «Ir a Mis Escaneos (Ver detalles)»
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: Key('p081_go_to_scans_btn_${msg.id}'),
                  icon: const Icon(Icons.document_scanner_outlined, size: 16),
                  label: const Text(
                    'Ir a Mis Escaneos (Ver detalles)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark
                        ? const Color(0xFF38BDF8)
                        : const Color(0xFF0284C7),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFF0284C7)
                          : const Color(0xFFBAE6FD),
                      width: 1.2,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    backgroundColor: isDark
                        ? const Color(0xFF0C4A6E).withValues(alpha: 0.2)
                        : const Color(0xFFF0F9FF),
                  ),
                  onPressed: () => _navigateToScansDetail(meta),
                ),
              ),

              const SizedBox(height: 8),

              if (isSuperseded) ...[
                // Botón P-081 para versión no vigente -> Abre Modal P-065
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('p081_superseded_version_btn_${msg.id}'),
                    icon: const Icon(Icons.update_rounded, size: 17),
                    label: Text(
                      'Versión no vigente (Ver versión $highestVersionInChat)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _openOutdatedPlanModal(
                      historicalVersion: versionNum,
                      historicalBudgetId:
                          meta['budget_id']?.toString() ?? msg.id,
                      currentVersion: highestVersionInChat,
                      currentBudgetId: currentBudgetIdFound ?? '',
                      currentTotalAmount: currentTotalFound,
                      historicalItems: items,
                      planId: planId,
                    ),
                  ),
                ),
              ] else if (isBudgetPaid) ...[
                // =============================================================
                // CASO D: PAGO COMPLETO (PAGADO)
                // Ocultar botón de pagar, mostrar badge verde PAGADO, importe,
                // fecha, método, acceso al comprobante y detalle del plan.
                // =============================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF064E3B).withValues(alpha: 0.5)
                        : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF059669)
                          : const Color(0xFF86EFAC),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            color: Color(0xFF15803D),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Tratamiento Pagado al 100%',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF15803D),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'PAGADO',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Total cancelado: S/ ${totalAmount.toStringAsFixed(2)}  •  ${finInfo['date'] ?? _formatDateOnly(msg.createdAt)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFF166534),
                        ),
                      ),
                      if (finInfo['payment_method'] != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Método: ${finInfo['payment_method']}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? const Color(0xFF86EFAC).withValues(alpha: 0.8)
                                : const Color(0xFF166534),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: Key('chat_view_receipt_btn_${msg.id}'),
                        icon: const Icon(Icons.receipt_long_outlined, size: 16),
                        label: const Text(
                          'Ver Comprobante',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0284C7),
                          side: const BorderSide(
                            color: Color(0xFF7DD3FC),
                            width: 1.2,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _showDigitalReceiptModal(
                          totalAmount: totalAmount,
                          version: version,
                          receiptNumber:
                              finInfo['receipt_number']?.toString() ??
                              'REC-2026-0001',
                          date:
                              finInfo['date']?.toString() ??
                              _formatDateOnly(msg.createdAt),
                          planId: planId,
                          budgetId: meta['budget_id']?.toString() ?? msg.id,
                          items: items,
                          paymentMethodTitle: finInfo['payment_method']
                              ?.toString(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        key: Key('chat_consult_plan_btn_${msg.id}'),
                        icon: const Icon(
                          Icons.assignment_turned_in_outlined,
                          size: 16,
                        ),
                        label: const Text(
                          'Mi Recuperación',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => P015PatientRecoveryScreen(
                                patientId: widget.patientId,
                                patientName: widget.patientName,
                                planId: meta['plan_id']?.toString() ?? budgetId,
                                version: versionNum,
                                totalAmount: totalAmount,
                                items: items,
                                budgetRepository: _budgetRepo,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ] else if (finState == 'ACTIVE_INSTALLMENTS') ...[
                // =============================================================
                // CASO E: CUOTAS ACTIVAS
                // Mostrar «Cuotas Activas» (ej. Cuota 1 de 3 pagada),
                // saldo pendiente y acceso al plan de pagos.
                // =============================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0C4A6E).withValues(alpha: 0.3)
                        : const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF0284C7)
                          : const Color(0xFFBAE6FD),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.pie_chart_outline_rounded,
                            color: Color(0xFF0284C7),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Cuotas Activas: Cuota ${finInfo['paid_installments']} de ${finInfo['total_installments']} pagada',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Color(0xFF0369A1),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Saldo pendiente: S/ ${(finInfo['pending_balance'] as num?)?.toDouble().toStringAsFixed(2) ?? '0.00'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFF7DD3FC)
                              : const Color(0xFF0C4A6E),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('p081_pay_next_installment_btn_${msg.id}'),
                    icon: const Icon(Icons.payment_rounded, size: 17),
                    label: Text(
                      'Pagar Siguiente Cuota (Cuota ${finInfo['next_installment_number'] ?? 2})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _openPaymentScreen(
                      budgetId,
                      versionNum,
                      totalAmount,
                      items,
                      meta,
                    ),
                  ),
                ),
              ] else if (finState == 'IN_PROCESS') ...[
                // =============================================================
                // CASO C: PAGO EN PROCESO
                // «Pago en proceso» con acciones bloqueadas contra cargos dobles
                // =============================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF78350F).withValues(alpha: 0.3)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFFDE68A),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    children: const [
                      Icon(
                        Icons.hourglass_top_rounded,
                        color: Color(0xFFD97706),
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pago en proceso de verificación o conciliación bancaria.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF92400E),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('p081_payment_in_process_btn_${msg.id}'),
                    icon: const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    label: const Text(
                      'Pago en proceso...',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF94A3B8),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: null, // Bloqueado contra cargos dobles
                  ),
                ),
              ] else if (finState == 'REJECTED') ...[
                // =============================================================
                // CASO F: RECHAZADO
                // Mantener plan aceptado, mostrar estado financiero y permitir reintento
                // =============================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF7F1D1D).withValues(alpha: 0.3)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFFCA5A5),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    children: const [
                      Icon(
                        Icons.error_outline_rounded,
                        color: Color(0xFFDC2626),
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Cobro no autorizado por el emisor. Puedes reintentar.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF991B1B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('p081_retry_payment_btn_${msg.id}'),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(
                      'Reintentar Pago · S/ ${totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _openPaymentScreen(
                      budgetId,
                      versionNum,
                      totalAmount,
                      items,
                      meta,
                    ),
                  ),
                ),
              ] else if (isApproved) ...[
                // =============================================================
                // CASO B: PLAN ACEPTADO, NO PAGADO
                // «Continuar al pago · S/ XX.XX» y «Plan aceptado · Pago pendiente»
                // =============================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF064E3B).withValues(alpha: 0.3)
                        : const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: const [
                      Icon(
                        Icons.pending_actions_rounded,
                        size: 16,
                        color: Color(0xFF15803D),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Plan aceptado · Pago pendiente',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('p081_continue_to_payment_btn_${msg.id}'),
                    icon: const Icon(Icons.payment_rounded, size: 17),
                    label: Text(
                      'Continuar al pago · S/ ${totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _openPaymentScreen(
                      budgetId,
                      versionNum,
                      totalAmount,
                      items,
                      meta,
                    ),
                  ),
                ),
              ] else ...[
                // =============================================================
                // CASO A: PLAN ENVIADO, NO ACEPTADO
                // «Aceptar Plan y Pagar S/ XX.XX»
                // =============================================================
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: Key('p081_accept_and_pay_btn_${msg.id}'),
                    icon: const Icon(Icons.check_circle_outline, size: 17),
                    label: Text(
                      'Aceptar Plan y Pagar S/ ${totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _onAcceptAndPayPressed(
                      msg,
                      meta,
                      items,
                      totalAmount,
                      version,
                      isApproved,
                      isSuperseded: false,
                    ),
                  ),
                ),
              ],
            ] else ...[
              // =======================================================================
              // BOTONES EXCLUSIVOS DEL ODONTÓLOGO (Figma O-013 / O-150)
              // =======================================================================
              const SizedBox(height: 12),
              if (isSuperseded) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFCBD5E1),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 16,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Versión histórica sustituida · Consulta en solo lectura',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    // Botón 1: «Enviar Plan (PDF)» (O-013 / O-072 / O-132)
                    Expanded(
                      child: OutlinedButton.icon(
                        key: Key('o013_send_pdf_plan_btn_${msg.id}'),
                        icon: const Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 16,
                        ),
                        label: const Text(
                          'Enviar Plan (PDF)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7),
                          side: BorderSide(
                            color: isDark
                                ? const Color(0xFF0284C7)
                                : const Color(0xFFBAE6FD),
                            width: 1.2,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          backgroundColor: isDark
                              ? const Color(0xFF0C4A6E).withValues(alpha: 0.2)
                              : const Color(0xFFF0F9FF),
                        ),
                        onPressed: () =>
                            _navigateToClinicalReport(msg, meta, items),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Botón 2: «Editar plan» (O-013 / O-011 / O-012)
                    Expanded(
                      child: ElevatedButton.icon(
                        key: Key('o013_edit_plan_btn_${msg.id}'),
                        icon: const Icon(Icons.edit_note_rounded, size: 17),
                        label: const Text(
                          'Editar plan',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          elevation: 1,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () =>
                            _navigateToEditPlan(msg, meta, items, isSuperseded),
                      ),
                    ),
                  ],
                ),
              ],
            ],

            const SizedBox(height: 8),

            // =========================================================================
            // 5. PIE DE TARJETA: Hora y Sello de Registro
            // =========================================================================
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatTime(msg.createdAt),
                  style: TextStyle(color: textMuted, fontSize: 10),
                ),
                Row(
                  children: [
                    Icon(Icons.shield_outlined, size: 12, color: headerGreen),
                    const SizedBox(width: 4),
                    Text(
                      'Presupuesto Registrado',
                      style: TextStyle(
                        color: headerGreen,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      Icon(
                        msg.isRead ? Icons.done_all : Icons.done,
                        size: 13,
                        color: headerGreen,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToScansDetail(Map<String, dynamic> meta) {
    final radId = meta['radiograph_id']?.toString();
    final anaId = meta['analysis_id']?.toString();

    // Navegar a Mis Escaneos (Figma P-011) en el dashboard del paciente
    context.go('/patient/dashboard?tab=1');

    if (radId == null && anaId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Visualizando historial consolidado en Mis Escaneos (P-011).',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _navigateToClinicalReport(
    ChatMessageModel msg,
    Map<String, dynamic> meta,
    List<Map<String, dynamic>> items,
  ) {
    final budgetId = meta['budget_id']?.toString();
    final radId = meta['radiograph_id']?.toString();
    final anaId = meta['analysis_id']?.toString();

    final itemMeta = <String, Map<String, dynamic>>{};
    for (int i = 0; i < items.length; i++) {
      final it = items[i];
      final id = it['id']?.toString() ?? 'it_$i';
      itemMeta[id] = Map<String, dynamic>.from(it);
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => O072ClinicalReportScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          budgetId: budgetId,
          radiographId: radId,
          analysisId: anaId,
          budgetRepository: _budgetRepo,
          communicationRepository: _repo,
          itemMetadata: itemMeta,
        ),
      ),
    );
  }

  Future<void> _navigateToEditPlan(
    ChatMessageModel msg,
    Map<String, dynamic> meta,
    List<Map<String, dynamic>> items,
    bool isSuperseded,
  ) async {
    if (isSuperseded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Esta versión ha sido sustituida por una más reciente y no puede editarse.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final budgetId = meta['budget_id']?.toString();
    String? radId = meta['radiograph_id']?.toString();
    String? anaId = meta['analysis_id']?.toString();
    TreatmentBudgetModel? fullBudget;

    // Si no vinieron explícitos en metadata, consultar presupuesto para recuperar identificadores de la radiografía
    if (budgetId != null && budgetId.isNotEmpty) {
      try {
        fullBudget = await _budgetRepo.getBudgetById(budgetId);
        radId = fullBudget.radiographId ?? radId;
        anaId = fullBudget.analysisId ?? anaId;
      } catch (_) {}
    }

    // Sintetizar approvedFindings desde items del presupuesto para que O-064 disponga de hallazgos clínicos
    final synthesizedFindings = <Map<String, dynamic>>[];
    final synthesizedAdditionalTreatments = <Map<String, dynamic>>[];

    // Usar items del mensaje o items del modelo de presupuesto completo
    final effectiveItems = items.isNotEmpty
        ? items
        : (fullBudget?.items.map((bi) => bi.toJson()).toList() ??
              <Map<String, dynamic>>[]);

    for (int i = 0; i < effectiveItems.length; i++) {
      final it = effectiveItems[i];
      final tooth = it['tooth_number'] ?? it['tooth_fdi'] ?? it['tooth'];
      final proc =
          it['procedure_name'] ??
          it['procedure'] ??
          it['name'] ??
          'Tratamiento';
      final sev = it['severity'];
      final prio = it['priority'] ?? 'Media';
      final dur = it['duration'] ?? '30 minutos';
      final durVal = it['duration_value'] ?? 30;
      final durUnit = it['duration_unit'] ?? 'minutos';
      final price =
          (it['unit_price'] as num?)?.toDouble() ??
          (it['price'] as num?)?.toDouble() ??
          0.0;
      final id =
          it['finding_id']?.toString() ??
          it['id']?.toString() ??
          'tx_${tooth ?? "cat"}_$i';

      if (tooth != null) {
        synthesizedFindings.add({
          'id': id,
          'caries_id': id,
          'finding_type': proc,
          'procedure': proc,
          'name': proc,
          'tooth_number': tooth,
          'tooth_fdi': tooth,
          'associated_fdi': tooth,
          'severity': sev,
          'priority': prio,
          'duration': dur,
          'duration_value': durVal,
          'duration_unit': durUnit,
          'price': price,
          'catalog_price': price,
          'confidence': (it['confidence'] as num?)?.toDouble() ?? 0.95,
          'validation_status': 'APPROVED',
          'description': it['description'] ?? '$proc en pieza FDI $tooth',
        });
      } else {
        synthesizedAdditionalTreatments.add({
          'id': id,
          'procedure': proc,
          'name': proc,
          'tooth_number': null,
          'tooth_fdi': null,
          'associated_fdi': null,
          'severity': sev,
          'priority': prio,
          'duration': dur,
          'duration_value': durVal,
          'duration_unit': durUnit,
          'price': price,
          'catalog_price': price,
          'notes': it['notes'] ?? it['custom_description'],
          'is_general_service': true,
        });
      }
    }

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => O011TreatmentPlanScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          initialBudgetId: budgetId,
          radiographId: radId,
          analysisId: anaId,
          approvedFindings: synthesizedFindings,
          additionalTreatments: synthesizedAdditionalTreatments,
          budgetRepository: _budgetRepo,
        ),
      ),
    );
  }

  void _openOutdatedPlanModal({
    required int historicalVersion,
    required String historicalBudgetId,
    required int currentVersion,
    required String currentBudgetId,
    required double currentTotalAmount,
    required List<Map<String, dynamic>> historicalItems,
    String? planId,
  }) {
    P065OutdatedPlanModal.show(
      context: context,
      historicalVersion: historicalVersion,
      historicalBudgetId: historicalBudgetId,
      currentVersion: currentVersion,
      currentBudgetId: currentBudgetId,
      currentTotalAmount: currentTotalAmount,
      onReviewCurrentVersion: () async {
        // Buscar el mensaje o presupuesto de la versión vigente en el chat o backend para la MISMA serie
        ChatMessageModel? currentMsg;
        for (final m in _messages) {
          final mVer = m.metadataJson?['version']?.toString();
          final mId = m.metadataJson?['budget_id']?.toString();
          final mPlan = m.metadataJson?['plan_id']?.toString();
          final isSameSeries =
              (planId != null &&
                  mPlan != null &&
                  planId.isNotEmpty &&
                  mPlan.isNotEmpty)
              ? (planId == mPlan)
              : true;
          if (isSameSeries &&
              (mVer == currentVersion.toString() ||
                  (currentBudgetId.isNotEmpty && mId == currentBudgetId))) {
            currentMsg = m;
            break;
          }
        }

        if (currentMsg != null) {
          final cMeta = currentMsg.metadataJson ?? {};
          final cItems = <Map<String, dynamic>>[];
          if (cMeta['items'] is List) {
            for (final it in cMeta['items'] as List) {
              if (it is Map) cItems.add(Map<String, dynamic>.from(it));
            }
          }
          final cTotal =
              (cMeta['total_amount'] as num?)?.toDouble() ?? currentTotalAmount;
          _onAcceptAndPayPressed(
            currentMsg,
            cMeta,
            cItems,
            cTotal,
            currentVersion.toString(),
            cMeta['status'] == 'APPROVED',
            isSuperseded: false,
          );
        } else if (currentBudgetId.isNotEmpty) {
          try {
            final curBudget = await _budgetRepo.getBudgetById(currentBudgetId);
            final cItems = curBudget.items
                .map(
                  (i) => {
                    'procedure_name': i.procedureName,
                    'unit_price': i.unitPrice,
                    'tooth_fdi': i.toothNumber,
                  },
                )
                .toList();
            final pseudoMsg = ChatMessageModel(
              id: 'msg_${curBudget.id}',
              threadId: _thread?.id ?? 'thread_1',
              senderUserId: 'dentist',
              senderName: 'Odontólogo',
              senderRole: 'DENTIST',
              content: 'Presupuesto Final (v$currentVersion)',
              createdAt: DateTime.now().toIso8601String(),
              messageType: 'TREATMENT_BUDGET',
              metadataJson: {
                'budget_id': curBudget.id,
                'version': curBudget.version,
                'total_amount': curBudget.totalAmount,
                'status': curBudget.status,
                'items': cItems,
              },
            );
            _onAcceptAndPayPressed(
              pseudoMsg,
              pseudoMsg.metadataJson!,
              cItems,
              curBudget.totalAmount,
              currentVersion.toString(),
              curBudget.status == 'APPROVED',
              isSuperseded: false,
            );
          } catch (e) {
            if (mounted) {
              AppErrorHandler.handleError(
                context,
                e,
                operationName: 'Cargar versión de plan',
              );
            }
          }
        }
      },
      onViewHistoricalPlan: () {
        _showHistoricalPlanReadOnly(historicalVersion, historicalItems);
      },
    );
  }

  void _showHistoricalPlanReadOnly(
    int historicalVersion,
    List<Map<String, dynamic>> items,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: Color(0xFFD97706),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Plan Histórico · Versión $historicalVersion',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'Solo Consulta (No Aceptable)',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFFD97706),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Esta propuesta fue sustituida por una versión posterior emitida por la clínica. Se muestra únicamente con fines informativos y de trazabilidad clínica.',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF475569)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Procedimientos de esta versión:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                ...items.map((it) {
                  final pName =
                      it['procedure_name']?.toString() ?? 'Procedimiento';
                  final pPrice = (it['unit_price'] as num?)?.toDouble() ?? 0.0;
                  final pFdi = it['tooth_fdi'] ?? it['tooth_number'];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            pFdi != null
                                ? '• $pName (Pieza $pFdi)'
                                : '• $pName',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          'S/ ${pPrice.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _onAcceptAndPayPressed(
    ChatMessageModel msg,
    Map<String, dynamic> meta,
    List<Map<String, dynamic>> items,
    double totalAmount,
    String version,
    bool isApproved, {
    bool isSuperseded = false,
  }) async {
    if (isSuperseded) {
      final vNum = int.tryParse(version) ?? 1;
      _openOutdatedPlanModal(
        historicalVersion: vNum,
        historicalBudgetId: meta['budget_id']?.toString() ?? msg.id,
        currentVersion: vNum + 1,
        currentBudgetId: '',
        currentTotalAmount: totalAmount,
        historicalItems: items,
        planId: meta['plan_id']?.toString(),
      );
      return;
    }

    if (isApproved) {
      final bId = meta['budget_id']?.toString() ?? msg.id;
      final vNum = int.tryParse(version) ?? 1;
      _openPaymentScreen(bId, vNum, totalAmount, items, meta);
      return;
    }

    final budgetId = meta['budget_id']?.toString() ?? '';
    final planId = meta['plan_id']?.toString() ?? budgetId;
    final createdAt =
        meta['created_at']?.toString() ??
        meta['sent_at']?.toString() ??
        msg.createdAt;

    bool keepInReviewLoop = true;
    while (keepInReviewLoop) {
      keepInReviewLoop = false;
      if (!mounted) return;

      // Modal de Revisión y Confirmación de Plan (Figma P-074 / P-075)
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 20,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.assignment_turned_in_outlined,
                    color: Color(0xFF15803D),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Revisión del Plan Vigente',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Plan Odontológico · Versión $version',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Procedimientos incluidos en este presupuesto:',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 8),
                  ...items.map((it) {
                    final pName =
                        it['procedure_name']?.toString() ?? 'Procedimiento';
                    final pPrice =
                        (it['unit_price'] as num?)?.toDouble() ?? 0.0;
                    final pFdi = it['tooth_fdi'] ?? it['tooth_number'];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              pFdi != null
                                  ? '• $pName (Pieza $pFdi)'
                                  : '• $pName',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          Text(
                            'S/ ${pPrice.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total a Aceptar:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'S/ ${totalAmount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Al confirmar, manifiestas tu conformidad con la propuesta clínica emitida por el odontólogo. No se realizará ningún cargo automático sin tu autorización previa en el módulo de pagos.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF475569),
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Confirmar Aceptación (Acción principal verde)
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton.icon(
                      key: const Key('p081_confirm_acceptance_btn'),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text(
                        'Confirmar Aceptación',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx, 'CONFIRM'),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 2. Abrir documento — NUEVO (Acción secundaria azul con icono de documento)
                  SizedBox(
                    key: const Key('p081_open_document_btn'),
                    width: double.infinity,
                    height: 42,
                    child: OutlinedButton.icon(
                      key: const Key('p075_open_document_btn'),
                      icon: const Icon(
                        Icons.description_outlined,
                        size: 18,
                        color: Color(0xFF0284C7),
                      ),
                      label: const Text(
                        'Abrir documento',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF1E293B)
                            : Colors.white,
                        side: const BorderSide(
                          color: Color(0xFFBAE6FD),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.pop(ctx, 'OPEN_DOCUMENT'),
                    ),
                  ),
                  const SizedBox(height: 4),

                  // 3. Cancelar (Acción discreta)
                  TextButton(
                    key: const Key('p081_cancel_review_btn'),
                    onPressed: () => Navigator.pop(ctx, 'CANCEL'),
                    child: const Text(
                      'Cancelar',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );

      if (action == 'OPEN_DOCUMENT') {
        if (!mounted) return;
        final shouldReview = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (ctx) => P074TreatmentPlanScreen(
              budgetId: budgetId,
              planId: planId,
              version: int.tryParse(version) ?? 1,
              patientName: widget.patientName,
              patientId: widget.patientId,
              totalAmount: totalAmount,
              items: items,
              createdAt: createdAt,
              treatmentDurationValue: (meta['treatment_duration_value'] as num?)
                  ?.toInt(),
              treatmentDurationUnit: meta['treatment_duration_unit']
                  ?.toString(),
              treatmentDurationFormatted: meta['treatment_duration_formatted']
                  ?.toString(),
            ),
          ),
        );

        if (shouldReview == true && mounted) {
          keepInReviewLoop = true;
          continue;
        }
        return; // Volver al chat sin aceptar
      }

      if (action != 'CONFIRM') return;
      if (!mounted) return;

      if (budgetId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Error: No se encontró identificador de presupuesto.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Persistir aceptación en backend con identidad y timestamp
      try {
        final updatedBudget = await _budgetRepo.updateBudgetStatus(
          budgetId,
          'APPROVED',
        );

        if (mounted) {
          setState(() {
            meta['status'] = 'APPROVED';
            meta['approved_at'] =
                updatedBudget.approvedAt ?? DateTime.now().toIso8601String();
            if (updatedBudget.treatmentDurationValue != null) {
              meta['treatment_duration_value'] =
                  updatedBudget.treatmentDurationValue;
            }
            if (updatedBudget.treatmentDurationUnit != null) {
              meta['treatment_duration_unit'] =
                  updatedBudget.treatmentDurationUnit;
            }
          });

          // Modal de Plan Aceptado (Figma P-064)
          _showPlanAcceptedConfirmationModal(
            totalAmount,
            version,
            budgetId: budgetId,
            planId: meta['plan_id']?.toString() ?? budgetId,
            procedureCount: items.length,
            items: items,
            treatmentDurationValue:
                updatedBudget.treatmentDurationValue ??
                (meta['treatment_duration_value'] as num?)?.toInt(),
            treatmentDurationUnit:
                updatedBudget.treatmentDurationUnit ??
                meta['treatment_duration_unit']?.toString(),
          );
        }
      } catch (e) {
        // Manejar rechazo HTTP 409 Conflict (BUDGET_SUPERSEDED)
        if (e is DioException &&
            (e.response?.statusCode == 409 ||
                e.response?.data?.toString().contains('BUDGET_SUPERSEDED') ==
                    true)) {
          final errData = e.response?.data;
          Map<String, dynamic> detail = {};
          if (errData is Map && errData['detail'] is Map) {
            detail = Map<String, dynamic>.from(errData['detail'] as Map);
          } else if (errData is Map) {
            detail = Map<String, dynamic>.from(errData);
          }

          final curVer =
              (detail['current_version'] as num?)?.toInt() ??
              (int.tryParse(version) ?? 1) + 1;
          final curId = detail['current_budget_id']?.toString() ?? '';
          final curTotal =
              (detail['current_total_amount'] as num?)?.toDouble() ??
              totalAmount;

          if (mounted) {
            setState(() {
              meta['is_current'] = false;
              meta['status'] = 'SUPERSEDED';
            });

            // Desplegar Modal P-065 Hay una nueva versión del presupuesto
            _openOutdatedPlanModal(
              historicalVersion: int.tryParse(version) ?? 1,
              historicalBudgetId: budgetId,
              currentVersion: curVer,
              currentBudgetId: curId,
              currentTotalAmount: curTotal,
              historicalItems: items,
              planId: meta['plan_id']?.toString(),
            );
          }
          return;
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al registrar aceptación: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showPlanAcceptedConfirmationModal(
    double totalAmount,
    String version, {
    String? budgetId,
    String? planId,
    int? procedureCount,
    List<Map<String, dynamic>>? items,
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
  }) {
    final vNum = int.tryParse(version) ?? 1;
    final pId = (planId != null && planId.isNotEmpty)
        ? planId
        : (widget.patientId.isNotEmpty ? 'TX-$vNum' : 'TX-01');
    final pCount = procedureCount ?? (items?.length ?? 1);

    P064TreatmentAcceptedModal.show(
      context: context,
      planId: pId,
      version: vNum,
      procedureCount: pCount,
      totalAmount: totalAmount,
      onContinueToPayment: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => P078TreatmentPaymentScreen(
              budgetId: budgetId ?? pId,
              planId: pId,
              version: vNum,
              patientId: widget.patientId,
              patientName: widget.patientName,
              totalAmount: totalAmount,
              procedureCount: pCount,
              items: items ?? [],
              treatmentDurationValue: treatmentDurationValue,
              treatmentDurationUnit: treatmentDurationUnit,
              clinicId: _thread?.clinicId,
              clinicName: 'Clínica Dental DentiScan',
            ),
          ),
        );
        if (mounted) {
          await _loadChat();
          await _loadFinancialStatuses();
        }
      },
      onViewMyPlan: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => P015PatientRecoveryScreen(
              patientId: widget.patientId,
              patientName: widget.patientName,
              planId: pId,
              budgetId: budgetId ?? pId,
              treatmentDurationValue: treatmentDurationValue,
              treatmentDurationUnit: treatmentDurationUnit,
              version: vNum,
              totalAmount: totalAmount,
              items: items ?? [],
              budgetRepository: _budgetRepo,
            ),
          ),
        );
      },
    );
  }

  Future<void> _openPaymentScreen(
    String budgetId,
    int versionNum,
    double totalAmount,
    List<Map<String, dynamic>> items,
    Map<String, dynamic> meta,
  ) async {
    final pId = meta['plan_id']?.toString() ?? budgetId;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => P078TreatmentPaymentScreen(
          budgetId: budgetId,
          planId: pId,
          version: versionNum,
          patientId: widget.patientId,
          patientName: widget.patientName,
          totalAmount: totalAmount,
          procedureCount: items.length,
          items: items,
          treatmentDurationValue: (meta['treatment_duration_value'] as num?)
              ?.toInt(),
          treatmentDurationUnit: meta['treatment_duration_unit']?.toString(),
          clinicId: meta['clinic_id']?.toString() ?? _thread?.clinicId,
          clinicName: 'Clínica Dental DentiScan',
        ),
      ),
    );
    if (mounted) {
      await _loadChat();
      await _loadFinancialStatuses();
    }
  }

  void _showDigitalReceiptModal({
    required double totalAmount,
    required String version,
    required String receiptNumber,
    required String date,
    String? planId,
    String? budgetId,
    List<Map<String, dynamic>> items = const [],
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
    String? paymentMethodTitle,
    String? clinicName,
  }) {
    final vNum = int.tryParse(version) ?? 1;
    P083PaymentReceiptModal.show(
      context,
      planId: planId ?? 'TX-$version',
      budgetId: budgetId ?? planId ?? 'budget-$version',
      version: vNum,
      amountPaid: totalAmount,
      remainingBalance: 0.0,
      totalInstallments: 1,
      paidInstallmentNumber: 1,
      receiptNumber: receiptNumber,
      paymentMethodTitle: paymentMethodTitle ?? 'Tarjeta de Crédito / Yape',
      patientName: widget.patientName,
      clinicName: clinicName ?? 'Clínica Dental DentiScan',
      paymentDate: date,
      items: items,
      treatmentDurationValue: treatmentDurationValue,
      treatmentDurationUnit: treatmentDurationUnit,
    );
  }

  String _formatDateOnly(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '07/11/2026';
    try {
      final dt = DateTime.parse(dateStr);
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    } catch (_) {
      return '07/11/2026';
    }
  }

  String _formatTime(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    try {
      final dt = DateTime.parse(dateStr);
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }
}
