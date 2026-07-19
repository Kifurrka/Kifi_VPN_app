import 'package:flutter_test/flutter_test.dart';
import 'package:vless_vpn_app/domain/entities/account.dart';
import 'package:vless_vpn_app/domain/entities/device_link.dart';

void main() {
  group('AccountSubscriptionStatus', () {
    test('maps API strings and unknown fallback', () {
      expect(AccountSubscriptionStatus.fromApi('active'),
          AccountSubscriptionStatus.active);
      expect(AccountSubscriptionStatus.fromApi('limited'),
          AccountSubscriptionStatus.limited);
      expect(AccountSubscriptionStatus.fromApi('expired'),
          AccountSubscriptionStatus.expired);
      expect(AccountSubscriptionStatus.fromApi('disabled'),
          AccountSubscriptionStatus.disabled);
      expect(AccountSubscriptionStatus.fromApi(null),
          AccountSubscriptionStatus.unknown);
      expect(AccountSubscriptionStatus.fromApi('weird'),
          AccountSubscriptionStatus.unknown);
    });

    test('active and limited are usable; others are not', () {
      expect(AccountSubscriptionStatus.active.isUsable, isTrue);
      expect(AccountSubscriptionStatus.limited.isUsable, isTrue);
      expect(AccountSubscriptionStatus.expired.isUsable, isFalse);
      expect(AccountSubscriptionStatus.disabled.isUsable, isFalse);
      expect(AccountSubscriptionStatus.unknown.isUsable, isFalse);
    });
  });

  group('TelegramInfo.displayName', () {
    test('prefers full name, then username, then id', () {
      expect(
        const TelegramInfo(id: 1, username: 'u', fullName: 'Full Name')
            .displayName,
        'Full Name',
      );
      expect(
        const TelegramInfo(id: 1, username: 'user', fullName: '  ').displayName,
        '@user',
      );
      expect(const TelegramInfo(id: 42).displayName, 'ID 42');
    });
  });

  group('Account.usableSubscriptions', () {
    test('keeps only active/limited subscriptions', () {
      const account = Account(
        accountId: 'a',
        subscriptions: [
          AccountSubscription(
              id: '1', serviceName: 's1', status: AccountSubscriptionStatus.active),
          AccountSubscription(
              id: '2', serviceName: 's2', status: AccountSubscriptionStatus.expired),
          AccountSubscription(
              id: '3', serviceName: 's3', status: AccountSubscriptionStatus.limited),
        ],
      );
      expect(account.usableSubscriptions.map((s) => s.id), ['1', '3']);
      expect(account.hasSubscriptions, isTrue);
    });
  });

  group('AccountSubscription unlimited flags', () {
    test('null limits mean unlimited', () {
      const sub = AccountSubscription(
        id: '1',
        serviceName: 's',
        status: AccountSubscriptionStatus.active,
      );
      expect(sub.isUnlimitedData, isTrue);
      expect(sub.isUnlimitedTime, isTrue);
    });
  });

  group('DeviceLinkStart.isExpired', () {
    test('false when no expiry, true when past', () {
      const noExpiry = DeviceLinkStart(
          linkCode: 'c', deeplink: 'tg://', webFallback: 'https://');
      expect(noExpiry.isExpired, isFalse);

      final past = DeviceLinkStart(
        linkCode: 'c',
        deeplink: 'tg://',
        webFallback: 'https://',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(past.isExpired, isTrue);
    });
  });
}
