import 'package:flutter_test/flutter_test.dart';

import 'package:easy_trade_web/models/execution_models.dart';

void main() {
  group('Core trading model null-safety smoke tests', () {
    test('LtpData.fromJson safely defaults missing OHLC fields to 0.0', () {
      final data = LtpData.fromJson({'ltp': 2450.5});
      expect(data.ltp, 2450.5);
      expect(data.open, 0.0);
      expect(data.high, 0.0);
      expect(data.low, 0.0);
      expect(data.close, 0.0);
      expect(data.changePercent, 0.0);
    });

    test('ScripInfo.fromJson parses partial payloads safely', () {
      final scrip = ScripInfo.fromJson({'tradingsymbol': 'GOLDM', 'exchange': 'MCX'});
      expect(scrip.tradingSymbol, 'GOLDM');
      expect(scrip.exchange, 'MCX');
      expect(scrip.symbolToken, '');
    });
  });
}
