import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/subscriptions/presentation/controllers/subscription_controller.dart';
import '../../features/subscriptions/presentation/widgets/membership_restriction_dialog.dart';

/// Guardián preventivo de interfaz de usuario para proteger operaciones de escritura
/// en cuentas de odontólogos con membresía vencida o modo solo lectura activo.
class MembershipGuard {
  /// Verifica de manera preventiva si el odontólogo puede realizar la operación.
  /// Si la membresía está vencida o en modo solo lectura:
  /// - Muestra el aviso profesional O-082/modal sin llamar al backend.
  /// - Retorna `false`.
  /// Si la membresía está vigente:
  /// - Retorna `true`.
  static bool canPerform(
    BuildContext context, {
    WidgetRef? ref,
    String? operationName,
    VoidCallback? onRenew,
  }) {
    SubscriptionState? subState;

    if (ref != null) {
      subState = ref.read(subscriptionControllerProvider);
    } else {
      try {
        final container = ProviderScope.containerOf(context, listen: false);
        subState = container.read(subscriptionControllerProvider);
      } catch (_) {
        // En caso de ejecutarse fuera del ProviderScope (por ejemplo en tests unitarios simples),
        // se asume permitido a menos que se inyecte explícitamente.
        return true;
      }
    }

    if (subState != null && (subState.isExpired || subState.isReadOnly)) {
      showMembershipRestrictionNotice(
        context,
        operationName: operationName,
        isTrial: subState.isTrial,
        subscriptionData: subState.data,
        onRenew: onRenew,
      );
      return false;
    }

    return true;
  }
}
