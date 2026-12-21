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

  test('PineScriptInterpreter executes HMA, CCI, DMI, dynamic ternary colors & var/else state without silent fallback', () {
    const hullCode = '''
//@version=5
indicator("Hull + Ternary Color", overlay=true)
h = ta.hma(close, 9)
plot(h, title="HMA 9", color=close >= h ? color.green : color.red)
''';
    final hullRes = PineScriptInterpreter.execute(code: hullCode, candles: sampleCandles(80));
    expect(hullRes.overlayPlots.length, 1);
    expect(hullRes.overlayPlots.first.title, 'HMA 9');
    expect(hullRes.overlayPlots.first.points.any((p) => p['color'] == '#089981'), isTrue);
    expect(hullRes.overlayPlots.first.points.any((p) => p['color'] == '#f23645'), isTrue);

    const dmiCciCode = '''
//@version=5
indicator("ADX + CCI Oscillator", overlay=false)
[dip, dim, adx] = ta.dmi(14, 14)
c = ta.cci(hlc3, 20)
plot(adx, title="ADX", color=color.blue)
plot(c, title="CCI", color=color.orange)
''';
    final oscRes = PineScriptInterpreter.execute(code: dmiCciCode, candles: sampleCandles(90));
    expect(oscRes.subPanePlots.length, 2);
    expect(oscRes.subPanePlots[0].title, 'ADX');
    expect(oscRes.subPanePlots[1].title, 'CCI');

    const varStateCode = '''
//@version=5
indicator("Stateful Trail", overlay=true)
var int dir = 1
if close > ta.sma(close, 5)
    dir := 1
else
    dir := -1
plotshape(dir == 1 and dir[1] == -1, title="BUY", location=location.belowbar)
plotshape(dir == -1 and dir[1] == 1, title="SELL", location=location.abovebar)
''';
    final stateRes = PineScriptInterpreter.execute(code: varStateCode, candles: sampleCandles(80));
    expect(stateRes.markers.isNotEmpty, isTrue);

    const unsupportedCode = '''
//@version=5
indicator("Unknown Custom Helper", overlay=true)
val = ta.nonexistent_custom_fn(close, 10)
plot(val, title="Bad")
''';
    final badRes = PineScriptInterpreter.execute(code: unsupportedCode, candles: sampleCandles(50));
    expect(badRes.overlayPlots, isEmpty);
    expect(badRes.subPanePlots, isEmpty);
    expect(badRes.warnings.isNotEmpty, isTrue);
  });

  test('PineScriptInterpreter executes deployed NiftyBees, HdfcBank Supertrend & Reliance BB scripts cleanly', () {
    const niftyBeesCode = '''
//@version=5
strategy("NIFTYBEES 15m Trend Pullback", overlay=true)
trend = ta.ema(close, 50)
fast = ta.ema(close, 9)
slow = ta.ema(close, 21)
r = ta.rsi(close, 14)
if ta.crossover(fast, slow) and close > trend and r > 50 and r < 72
    strategy.entry("Buy", strategy.long)
if ta.crossunder(fast, slow) or r > 76
    strategy.entry("Sell", strategy.short)
''';
    final r1 = PineScriptInterpreter.execute(code: niftyBeesCode, candles: sampleCandles(120));
    expect(r1.isStrategy, isTrue);
    expect(r1.warnings, isEmpty);

    const hdfcCode = '''
//@version=5
strategy("HDFCBANK Supertrend + EMA20", overlay=true)
[st, dir] = ta.supertrend(2.5, 10)
ema20 = ta.ema(close, 20)
r = ta.rsi(close, 14)
if dir < 0 and dir[1] > 0 and close >= ema20 and r < 70
    strategy.entry("Buy", strategy.long)
if dir > 0 and dir[1] < 0 and close <= ema20 and r > 30
    strategy.entry("Sell", strategy.short)
''';
    final r2 = PineScriptInterpreter.execute(code: hdfcCode, candles: sampleCandles(120));
    expect(r2.isStrategy, isTrue);
    expect(r2.warnings, isEmpty);

    const relCode = '''
//@version=5
strategy("RELIANCE BB + RSI Reversal", overlay=true)
[mid, upper, lower] = ta.bb(close, 20, 2.0)
r = ta.rsi(close, 14)
if close <= lower and r < 34
    strategy.entry("Buy", strategy.long)
if close >= upper and r > 66
    strategy.entry("Sell", strategy.short)
''';
    final r3 = PineScriptInterpreter.execute(code: relCode, candles: sampleCandles(120));
    expect(r3.isStrategy, isTrue);
    expect(r3.warnings, isEmpty);
  });
}
