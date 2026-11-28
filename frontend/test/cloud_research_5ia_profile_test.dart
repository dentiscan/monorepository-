import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';

void main() {
  test('cloud-demo-5ia opt-in solo acepta HTTPS publico y nunca QA o hosts locales', () {
    expect(
      ApiConfig.isCloudResearch5iaOptInAllowedForConfig(
        flagEnabled: true,
        profile: 'cloud-demo-5ia',
        url: 'https://dentiscan-peru.duckdns.org',
        envName: 'production',
      ),
      isTrue,
    );

    expect(
      ApiConfig.isCloudResearch5iaOptInAllowedForConfig(
        flagEnabled: true,
        profile: 'cloud-demo-5ia',
        url: 'https://dentiscan-demo.duckdns.org',
        envName: 'production',
      ),
      isTrue,
    );

    expect(
      ApiConfig.isCloudResearch5iaOptInAllowedForConfig(
        flagEnabled: false,
        profile: 'cloud-demo-5ia',
        url: 'https://dentiscan-demo.duckdns.org',
        envName: 'production',
      ),
      isFalse,
    );

    expect(
      ApiConfig.isCloudResearch5iaOptInAllowedForConfig(
        flagEnabled: true,
        profile: 'cloud-standard',
        url: 'https://dentiscan-demo.duckdns.org',
        envName: 'production',
      ),
      isFalse,
    );

    for (final badUrl in const [
      'http://dentiscan-demo.duckdns.org',
      'https://localhost:8443',
      'https://10.0.2.2:8443',
      'https://127.0.0.1:8443',
      'https://192.168.1.50',
      'https://demo-pendiente.example.invalid',
    ]) {
      expect(
        ApiConfig.isCloudResearch5iaOptInAllowedForConfig(
          flagEnabled: true,
          profile: 'cloud-demo-5ia',
          url: badUrl,
          envName: 'production',
        ),
        isFalse,
        reason: 'Debe bloquear URL no productiva: $badUrl',
      );
    }

    expect(
      ApiConfig.isCloudResearch5iaOptInAllowedForConfig(
        flagEnabled: true,
        profile: 'cloud-demo-5ia',
        url: 'https://dentiscan-demo.duckdns.org',
        envName: 'testing',
      ),
      isFalse,
    );
  });

  test('RadiographRepository falla cerrado en checkCloudResearch5iaAuthorized sin opt-in', () async {
    final repo = RadiographRepository(dio: Dio());
    expect(await repo.checkCloudResearch5iaAuthorized(), isFalse);
  });
}
