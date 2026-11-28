import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';

void main() {
  group('V6 Security Verification - SubscriptionRepository & Flutter Contract', () {
    test('1. [V5-08] Real mode without authorization blocks execution Fail-Closed', () async {
      SubscriptionRepository.setDemoMode(false);
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.setRealGatewayAuthorization(false);

      expect(SubscriptionRepository.isDemoMode, isFalse);

      final repo = SubscriptionRepository();
      expect(
        () async => await repo.checkout({
          'plan_code': 'PRO_MONTHLY',
          'card_number': '4111111111111111',
          'card_cvv': '123',
        }),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('2. [V5-08] Real mode without valid cardToken throws Exception, never synthetic token', () async {
      SubscriptionRepository.setDemoMode(false);
      SubscriptionRepository.setTestMode(false);
      SubscriptionRepository.setRealGatewayAuthorization(true);

      final repo = SubscriptionRepository();
      expect(
        () async => await repo.checkout({
          'plan_code': 'PRO_MONTHLY',
          'card_number': '4111111111111111',
          'card_cvv': '123',
        }),
        throwsA(isA<Exception>()),
      );
    });

    test('3. [V5-09] DEMO mode is isolated and safe', () async {
      SubscriptionRepository.setDemoMode(true);
      expect(SubscriptionRepository.isDemoMode, isTrue);

      final repo = SubscriptionRepository();
      final status = await repo.getStatus();
      expect(status, isNotNull);
      expect(status['status'], isNotNull);
    });
  });
}
