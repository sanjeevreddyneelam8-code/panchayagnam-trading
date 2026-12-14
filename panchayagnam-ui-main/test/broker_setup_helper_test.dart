import 'package:flutter_test/flutter_test.dart';
import 'package:easy_trade_web/models/demat_account.dart';
import 'package:easy_trade_web/utils/broker_setup_helper.dart';

void main() {
  group('BrokerSetupHelper.validateBrokerClientId', () {
    test('rejects blank, PY-ID, NONE, spaces, and short values', () {
      expect(BrokerSetupHelper.validateBrokerClientId(''), isNotNull);
      expect(BrokerSetupHelper.validateBrokerClientId('PY-7'), contains('PY-ID'));
      expect(BrokerSetupHelper.validateBrokerClientId('none'), contains('PY-ID'));
      expect(BrokerSetupHelper.validateBrokerClientId('D60 759'), contains('spaces'));
      expect(BrokerSetupHelper.validateBrokerClientId('AB'), contains('short'));
    });

    test('accepts valid client codes', () {
      expect(BrokerSetupHelper.validateBrokerClientId('D60759'), isNull);
      expect(BrokerSetupHelper.validateBrokerClientId(' U0760002 '), isNull);
      expect(BrokerSetupHelper.validateBrokerClientId('AB1234'), isNull);
    });
  });

  group('BrokerSetupHelper.validateTotpSecret', () {
    test('catches 6-digit live OTP pasted instead of permanent Base32 secret', () {
      final err = BrokerSetupHelper.validateTotpSecret('123456', required: true);
      expect(err, isNotNull);
      expect(err, contains('6-digit OTP'));
    });

    test('rejects URLs, non-Base32 characters, and too-short secrets', () {
      expect(
        BrokerSetupHelper.validateTotpSecret('https://api.panchayagnam.com', required: true),
        contains('URL'),
      );
      expect(
        BrokerSetupHelper.validateTotpSecret('INVALID_SECRET_123!', required: true),
        contains('Base32'),
      );
      expect(
        BrokerSetupHelper.validateTotpSecret('JBSWY3DP', required: true),
        contains('short'),
      );
    });

    test('accepts valid Base32 secret (with or without spaces)', () {
      expect(
        BrokerSetupHelper.validateTotpSecret('JBSWY3DPEHPK3PXP', required: true),
        isNull,
      );
      expect(
        BrokerSetupHelper.validateTotpSecret('JBSW Y3DP EHPK 3PXP', required: true),
        isNull,
      );
    });

    test('allows blank when optional or when updating existing saved secret', () {
      expect(BrokerSetupHelper.validateTotpSecret('', required: false), isNull);
      expect(
        BrokerSetupHelper.validateTotpSecret(
          '',
          required: true,
          isUpdate: true,
          hasExisting: true,
        ),
        isNull,
      );
      // Even in update mode, typing an invalid 6-digit OTP is still blocked!
      expect(
        BrokerSetupHelper.validateTotpSecret(
          '654321',
          required: true,
          isUpdate: true,
          hasExisting: true,
        ),
        contains('6-digit OTP'),
      );
    });
  });

  group('BrokerSetupHelper.validateBrokerMpin', () {
    test('enforces 4-digit numeric MPIN for Angel One', () {
      expect(
        BrokerSetupHelper.validateBrokerMpin('123', brokerCode: 'ANGELONE', required: true),
        contains('4 digits'),
      );
      expect(
        BrokerSetupHelper.validateBrokerMpin('12ab', brokerCode: 'ANGELONE', required: true),
        contains('4 digits'),
      );
      expect(
        BrokerSetupHelper.validateBrokerMpin('1234', brokerCode: 'ANGELONE', required: true),
        isNull,
      );
    });

    test('preserves saved MPIN on update when blank', () {
      expect(
        BrokerSetupHelper.validateBrokerMpin(
          '',
          brokerCode: 'ANGELONE',
          required: true,
          isUpdate: true,
          hasExisting: true,
        ),
        isNull,
      );
    });
  });

  group('BrokerSetupHelper.validateBrokerSecretValue', () {
    test('catches spaces, URLs, 6-digit OTPs, and clientId copy-paste', () {
      expect(
        BrokerSetupHelper.validateBrokerSecretValue(
          'abc 123',
          fieldLabel: 'API Key',
          required: true,
        ),
        contains('spaces'),
      );
      expect(
        BrokerSetupHelper.validateBrokerSecretValue(
          'https://example.com',
          fieldLabel: 'API Key',
          required: true,
        ),
        contains('URL'),
      );
      expect(
        BrokerSetupHelper.validateBrokerSecretValue(
          '123456',
          fieldLabel: 'API Secret',
          required: true,
        ),
        contains('6-digit OTP'),
      );
      expect(
        BrokerSetupHelper.validateBrokerSecretValue(
          'U0760002',
          fieldLabel: 'Secret Code',
          required: true,
          clientIdToCompare: 'U0760002',
        ),
        contains('Client ID'),
      );
    });
  });

  group('BrokerSetupHelper.validatePhoneNumber', () {
    test('allows blank in update mode when masked mobile is already saved', () {
      expect(
        BrokerSetupHelper.validatePhoneNumber(
          '',
          isUpdate: true,
          existingMaskedMobile: '******4979',
        ),
        isNull,
      );
      expect(
        BrokerSetupHelper.validatePhoneNumber(
          '9876543210',
          isUpdate: false,
        ),
        isNull,
      );
      expect(
        BrokerSetupHelper.validatePhoneNumber(
          '12345',
          isUpdate: true,
          existingMaskedMobile: '******4979',
        ),
        contains('10 digits'),
      );
    });
  });

  group('BrokerSetupHelper.formatBrokerConnectionError', () {
    test('translates technical IP, MPIN lock, rate-limit, and API-Only errors', () {
      expect(
        BrokerSetupHelper.formatBrokerConnectionError(
          'Invalid Input : INVALID_IP (exit 178.94.182.1)',
          brokerCode: 'PROFITMART',
        ),
        contains('Static IP Mismatch (178.94.182.1)'),
      );
      expect(
        BrokerSetupHelper.formatBrokerConnectionError(
          '82.38.232.36 is not a registered IP, please check your registered IP. (AG7002)',
          brokerCode: 'ANGELONE',
        ),
        allOf(
          contains('Static IP Mismatch (82.38.232.36)'),
          contains('(82.38.232.36)'),
        ),
      );
      expect(
        BrokerSetupHelper.formatBrokerConnectionError(
          'AngelOne [AB1007]: MPIN attempts exceeded limit. Please try again after 10 mins',
          brokerCode: 'ANGELONE',
        ),
        contains('Broker MPIN Locked'),
      );
      expect(
        BrokerSetupHelper.formatBrokerConnectionError(
          'Access denied because of exceeding access rate',
          brokerCode: 'ANGELONE',
        ),
        contains('Broker Rate Limit'),
      );
      expect(
        BrokerSetupHelper.formatBrokerConnectionError(
          'Access Restricted for API Only Users',
          brokerCode: 'PROFITMART',
        ),
        contains('020 49119119'),
      );
    });
  });

  group('BrokerSetupHelper.guideFor & DematAccount credential flags', () {
    test('provides OAuth callback URLs for OAuth brokers and null for Auto-TOTP brokers', () {
      final pm = BrokerSetupHelper.guideFor(
        brokerDisplayName: 'Profit Mart',
        brokerCode: 'PROFITMART',
      );
      expect(pm.usesOAuthPopup, isTrue);
      expect(pm.callbackUrl, endsWith('/api/v1/oauth/callback/PROFITMART'));
      expect(pm.quickSteps, isNotEmpty);
      expect(pm.commonMistakes, isNotEmpty);

      final gw = BrokerSetupHelper.guideFor(
        brokerDisplayName: 'Good Well',
        brokerCode: 'GOODWILL',
      );
      expect(gw.usesOAuthPopup, isTrue);
      expect(gw.callbackUrl, endsWith('/api/v1/oauth/callback/GOODWILL'));

      final ao = BrokerSetupHelper.guideFor(
        brokerDisplayName: 'Angel One',
        brokerCode: 'ANGELONE',
      );
      expect(ao.usesOAuthPopup, isFalse);
      expect(ao.callbackUrl, isNull);
    });

    test('parses hasPassword/hasMpin/hasTotpKey/hasApiKey/hasApiSecretKey from JSON', () {
      final acc = DematAccount.fromJson({
        'id': 12,
        'clientId': 'D60759',
        'brokerType': 'ANGELONE',
        'hasPassword': true,
        'hasMpin': true,
        'hasTotpKey': true,
        'hasApiKey': true,
        'hasApiSecretKey': false,
      });
      expect(acc.hasPassword, isTrue);
      expect(acc.hasMpin, isTrue);
      expect(acc.hasTotpKey, isTrue);
      expect(acc.hasApiKey, isTrue);
      expect(acc.hasApiSecretKey, isFalse);
    });
  });
}
