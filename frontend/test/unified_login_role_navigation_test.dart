import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';

void main() {
  group('DentiScan — Pruebas Automatizadas de Login Único Unificado', () {
    testWidgets('1. El login único muestra la etiqueta genérica CORREO ELECTRÓNICO y componentes requeridos', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O001LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar Logo y Título
      expect(find.text('DentiScan'), findsOneWidget);
      expect(find.text('Portal de Gestión DentiScan'), findsOneWidget);

      // Verificar etiqueta genérica CORREO ELECTRÓNICO en lugar de DENTIST EMAIL
      expect(find.text('CORREO ELECTRÓNICO'), findsOneWidget);
      expect(find.text('DENTIST EMAIL'), findsNothing);

      // Verificar botones y separadores
      expect(find.text('Log In'), findsOneWidget);
      expect(find.text('Registrarse como Odontólogo'), findsOneWidget);
      expect(find.text('OR'), findsOneWidget);
      expect(find.text('Paciente Invitado / Código'), findsOneWidget);

      // Verificar que NO existe botón o enlace "¿Eres nuevo paciente? Regístrate aquí"
      expect(find.text('¿Eres nuevo paciente? Regístrate aquí'), findsNothing);
    });

    testWidgets('2. Muestra el banner de invitación clínica cuando hay pendingInvitationCode', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O001LoginScreen(
              pendingInvitationCode: 'INV-TEST123',
              pendingClinicName: 'Clínica San Borja',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vinculación Clínica Pendiente'), findsOneWidget);
      expect(find.textContaining('Clínica San Borja'), findsOneWidget);
    });

    testWidgets('3. Precarga el correo electrónico cuando se pasa prefilledEmail', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O001LoginScreen(
              prefilledEmail: 'paciente.duplicado@test.pe',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('paciente.duplicado@test.pe'), findsOneWidget);
    });
  });
}

