import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/router/app_router.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Intraoral Routes Verification', () {
    test('All required intraoral paths are registered in appRouter', () {
      final registeredPaths = <String>{};

      void collectPaths(List<RouteBase> routes) {
        for (final route in routes) {
          if (route is GoRoute) {
            registeredPaths.add(route.path);
            if (route.routes.isNotEmpty) {
              collectPaths(route.routes);
            }
          }
        }
      }

      collectPaths(appRouter.configuration.routes);

      // Verify Frontal capture step route
      expect(
        registeredPaths.contains('/patient/evaluation/capture-frontal') ||
            registeredPaths.contains('/patients/intraoral-evaluation-capture-frontal'),
        isTrue,
        reason: 'Capture frontal route must be registered',
      );

      // Verify P-021 routes
      expect(
        registeredPaths.contains('/patients/intraoral-evaluation-results'),
        isTrue,
        reason: 'P-021 alias /patients/intraoral-evaluation-results must be registered',
      );
      expect(
        registeredPaths.contains('/patient/evaluation/preliminary'),
        isTrue,
        reason: 'P-021 canonical /patient/evaluation/preliminary must be registered',
      );

      // Verify P-018 routes
      expect(
        registeredPaths.contains('/patients/intraoral-evaluation-findings-detail'),
        isTrue,
        reason: 'P-018 alias /patients/intraoral-evaluation-findings-detail must be registered',
      );
      expect(
        registeredPaths.contains('/patient/evaluation/detail'),
        isTrue,
        reason: 'P-018 canonical /patient/evaluation/detail must be registered',
      );

      // Verify P-059 routes
      expect(
        registeredPaths.contains('/patients/intraoral-evaluation-share'),
        isTrue,
        reason: 'P-059 alias /patients/intraoral-evaluation-share must be registered',
      );
      expect(
        registeredPaths.contains('/patient/evaluation/share'),
        isTrue,
        reason: 'P-059 canonical /patient/evaluation/share must be registered',
      );

      // Verify P-047 routes
      expect(
        registeredPaths.contains('/patients/intraoral-evaluation-offline'),
        isTrue,
        reason: 'P-047 alias /patients/intraoral-evaluation-offline must be registered',
      );
      expect(
        registeredPaths.contains('/patient/evaluation/local-saved'),
        isTrue,
        reason: 'P-047 canonical /patient/evaluation/local-saved must be registered',
      );

      // Verify P-071 routes
      expect(
        registeredPaths.contains('/patients/intraoral-evaluation-synced'),
        isTrue,
        reason: 'P-071 alias /patients/intraoral-evaluation-synced must be registered',
      );
      expect(
        registeredPaths.contains('/patient/evaluation/synced'),
        isTrue,
        reason: 'P-071 canonical /patient/evaluation/synced must be registered',
      );
    });
  });
}

