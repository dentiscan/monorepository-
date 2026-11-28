import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/errors/app_error_handler.dart';
import 'package:frontend/core/guards/membership_guard.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/features/subscriptions/presentation/widgets/membership_restriction_dialog.dart';

void main() {
  group('AppErrorHandler Tests', () {
    test('Identifica correctamente error MEMBERSHIP_EXPIRED desde cabecera HTTP', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/patients'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/patients'),
          statusCode: 403,
          headers: Headers.fromMap({
            'x-error-code': ['MEMBERSHIP_EXPIRED'],
          }),
          data: {'detail': 'Acceso denegado'},
        ),
        type: DioExceptionType.badResponse,
      );

      expect(AppErrorHandler.isMembershipExpired(dioError), isTrue);
    });

    test('Identifica error MEMBERSHIP_EXPIRED desde cuerpo JSON structured', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/appointments'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/appointments'),
          statusCode: 403,
          data: {
            'error_code': 'MEMBERSHIP_EXPIRED',
            'is_read_only': true,
            'message': 'Membresía vencida',
          },
        ),
        type: DioExceptionType.badResponse,
      );

      expect(AppErrorHandler.isMembershipExpired(dioError), isTrue);
    });

    test('Identifica error desde texto con palabras clave de membresía vencida', () {
      expect(
        AppErrorHandler.isMembershipExpired('Exception: Membresía vencida: Su período de prueba ha finalizado.'),
        isTrue,
      );
      expect(
        AppErrorHandler.isMembershipExpired('La cuenta se encuentra en modo solo lectura.'),
        isTrue,
      );
    });

    test('NO confunde errores 403 de permisos clínicos u otros errores HTTP con membresía', () {
      final permError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/admin'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/admin'),
          statusCode: 403,
          data: {'detail': 'No tiene permisos de administrador'},
        ),
        type: DioExceptionType.badResponse,
      );

      expect(AppErrorHandler.isMembershipExpired(permError), isFalse);

      final notFound = DioException(
        requestOptions: RequestOptions(path: '/api/v1/patients/123'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/patients/123'),
          statusCode: 404,
          data: {'detail': 'Paciente no encontrado'},
        ),
        type: DioExceptionType.badResponse,
      );

      expect(AppErrorHandler.isMembershipExpired(notFound), isFalse);
    });

    test('Sanitiza mensajes técnicos eliminando DioException y RequestOptions', () {
      final techError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/finances/cancel'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/finances/cancel'),
          statusCode: 500,
        ),
        type: DioExceptionType.badResponse,
      );

      final msg = AppErrorHandler.getUserFriendlyMessage(techError);
      expect(msg.contains('DioException'), isFalse);
      expect(msg.contains('RequestOptions'), isFalse);
      expect(msg.contains('validateStatus'), isFalse);
      expect(msg, contains('El servicio no se encuentra disponible'));
    });
  });

  group('MembershipRestrictionDialog & Guard Widget Tests', () {
    testWidgets('Muestra diálogo con textos oficiales de Figma y botones exactos', (tester) async {
      bool renewTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showMembershipRestrictionNotice(
                    context,
                    operationName: 'Cancelar operación de pago',
                    isTrial: true,
                    onRenew: () => renewTapped = true,
                  );
                },
                child: const Text('Disparar Aviso'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Disparar Aviso'));
      await tester.pumpAndSettle();

      // Verificar Título oficial de prueba
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);

      // Verificar Descripción oficial
      expect(
        find.text(
          'Tu cuenta se encuentra en modo solo lectura. Para realizar nuevas operaciones clínicas, renueva tu membresía.',
        ),
        findsOneWidget,
      );

      // Verificar etiqueta de operación restringida
      expect(find.text('Cancelar operación de pago'), findsOneWidget);

      // Verificar Botones exactos
      expect(find.text('Seguir consultando'), findsOneWidget);
      expect(find.text('Renovar membresía'), findsOneWidget);

      // Probar pulsar Renovar membresía
      await tester.tap(find.text('Renovar membresía'));
      await tester.pumpAndSettle();

      expect(renewTapped, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Muestra título de suscripción vencida cuando no es prueba gratuita', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showMembershipRestrictionNotice(
                    context,
                    operationName: 'Enviar Orden Clínica',
                    isTrial: false,
                  );
                },
                child: const Text('Disparar Aviso Pago'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Disparar Aviso Pago'));
      await tester.pumpAndSettle();

      expect(find.text('Tu membresía ha finalizado'), findsOneWidget);
      expect(find.text('Seguir consultando'), findsOneWidget);

      // Probar botón Seguir consultando cierra modal limpiamente
      await tester.tap(find.text('Seguir consultando'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('MembershipGuard bloquea la operación y muestra aviso cuando está expirado', (tester) async {
      final container = ProviderContainer();
      // Simular estado expirado
      container.read(subscriptionControllerProvider.notifier).setSubscriptionData({
        'status': 'EXPIRED',
        'is_active': false,
        'is_read_only': true,
        'is_trial': true,
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => ElevatedButton(
                  onPressed: () {
                    final allowed = MembershipGuard.canPerform(
                      context,
                      ref: ref,
                      operationName: 'Agendar Cita',
                    );
                    if (allowed) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Operación ejecutada')),
                      );
                    }
                  },
                  child: const Text('Intentar Operación'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Intentar Operación'));
      await tester.pumpAndSettle();

      // No debe haberse ejecutado la acción (sin SnackBar)
      expect(find.text('Operación ejecutada'), findsNothing);

      // Debe haberse desplegado el diálogo
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);
      expect(find.text('Agendar Cita'), findsOneWidget);
    });
  });
}
