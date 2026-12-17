import 'package:flutter_test/flutter_test.dart';
import 'package:easy_trade_web/service/pine_script_interpreter.dart';

void main() {
  List<Map<String, dynamic>> sampleCandles(int count) {
    final baseTime = 1700000000;
    return List.generate(count, (i) {
      // Oscillating prices so EMA crossovers, RSI swings & Supertrend flips genuinely trigger
      final wave = (i % 16 < 8) ? (i % 8) * 12.0 : (8 - (i % 8)) * 12.0;
      final close = 1000.0 + wave + (i * 0.6);
      return {
        'time': baseTime + i * 300,
        'open': close - 3.0,
        'high': close + 8.0,
        'low': close - 8.0,
        'close': close,
        'volume': 12000 + i * 100,
      };
    });
  }

  test('PineScriptInterpreter executes EMA 9/21 strategy with plots & BUY/SELL markers', () {
    const code = '''
//@version=5
strategy("EMA 9/21 Live Strategy", overlay=true)
fast = ta.ema(close, 5)
slow = ta.ema(close, 12)
plot(fast, title="Fast EMA", color=color.green, linewidth=2)
plot(slow, title="Slow EMA", color=color.red, linewidth=2)
if ta.crossover(fast, slow)
    strategy.entry("Buy", strategy.long)
if ta.crossunder(fast, slow)
    strategy.entry("Sell", strategy.short)
''';
    final res = PineScriptInterpreter.execute(code: code, candles: sampleCandles(80));
    expect(res.title, 'EMA 9/21 Live Strategy');
    expect(res.isStrategy, isTrue);
    expect(res.overlayPlots.length, 2);
    expect(res.overlayPlots[0].title, 'Fast EMA');
    expect(res.overlayPlots[0].colorHex, '#089981');
    expect(res.overlayPlots[1].colorHex, '#f23645');
    expect(res.markers.isNotEmpty, isTrue);
    expect(res.totalTrades, greaterThan(0));
  });

  test('PineScriptInterpreter routes overlay=false RSI oscillator to sub-pane with hlines', () {
    const code = '''
//@version=5
indicator("RSI Oscillator Pro", overlay=false)
r = ta.rsi(close, 14)
plot(r, title="RSI(14)", color=color.purple)
hline(70, title="OB")
hline(30, title="OS")
''';
    final res = PineScriptInterpreter.execute(code: code, candles: sampleCandles(60));
    expect(res.overlayPlots, isEmpty);
    expect(res.subPanePlots.length, 1);
    expect(res.subPanePlots.first.title, 'RSI(14)');
    expect(res.horizontalLines, [70.0, 30.0]);
  });

  test('PineScriptInterpreter evaluates tuple MACD & Supertrend scripts', () {
    const macdCode = '''
//@version=5
indicator("MACD Test", overlay=false)
[macdLine, sigLine, hist] = ta.macd(close, 12, 26, 9)
plot(macdLine, title="MACD", color=color.blue)
plot(sigLine, title="Signal", color=color.orange)
plotshape(ta.crossover(macdLine, sigLine), title="MACD BUY", location=location.belowbar)
''';
    final macdRes = PineScriptInterpreter.execute(code: macdCode, candles: sampleCandles(90));
    expect(macdRes.subPanePlots.length, 2);
    expect(macdRes.markers.isNotEmpty, isTrue);

    const stCode = '''
//@version=5
indicator("ST Test", overlay=true)
[st, dir] = ta.supertrend(2.5, 10)
plot(st, title="ST")
plotshape(dir < 0 and dir[1] > 0, title="ST BUY", location=location.belowbar)
''';
    final stRes = PineScriptInterpreter.execute(code: stCode, candles: sampleCandles(90));
    expect(stRes.overlayPlots.length, 1);
    expect(stRes.overlayPlots.first.points.length, 90);
  });
}
