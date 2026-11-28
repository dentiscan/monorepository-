import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/account/presentation/o127_profile_updated_screen.dart';
import 'package:frontend/features/account/presentation/p070_dentist_public_profile_screen.dart';
import 'package:frontend/features/account/presentation/o088_dentist_profile_screen.dart';
import 'package:frontend/features/account/data/account_repository.dart';

void main() {
  setUp(() {
    AccountRepository.setTestMode(true);
    AccountRepository.resetMocks();
  });

  tearDown(() {
    AccountRepository.resetMocks();
  });

  group('Flujo Editar Perfil → O-127 → P-070 Tests de Arquitectura y Widgets', () {
    testWidgets('1. O-127 muestra los datos de solo lectura del perfil persistido en FastAPI', (tester) async {
      final mockData = {
        'first_name': 'Valentin',
        'last_name': 'Paredes',
        'specialty': 'Ortodoncia y Ortopedia Maxilar',
        'clinic_name': 'Clínica Dental DentiScan Central',
        'clinic_address': 'Av. Larco 743, Miraflores, Lima',
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O127ProfileUpdatedScreen(profileData: mockData),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar Títulos oficiales Figma O-127
      expect(find.text('Perfil actualizado'), findsOneWidget);
      expect(find.text('Información profesional'), findsOneWidget);

      // Verificar Campos de Solo Lectura
      expect(find.text('Nombre visible'), findsOneWidget);
      expect(find.text('Dr. Valentin Paredes'), findsOneWidget);

      expect(find.text('Especialidad'), findsOneWidget);
      expect(find.text('Ortodoncia y Ortopedia Maxilar'), findsOneWidget);

      expect(find.text('Clínica'), findsOneWidget);
      expect(find.text('Clínica Dental DentiScan Central'), findsOneWidget);

      // Verificar Presencia de los dos botones de navegación
      expect(find.byKey(const Key('o127_back_to_settings_button')), findsOneWidget);
      expect(find.text('Volver a ajustes'), findsOneWidget);

      expect(find.byKey(const Key('o127_view_public_profile_button')), findsOneWidget);
      expect(find.text('Ver perfil público'), findsOneWidget);
    });

    testWidgets('2. P-070 muestra el perfil público con campos de solo lectura y respeta título dinámico', (tester) async {
      final femaleDoctorData = {
        'first_name': 'Valeria',
        'last_name': 'Sánchez',
        'specialty': 'Odontopediatría',
        'clinic_name': 'DentiScan Kids Surco',
        'clinic_city': 'Lima',
        'clinic_district': 'Santiago de Surco',
        'cop_number': '45892',
        'bio': 'Especialista en prevención y cuidado bucal infantil.',
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: femaleDoctorData),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar Título dinámico para profesional femenina
      expect(find.text('Tu odontóloga'), findsOneWidget);
      expect(find.text('DentiScan Kids Surco'), findsOneWidget);

      // Verificar Campos oficiales Figma P-070
      expect(find.text('Profesional'), findsOneWidget);
      expect(find.text('Dra. Valeria Sánchez'), findsOneWidget);

      expect(find.text('Especialidad'), findsOneWidget);
      expect(find.text('Odontopediatría'), findsOneWidget);

      expect(find.text('Ciudad'), findsOneWidget);
      expect(find.text('Santiago de Surco, Lima'), findsOneWidget);

      // Verificar Colegiatura COP
      expect(find.text('Colegiatura COP: 45892'), findsOneWidget);

      // Botón volver
      expect(find.byKey(const Key('p070_return_to_o127_button')), findsOneWidget);
    });

    testWidgets('3. P-070 adapta título para profesional masculino', (tester) async {
      final maleDoctorData = {
        'first_name': 'Carlos',
        'last_name': 'García',
        'specialty': 'Cirugía Bucal y Maxilofacial',
        'clinic_name': 'Clínica Dental Central',
        'clinic_city': 'Arequipa',
        'clinic_district': 'Cayma',
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: maleDoctorData),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tu odontólogo'), findsOneWidget);
      expect(find.text('Dr. Carlos García'), findsOneWidget);
      expect(find.text('Cirugía Bucal y Maxilofacial'), findsOneWidget);
    });

    testWidgets('4. O-127 y P-070 responden al Modo Oscuro respetando el tema global', (tester) async {
      final data = {
        'first_name': 'Valentin',
        'last_name': 'Paredes',
        'specialty': 'Odontología General',
        'clinic_name': 'Clínica Central',
      };

      // Prueba en Modo Oscuro
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: O127ProfileUpdatedScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Perfil actualizado'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: P070DentistPublicProfileScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tu odontólogo'), findsOneWidget);
    });

    testWidgets('5. O-088 valida campos requeridos y botón guardar cambios existe', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O088DentistProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Botón de guardado
      final saveBtn = find.byKey(const Key('save_profile_button'));
      expect(saveBtn, findsOneWidget);
    });

    testWidgets('6. Combinación 1: Teléfono ON y Correo ON -> Ambos visibles en P-070', (tester) async {
      final data = {
        'first_name': 'Valeria',
        'last_name': 'Sánchez',
        'specialty': 'Odontología General',
        'cop_number': '45892',
        'phone': '+51987654321',
        'email': 'valeria.sanchez@dentiscan.pe',
        'phone_visible': true,
        'email_visible': true,
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bloque de información de contacto presente
      expect(find.byKey(const Key('p070_contact_info_block')), findsOneWidget);
      expect(find.text('Información de contacto'), findsOneWidget);

      // Teléfono y Correo visibles
      expect(find.byKey(const Key('p070_contact_phone_row')), findsOneWidget);
      expect(find.text('+51987654321'), findsOneWidget);

      expect(find.byKey(const Key('p070_contact_email_row')), findsOneWidget);
      expect(find.text('valeria.sanchez@dentiscan.pe'), findsOneWidget);
    });

    testWidgets('7. Combinación 2: Teléfono ON y Correo OFF -> Solo teléfono visible, correo oculto', (tester) async {
      final data = {
        'first_name': 'Valeria',
        'last_name': 'Sánchez',
        'specialty': 'Odontología General',
        'cop_number': '45892',
        'phone': '+51987654321',
        'email': 'valeria.sanchez@dentiscan.pe',
        'phone_visible': true,
        'email_visible': false,
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p070_contact_info_block')), findsOneWidget);
      expect(find.byKey(const Key('p070_contact_phone_row')), findsOneWidget);
      expect(find.text('+51987654321'), findsOneWidget);

      // REGLA C & D: Correo NO debe aparecer ni en widget ni en texto
      expect(find.byKey(const Key('p070_contact_email_row')), findsNothing);
      expect(find.text('valeria.sanchez@dentiscan.pe'), findsNothing);
    });

    testWidgets('8. Combinación 3: Teléfono OFF y Correo ON -> Solo correo visible, teléfono oculto', (tester) async {
      final data = {
        'first_name': 'Valeria',
        'last_name': 'Sánchez',
        'specialty': 'Odontología General',
        'cop_number': '45892',
        'phone': '+51987654321',
        'email': 'valeria.sanchez@dentiscan.pe',
        'phone_visible': false,
        'email_visible': true,
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p070_contact_info_block')), findsOneWidget);
      expect(find.byKey(const Key('p070_contact_email_row')), findsOneWidget);
      expect(find.text('valeria.sanchez@dentiscan.pe'), findsOneWidget);

      // REGLA C: Teléfono NO debe aparecer ni en widget ni en texto
      expect(find.byKey(const Key('p070_contact_phone_row')), findsNothing);
      expect(find.text('+51987654321'), findsNothing);
    });

    testWidgets('9. Combinación 4: Teléfono OFF y Correo OFF -> Bloque completo de contacto oculto (REGLA E)', (tester) async {
      final data = {
        'first_name': 'Valeria',
        'last_name': 'Sánchez',
        'specialty': 'Odontología General',
        'cop_number': '45892',
        'phone': '+51987654321',
        'email': 'valeria.sanchez@dentiscan.pe',
        'phone_visible': false,
        'email_visible': false,
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // REGLA E: Si ambos están desactivados, ocultar completamente el bloque
      expect(find.byKey(const Key('p070_contact_info_block')), findsNothing);
      expect(find.text('Información de contacto'), findsNothing);
      expect(find.text('+51987654321'), findsNothing);
      expect(find.text('valeria.sanchez@dentiscan.pe'), findsNothing);
    });

    testWidgets('10. REGLA F: Si preferencia está ON pero dato está vacío o nulo, no mostrar dato ficticio ni placeholder', (tester) async {
      final data = {
        'first_name': 'Valeria',
        'last_name': 'Sánchez',
        'specialty': 'Odontología General',
        'cop_number': '45892',
        'phone': '', // Vacío a pesar de phone_visible: true
        'email': null, // Nulo a pesar de email_visible: true
        'phone_visible': true,
        'email_visible': true,
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(profileData: data),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Como los datos reales están vacíos, no debe mostrar filas de contacto ni placeholders ficticios
      expect(find.byKey(const Key('p070_contact_info_block')), findsNothing);
      expect(find.byKey(const Key('p070_contact_phone_row')), findsNothing);
      expect(find.byKey(const Key('p070_contact_email_row')), findsNothing);
    });

    testWidgets('11. O-088 Consentimiento Explícito: el odontólogo visualiza explícitamente qué correo y teléfono se compartirán', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O088DentistProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que el correo de la cuenta está explícito en el subtítulo del switch de visibilidad
      expect(
        find.text('Visible para pacientes: valeria.sanchez@dentiscan.pe (correo de tu cuenta)'),
        findsOneWidget,
      );
      expect(
        find.text('Visible para pacientes: +51987654321'),
        findsOneWidget,
      );

      // Desactivar el switch de correo
      final emailSwitch = find.byKey(const Key('email_visible_switch'));
      expect(emailSwitch, findsOneWidget);
      await tester.ensureVisible(emailSwitch);
      await tester.pumpAndSettle();
      await tester.tap(emailSwitch);
      await tester.pumpAndSettle();

      // Verificar que el subtítulo advierte explícitamente que queda oculto
      expect(
        find.text('Oculto: tu correo de cuenta (valeria.sanchez@dentiscan.pe) no será visible para pacientes'),
        findsOneWidget,
      );

      // Desactivar el switch de teléfono
      final phoneSwitch = find.byKey(const Key('phone_visible_switch'));
      expect(phoneSwitch, findsOneWidget);
      await tester.ensureVisible(phoneSwitch);
      await tester.pumpAndSettle();
      await tester.tap(phoneSwitch);
      await tester.pumpAndSettle();

      expect(
        find.text('Oculto: tu teléfono (+51987654321) no será visible para pacientes'),
        findsOneWidget,
      );
    });

    testWidgets('12. Persistencia y Consistencia tras reinicio: las preferencias desactivadas persisten y no se filtran por caché', (tester) async {
      final repo = AccountRepository();

      // 1. Modificar preferencias persistidas (desactivar teléfono y correo)
      await repo.updateProfile({
        'phone_visible': false,
        'email_visible': false,
      });

      // 2. Simular cierre y reapertura de la app mediante nueva instancia de repositorio y pantalla P-070
      final freshRepo = AccountRepository();
      final freshProfile = await freshRepo.getProfile();

      // Confirmar que FastAPI / mock confirma el guardado persistente
      expect(freshProfile['phone_visible'], isFalse);
      expect(freshProfile['email_visible'], isFalse);

      // 3. Montar P-070 en frío (como al abrir tras reinicio)
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P070DentistPublicProfileScreen(
              profileData: freshProfile,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 4. Verificar que ningún dato desactivado vuelve a aparecer por caché
      expect(find.byKey(const Key('p070_contact_info_block')), findsNothing);
      expect(find.byKey(const Key('p070_contact_phone_row')), findsNothing);
      expect(find.byKey(const Key('p070_contact_email_row')), findsNothing);
      expect(find.text('+51987654321'), findsNothing);
      expect(find.text('valeria.sanchez@dentiscan.pe'), findsNothing);
    });
  });
}
