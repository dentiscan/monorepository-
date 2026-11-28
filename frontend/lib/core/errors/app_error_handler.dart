import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/subscriptions/presentation/controllers/subscription_controller.dart';
import '../../features/subscriptions/presentation/widgets/membership_restriction_dialog.dart';
import '../router/app_router.dart';

/// Manejador centralizado y profesional de excepciones y errores de la aplicación.
/// Garantiza CERO fugas de DioException, códigos HTTP internos (403, 500, etc.),
/// RequestOptions.validateStatus o trazas de pila al usuario final.
class AppErrorHandler {
  /// Detecta si un error (DioException, excepción de repositorio o mensaje) corresponde
  /// a una restricción de membresía vencida / período de prueba finalizado en modo solo lectura.
  static bool isMembershipExpired(dynamic error) {
    if (error == null) return false;

    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (statusCode == 403) {
        // 1. Cabecera HTTP explícita emitida por el API Gateway
        final headerVal = error.response?.headers.value('x-error-code');
        if (headerVal == 'MEMBERSHIP_EXPIRED') return true;

        // 2. Cuerpo JSON con código estructurado
        final data = error.response?.data;
        if (data is Map) {
          final errCode = (data['error_code'] ?? data['code'] ?? '').toString();
          if (errCode == 'MEMBERSHIP_EXPIRED') return true;
          if (data['is_read_only'] == true) return true;

          final detail = (data['detail'] ?? data['message'] ?? '').toString();
          if (_containsExpiredKeyword(detail)) return true;
        } else if (data is String) {
          if (_containsExpiredKeyword(data)) return true;
        }
      }
    }

    final str = error.toString();
    return _containsExpiredKeyword(str);
  }

  static bool _containsExpiredKeyword(String text) {
    final lower = text.toLowerCase();
    return lower.contains('membership_expired') ||
        lower.contains('membresía vencida') ||
        lower.contains('membresia vencida') ||
        lower.contains('período de prueba ha finalizado') ||
        lower.contains('periodo de prueba ha finalizado') ||
        lower.contains('modo solo lectura');
  }

  /// Transforma cualquier excepción o error técnico en un mensaje limpio, amigable
  /// y orientado al usuario final, eliminando por completo detalles de bajo nivel.
  static String getUserFriendlyMessage(dynamic error, {String fallback = 'Ocurrió un problema al procesar la solicitud.'}) {
    if (error == null) return fallback;

    if (isMembershipExpired(error)) {
      return 'Tu período de prueba o membresía ha finalizado. La cuenta se encuentra en modo solo lectura.';
    }

    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'Tiempo de espera agotado. Por favor verifique su conexión a internet.';
        case DioExceptionType.connectionError:
          return 'No se pudo conectar con el servidor. Verifique su conexión de red.';
        case DioExceptionType.badResponse:
          final status = error.response?.statusCode;
          final data = error.response?.data;

          if (status == 401) {
            return 'Sesión expirada o no autorizada. Por favor inicie sesión nuevamente.';
          } else if (status == 403) {
            return 'No tiene permisos suficientes para realizar esta acción.';
          } else if (status == 404) {
            return 'El elemento o recurso solicitado no fue encontrado.';
          } else if (status == 409) {
            if (data is Map && data['detail'] is String) {
              return data['detail'];
            }
            return 'Existe un conflicto con la información o el horario seleccionado.';
          } else if (status == 422 || status == 400) {
            if (data is Map) {
              if (data['detail'] is String) {
                return data['detail'];
              } else if (data['message'] is String) {
                return data['message'];
              }
            }
            return 'La información proporcionada no es válida o está incompleta.';
          } else if (status != null && status >= 500) {
            return 'El servicio no se encuentra disponible en este momento. Intente más tarde.';
          }
          break;
        case DioExceptionType.cancel:
          return 'La operación fue cancelada.';
        default:
          break;
      }
    }

    final raw = error.toString().replaceAll('Exception: ', '').trim();
    if (raw.contains('DioException') ||
        raw.contains('RequestOptions') ||
        raw.contains('validateStatus') ||
        raw.contains('SocketException') ||
        raw.contains('HandshakeException')) {
      return 'No se pudo conectar con el servidor. Verifique su conexión.';
    }

    return raw.isNotEmpty ? raw : fallback;
  }

  /// Manejo centralizado de errores:
  /// - Si es restricción por membresía vencida, muestra inmediatamente el diálogo profesional O-082.
  /// - Si es otro error y `showSnackBarOnOtherErrors` es true, muestra un SnackBar informativo limpio.
  /// - Retorna `true` si el error correspondió a membresía vencida.
  static bool handleError(
    BuildContext? context,
    dynamic error, {
    String? operationName,
    WidgetRef? ref,
    VoidCallback? onRenew,
    bool showSnackBarOnOtherErrors = true,
  }) {
    final ctx = context ?? rootNavigatorKey.currentContext;

    if (isMembershipExpired(error)) {
      // 1. Sincronizar el estado de suscripción de Riverpod
      if (ref != null) {
        ref.read(subscriptionControllerProvider.notifier).markAsExpired();
      }

      // 2. Determinar si es prueba o membresía pagada
      bool isTrial = true;
      if (ref != null) {
        isTrial = ref.read(subscriptionControllerProvider).isTrial;
      }

      // 3. Mostrar el aviso profesional sin apilamiento
      if (ctx != null && ctx.mounted) {
        showMembershipRestrictionNotice(
          ctx,
          operationName: operationName,
          isTrial: isTrial,
          onRenew: onRenew,
        );
      }
      return true;
    }

    // Otro tipo de error
    if (showSnackBarOnOtherErrors && ctx != null && ctx.mounted) {
      final cleanMsg = getUserFriendlyMessage(error);
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text(cleanMsg),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return false;
  }
}
