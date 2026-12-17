import 'dart:math' as math;

class PinePlotSeries {
  final String id;
  final String title;
  final String colorHex;
  final double lineWidth;
  final List<Map<String, dynamic>> points; // [{time, value}]

  const PinePlotSeries({
    required this.id,
    required this.title,
    required this.colorHex,
    required this.lineWidth,
    required this.points,
  });
}

class PineExecutionResult {
  final String title;
  final bool isOverlay;
  final bool isStrategy;
  final List<PinePlotSeries> overlayPlots;
  final List<PinePlotSeries> subPanePlots;
  final List<Map<String, dynamic>> markers;
  final List<double> horizontalLines;
  final int totalSignals;
  final int totalTrades;
  final int wins;
  final double winRatePct;
  final double netReturnPct;
  final String lastSignal; // 'BUY' | 'SELL' | 'HOLD'
  final String summary;

  const PineExecutionResult({
    required this.title,
    required this.isOverlay,
    required this.isStrategy,
    required this.overlayPlots,
    required this.subPanePlots,
    required this.markers,
    required this.horizontalLines,
    required this.totalSignals,
    required this.totalTrades,
    required this.wins,
    required this.winRatePct,
    required this.netReturnPct,
    required this.lastSignal,
    required this.summary,
  });
}

/// Real bar-by-bar Pine Script (v4/v5/v6) & Formula Interpreter for OHLCV Candles.
/// Evaluates variables, inputs, math/comparison/logical/ternary expressions, series
/// lookbacks (`close[1]`), tuple destructuring (`ta.macd`, `ta.supertrend`, `ta.bb`),
/// multiple `plot(...)`, `plotshape(...)`, `hline(...)`, and `strategy.entry` / `if` blocks.
class PineScriptInterpreter {
  static PineExecutionResult execute({
    required String code,
    required List<Map<String, dynamic>> candles,
    String fallbackName = 'Custom Pine Script',
    String fallbackPlotKind = 'ema',
    int fallbackPeriod = 21,
    String defaultColorHex = '#0ea5e9',
  }) {
    if (candles.isEmpty) {
      return PineExecutionResult(
        title: fallbackName,
        isOverlay: true,
        isStrategy: false,
        overlayPlots: const [],
        subPanePlots: const [],
        markers: const [],
        horizontalLines: const [],
        totalSignals: 0,
        totalTrades: 0,
        wins: 0,
        winRatePct: 0,
        netReturnPct: 0,
        lastSignal: 'HOLD',
        summary: 'Waiting for candles',
      );
    }

    final n = candles.length;
    final times = List<int>.generate(n, (i) => (candles[i]['time'] as num).toInt());
    final opens = List<double>.generate(n, (i) => (candles[i]['open'] as num).toDouble());
    final highs = List<double>.generate(n, (i) => (candles[i]['high'] as num).toDouble());
    final lows = List<double>.generate(n, (i) => (candles[i]['low'] as num).toDouble());
    final closes = List<double>.generate(n, (i) => (candles[i]['close'] as num).toDouble());
    final vols = List<double>.generate(n, (i) => ((candles[i]['volume'] ?? 0) as num).toDouble());

    final env = <String, List<double>>{
      'open': opens,
      'high': highs,
      'low': lows,
      'close': closes,
      'volume': vols,
      'hl2': List<double>.generate(n, (i) => (highs[i] + lows[i]) / 2.0),
      'hlc3': List<double>.generate(n, (i) => (highs[i] + lows[i] + closes[i]) / 3.0),
      'ohlc4': List<double>.generate(n, (i) => (opens[i] + highs[i] + lows[i] + closes[i]) / 4.0),
      'tr': List<double>.generate(n, (i) {
        if (i == 0) return highs[0] - lows[0];
        return math.max(
          highs[i] - lows[i],
          math.max((highs[i] - closes[i - 1]).abs(), (lows[i] - closes[i - 1]).abs()),
        );
      }),
      'bar_index': List<double>.generate(n, (i) => i.toDouble()),
      'ta.vwap': _calcVwap(times, highs, lows, closes, vols),
      'vwap': _calcVwap(times, highs, lows, closes, vols),
    };

    final rawLines = code.replaceAll('\r\n', '\n').split('\n');
    final statements = <_PineStmt>[];

    String? currentIfCond;
    for (int idx = 0; idx < rawLines.length; idx++) {
      var raw = rawLines[idx];
      final commentIdx = _findLineComment(raw);
      if (commentIdx >= 0) raw = raw.substring(0, commentIdx);
      if (raw.trim().isEmpty) continue;

      final indent = raw.length - raw.trimLeft().length;
      final buf = StringBuffer(raw.trim());

      // Join multi-line Pine Script calls when parentheses remain open
      int parenBal = _parenBalance(buf.toString());
      while (parenBal > 0 && idx + 1 < rawLines.length) {
        idx++;
        var nxt = rawLines[idx];
        final nc = _findLineComment(nxt);
        if (nc >= 0) nxt = nxt.substring(0, nc);
        if (nxt.trim().isEmpty) continue;
        buf.write(' ');
        buf.write(nxt.trim());
        parenBal = _parenBalance(buf.toString());
      }
      final trimmed = buf.toString();

      if (trimmed.startsWith('if ')) {
        final cond = trimmed.substring(3).replaceFirst(RegExp(r':\s*$'), '').trim();
        currentIfCond = cond;
        continue;
      }
      if (indent == 0) {
        currentIfCond = null;
      }
      statements.add(_PineStmt(text: trimmed, guardCond: indent > 0 ? currentIfCond : null));
    }

    String title = fallbackName;
    bool? explicitOverlay;
    bool isStrategy = false;

    final allPlots = <PinePlotSeries>[];
    final markers = <Map<String, dynamic>>[];
    final hLines = <double>[];
    final palette = [defaultColorHex, '#f59e0b', '#10b981', '#ec4899', '#8b5cf6', '#ef4444'];
    int plotSeq = 0;

    for (final stmt in statements) {
      final line = stmt.text;

      // Header metadata
      if (line.startsWith('indicator(') || line.startsWith('strategy(') || line.startsWith('study(')) {
        if (line.startsWith('strategy(')) isStrategy = true;
        final tm = RegExp(r'''(?:indicator|strategy|study)\s*\(\s*["']([^"']+)["']''').firstMatch(line);
        if (tm != null && (tm.group(1) ?? '').trim().isNotEmpty) {
          title = tm.group(1)!.trim();
        }
        if (RegExp(r'overlay\s*=\s*false', caseSensitive: false).hasMatch(line)) {
          explicitOverlay = false;
        } else if (RegExp(r'overlay\s*=\s*true', caseSensitive: false).hasMatch(line)) {
          explicitOverlay = true;
        }
        continue;
      }

      // Tuple assignment: [a, b, c] = ta.macd(...) / ta.supertrend(...) / ta.bb(...)
      final tupleMatch = RegExp(r'^\[([^\]]+)\]\s*=\s*(.+)$').firstMatch(line);
      if (tupleMatch != null) {
        final names = tupleMatch.group(1)!.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        final rhs = tupleMatch.group(2)!.trim();
        final outs = _evalTupleFunction(rhs, env, times, highs, lows, closes);
        for (int k = 0; k < names.length && k < outs.length; k++) {
          env[names[k]] = outs[k];
        }
        continue;
      }

      // Single assignment: x = expr  OR  var float x = expr  OR  x := expr
      final assignMatch = RegExp(r'^(?:var\s+)?(?:int|float|bool|series|simple)?\s*([a-zA-Z_][a-zA-Z0-9_]*)\s*(?::=|=)\s*(.+)$').firstMatch(line);
      if (assignMatch != null &&
          !line.startsWith('plot') &&
          !line.startsWith('hline') &&
          !line.startsWith('strategy.') &&
          !line.startsWith('alertcondition')) {
        final varName = assignMatch.group(1)!.trim();
        final rhs = assignMatch.group(2)!.trim();
        env[varName] = _evalSeriesExpr(rhs, env, times, highs, lows, closes, n);
        continue;
      }

      // hline(val, ...)
      if (line.startsWith('hline(')) {
        final args = _splitCallArgs(_extractParensBody(line));
        if (args.isNotEmpty) {
          final v = _evalSeriesExpr(args.first, env, times, highs, lows, closes, n);
          if (v.isNotEmpty && !v.last.isNaN) hLines.add(v.last);
        }
        continue;
      }

      // plot(series, title=..., color=..., linewidth=...)
      if (line.startsWith('plot(')) {
        final args = _splitCallArgs(_extractParensBody(line));
        if (args.isNotEmpty) {
          final expr = _stripNamedArg(args[0]);
          final series = _evalSeriesExpr(expr, env, times, highs, lows, closes, n);
          final plotTitle = _extractStringNamedOrPos(args, 'title', 1) ?? 'Plot ${plotSeq + 1}';
          final colStr = _extractNamedArg(args, 'color') ?? (args.length > 2 && args[2].contains('color') ? args[2] : '');
          final colorHex = _parsePineColor(colStr, palette[plotSeq % palette.length]);
          final lwStr = _extractNamedArg(args, 'linewidth') ?? '';
          final lw = double.tryParse(lwStr) ?? 1.8;

          final pts = <Map<String, dynamic>>[];
          for (int i = 0; i < n; i++) {
            final v = series[i];
            if (!v.isNaN && v.isFinite) {
              pts.add({'time': times[i], 'value': double.parse(v.toStringAsFixed(2))});
            }
          }
          if (pts.isNotEmpty) {
            allPlots.add(PinePlotSeries(
              id: 'pine_plot_${plotSeq}_${title.hashCode}',
              title: plotTitle,
              colorHex: colorHex,
              lineWidth: lw.clamp(1.0, 4.0),
              points: pts,
            ));
            plotSeq++;
          }
        }
        continue;
      }

      // plotshape(cond, title=..., location=..., color=..., text=...)
      if (line.startsWith('plotshape(')) {
        final args = _splitCallArgs(_extractParensBody(line));
        if (args.isNotEmpty) {
          final condSeries = _evalSeriesExpr(_stripNamedArg(args[0]), env, times, highs, lows, closes, n);
          final shapeTitle = _extractStringNamedOrPos(args, 'title', 1) ??
              _extractNamedString(args, 'text') ??
              'Signal';
          final locStr = (_extractNamedArg(args, 'location') ?? '').toLowerCase();
          final colStr = _extractNamedArg(args, 'color') ?? '';
          final isBelow = locStr.contains('below') || shapeTitle.toLowerCase().contains('buy') || shapeTitle.toLowerCase().contains('long');
          final colorHex = _parsePineColor(colStr, isBelow ? '#089981' : '#f23645');
          for (int i = 1; i < n; i++) {
            if (condSeries[i] > 0.5 && condSeries[i].isFinite) {
              markers.add({
                'time': times[i],
                'position': isBelow ? 'belowBar' : 'aboveBar',
                'color': colorHex,
                'shape': isBelow ? 'arrowUp' : 'arrowDown',
                'text': shapeTitle,
              });
            }
          }
        }
        continue;
      }

      // strategy.entry("Long", strategy.long, when=...) / inside if block
      if (line.startsWith('strategy.entry(') || line.startsWith('strategy.order(')) {
        isStrategy = true;
        final args = _splitCallArgs(_extractParensBody(line));
        if (args.length >= 2) {
          final idStr = _cleanStringLiteral(args[0]);
          final dirArg = args[1].toLowerCase();
          final isLong = dirArg.contains('long') || idStr.toLowerCase().contains('buy') || idStr.toLowerCase().contains('long');
          final condExpr = stmt.guardCond ?? _extractNamedArg(args, 'when');
          if (condExpr != null && condExpr.trim().isNotEmpty) {
            final condSeries = _evalSeriesExpr(condExpr, env, times, highs, lows, closes, n);
            int lastDir = 0;
            for (int i = 1; i < n; i++) {
              if (condSeries[i] > 0.5 && lastDir != (isLong ? 1 : -1)) {
                lastDir = isLong ? 1 : -1;
                markers.add({
                  'time': times[i],
                  'position': isLong ? 'belowBar' : 'aboveBar',
                  'color': isLong ? '#089981' : '#f23645',
                  'shape': isLong ? 'arrowUp' : 'arrowDown',
                  'text': isLong ? 'BUY' : 'SELL',
                });
              } else if (condSeries[i] <= 0.5 && lastDir == (isLong ? 1 : -1)) {
                // Allow re-trigger after condition resets
                lastDir = 0;
              }
            }
          }
        }
        continue;
      }

      // alertcondition(cond, title=..., message=...)
      if (line.startsWith('alertcondition(')) {
        final args = _splitCallArgs(_extractParensBody(line));
        if (args.isNotEmpty) {
          final condSeries = _evalSeriesExpr(_stripNamedArg(args[0]), env, times, highs, lows, closes, n);
          final label = _extractStringNamedOrPos(args, 'title', 1) ?? 'Alert';
          final isBuy = label.toLowerCase().contains('buy') || label.toLowerCase().contains('bull') || label.toLowerCase().contains('long');
          for (int i = 1; i < n; i++) {
            if (condSeries[i] > 0.5) {
              markers.add({
                'time': times[i],
                'position': isBuy ? 'belowBar' : 'aboveBar',
                'color': isBuy ? '#089981' : '#f23645',
                'shape': isBuy ? 'arrowUp' : 'arrowDown',
                'text': label,
              });
            }
          }
        }
        continue;
      }
    }

    // Fallback: if the user imported a minimal/non-Pine formula or plotless script, use explicit fallback config
    if (allPlots.isEmpty && markers.isEmpty) {
      final pts = <Map<String, dynamic>>[];
      if (fallbackPlotKind == 'vwap') {
        final v = env['vwap']!;
        for (int i = 0; i < n; i++) {
          pts.add({'time': times[i], 'value': double.parse(v[i].toStringAsFixed(2))});
        }
      } else if (fallbackPlotKind == 'sma') {
        final v = _calcSma(closes, fallbackPeriod);
        for (int i = 0; i < n; i++) {
          pts.add({'time': times[i], 'value': double.parse(v[i].toStringAsFixed(2))});
        }
      } else if (fallbackPlotKind == 'supertrend') {
        final st = _calcSupertrend(highs, lows, closes, 3.0, fallbackPeriod);
        for (int i = 0; i < n; i++) {
          pts.add({'time': times[i], 'value': double.parse(st[0][i].toStringAsFixed(2))});
          if (i > 2 && st[1][i] != st[1][i - 1]) {
            final bull = st[1][i] < 0;
            markers.add({
              'time': times[i],
              'position': bull ? 'belowBar' : 'aboveBar',
              'color': bull ? '#089981' : '#f23645',
              'shape': bull ? 'arrowUp' : 'arrowDown',
              'text': bull ? 'BUY' : 'SELL',
            });
          }
        }
      } else {
        final v = _calcEma(closes, fallbackPeriod);
        for (int i = 0; i < n; i++) {
          pts.add({'time': times[i], 'value': double.parse(v[i].toStringAsFixed(2))});
        }
      }
      if (pts.isNotEmpty) {
        allPlots.add(PinePlotSeries(
          id: 'pine_fb_${fallbackName.hashCode}',
          title: fallbackName,
          colorHex: defaultColorHex,
          lineWidth: 1.8,
          points: pts,
        ));
      }
    }

    // Determine whether plots belong on price candles or dedicated oscillator sub-pane
    final overlayPlots = <PinePlotSeries>[];
    final subPanePlots = <PinePlotSeries>[];
    final lastClose = closes.last;
    for (final p in allPlots) {
      if (p.points.isEmpty) continue;
      final avgVal = p.points.map((m) => (m['value'] as num).toDouble()).reduce((a, b) => a + b) / p.points.length;
      final looksOscillator = explicitOverlay == false ||
          (explicitOverlay == null && lastClose > 50 && avgVal.abs() < lastClose * 0.25);
      if (looksOscillator) {
        subPanePlots.add(p);
      } else {
        overlayPlots.add(p);
      }
    }

    // De-duplicate markers by timestamp & compute real trade performance
    markers.sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));
    final timeToClose = <int, double>{
      for (int i = 0; i < n; i++) times[i]: closes[i],
    };

    int totalTrades = 0;
    int wins = 0;
    double equity = 100.0;
    double? entryPx;
    int entryDir = 0;
    String lastSignal = 'HOLD';

    for (final m in markers) {
      final pos = m['position']?.toString() ?? '';
      final isBuy = pos == 'belowBar';
      final dir = isBuy ? 1 : -1;
      final px = timeToClose[m['time']] ?? lastClose;
      if (entryPx != null && entryDir != 0 && dir != entryDir) {
        final tradeRet = ((px - entryPx) / entryPx) * 100.0 * entryDir;
        totalTrades++;
        if (tradeRet > 0) wins++;
        equity *= (1.0 + tradeRet / 100.0);
      }
      entryPx = px;
      entryDir = dir;
      if (m['time'] == times.last || (times.length >= 2 && m['time'] == times[times.length - 2])) {
        lastSignal = isBuy ? 'BUY' : 'SELL';
      }
    }
    if (lastSignal == 'HOLD' && markers.isNotEmpty) {
      lastSignal = markers.last['position'] == 'belowBar' ? 'BUY' : 'SELL';
    }

    final winRatePct = totalTrades > 0 ? (wins / totalTrades) * 100.0 : 0.0;
    final netReturnPct = equity - 100.0;
    final summaryParts = <String>[
      if (overlayPlots.isNotEmpty) '${overlayPlots.length} overlay plot(s)',
      if (subPanePlots.isNotEmpty) '${subPanePlots.length} oscillator plot(s)',
      if (markers.isNotEmpty) '${markers.length} signal(s)',
      if (totalTrades > 0) 'Win ${winRatePct.toStringAsFixed(1)}% (${netReturnPct >= 0 ? '+' : ''}${netReturnPct.toStringAsFixed(2)}%)',
    ];

    return PineExecutionResult(
      title: title,
      isOverlay: subPanePlots.isEmpty,
      isStrategy: isStrategy || markers.isNotEmpty,
      overlayPlots: overlayPlots,
      subPanePlots: subPanePlots,
      markers: markers,
      horizontalLines: hLines,
      totalSignals: markers.length,
      totalTrades: totalTrades,
      wins: wins,
      winRatePct: winRatePct,
      netReturnPct: netReturnPct,
      lastSignal: lastSignal,
      summary: summaryParts.isEmpty ? 'Computed on $n candles' : summaryParts.join(' • '),
    );
  }

  // ── Tokenizer & Recursive-Descent Vectorized Expression Evaluator ─────────

  static List<double> _evalSeriesExpr(
    String rawExpr,
    Map<String, List<double>> env,
    List<int> times,
    List<double> highs,
    List<double> lows,
    List<double> closes,
    int n,
  ) {
    final expr = rawExpr.trim();
    if (expr.isEmpty) return List<double>.filled(n, double.nan);
    if (env.containsKey(expr)) return env[expr]!;

    // Fast path: pure number
    final numLit = double.tryParse(expr);
    if (numLit != null) return List<double>.filled(n, numLit);

    // Strip outer balanced parentheses
    if (expr.startsWith('(') && expr.endsWith(')') && _hasMatchingOuterParens(expr)) {
      return _evalSeriesExpr(expr.substring(1, expr.length - 1), env, times, highs, lows, closes, n);
    }

    // Input calls: input.int(21, ...) / input.float(2.0, ...) / input(close, ...)
    final inputMatch = RegExp(r'^input(?:\.[a-z]+)?\s*\((.+)\)$', caseSensitive: false).firstMatch(expr);
    if (inputMatch != null) {
      final args = _splitCallArgs(inputMatch.group(1)!);
      final defVal = _extractNamedArg(args, 'defval') ?? (args.isNotEmpty ? _stripNamedArg(args[0]) : '21');
      if (defVal == 'true') return List<double>.filled(n, 1.0);
      if (defVal == 'false') return List<double>.filled(n, 0.0);
      return _evalSeriesExpr(defVal, env, times, highs, lows, closes, n);
    }

    // Ternary: cond ? a : b
    final qIdx = _findTopLevelChar(expr, '?');
    if (qIdx > 0) {
      final colIdx = _findTopLevelCharAfter(expr, ':', qIdx + 1);
      if (colIdx > qIdx) {
        final cond = _evalSeriesExpr(expr.substring(0, qIdx), env, times, highs, lows, closes, n);
        final tVal = _evalSeriesExpr(expr.substring(qIdx + 1, colIdx), env, times, highs, lows, closes, n);
        final fVal = _evalSeriesExpr(expr.substring(colIdx + 1), env, times, highs, lows, closes, n);
        return List<double>.generate(n, (i) => cond[i] > 0.5 ? tVal[i] : fVal[i]);
      }
    }

    // Logical OR (' or ' / '||')
    final orIdx = _findTopLevelKeywordOp(expr, const ['||', ' or ']);
    if (orIdx != null) {
      final a = _evalSeriesExpr(expr.substring(0, orIdx.start), env, times, highs, lows, closes, n);
      final b = _evalSeriesExpr(expr.substring(orIdx.end), env, times, highs, lows, closes, n);
      return List<double>.generate(n, (i) => (a[i] > 0.5 || b[i] > 0.5) ? 1.0 : 0.0);
    }

    // Logical AND (' and ' / '&&')
    final andIdx = _findTopLevelKeywordOp(expr, const ['&&', ' and ']);
    if (andIdx != null) {
      final a = _evalSeriesExpr(expr.substring(0, andIdx.start), env, times, highs, lows, closes, n);
      final b = _evalSeriesExpr(expr.substring(andIdx.end), env, times, highs, lows, closes, n);
      return List<double>.generate(n, (i) => (a[i] > 0.5 && b[i] > 0.5) ? 1.0 : 0.0);
    }

    // Comparisons
    final cmpIdx = _findTopLevelKeywordOp(expr, const ['>=', '<=', '==', '!=', '>', '<']);
    if (cmpIdx != null) {
      final a = _evalSeriesExpr(expr.substring(0, cmpIdx.start), env, times, highs, lows, closes, n);
      final b = _evalSeriesExpr(expr.substring(cmpIdx.end), env, times, highs, lows, closes, n);
      return List<double>.generate(n, (i) {
        if (a[i].isNaN || b[i].isNaN) return 0.0;
        final res = switch (cmpIdx.op) {
          '>=' => a[i] >= b[i],
          '<=' => a[i] <= b[i],
          '==' => (a[i] - b[i]).abs() < 1e-9,
          '!=' => (a[i] - b[i]).abs() >= 1e-9,
          '>' => a[i] > b[i],
          '<' => a[i] < b[i],
          _ => false,
        };
        return res ? 1.0 : 0.0;
      });
    }

    // Addition / Subtraction (right-to-left for left associativity)
    final addIdx = _findLastTopLevelBinaryChar(expr, const ['+', '-']);
    if (addIdx != null) {
      final leftPart = expr.substring(0, addIdx.start).trim();
      final rightPart = expr.substring(addIdx.end).trim();
      if (leftPart.isEmpty && addIdx.op == '-') {
        final r = _evalSeriesExpr(rightPart, env, times, highs, lows, closes, n);
        return List<double>.generate(n, (i) => -r[i]);
      }
      if (leftPart.isNotEmpty) {
        final a = _evalSeriesExpr(leftPart, env, times, highs, lows, closes, n);
        final b = _evalSeriesExpr(rightPart, env, times, highs, lows, closes, n);
        return List<double>.generate(n, (i) => addIdx.op == '+' ? a[i] + b[i] : a[i] - b[i]);
      }
    }

    // Multiplication / Division / Modulo
    final mulIdx = _findLastTopLevelBinaryChar(expr, const ['*', '/', '%']);
    if (mulIdx != null) {
      final a = _evalSeriesExpr(expr.substring(0, mulIdx.start), env, times, highs, lows, closes, n);
      final b = _evalSeriesExpr(expr.substring(mulIdx.end), env, times, highs, lows, closes, n);
      return List<double>.generate(n, (i) {
        if (mulIdx.op == '*') return a[i] * b[i];
        if (mulIdx.op == '/') return b[i] == 0 ? double.nan : a[i] / b[i];
        return b[i] == 0 ? double.nan : a[i] % b[i];
      });
    }

    // Unary NOT
    if (expr.startsWith('not ') || expr.startsWith('!')) {
      final sub = expr.startsWith('not ') ? expr.substring(4) : expr.substring(1);
      final s = _evalSeriesExpr(sub, env, times, highs, lows, closes, n);
      return List<double>.generate(n, (i) => s[i] > 0.5 ? 0.0 : 1.0);
    }

    // History lookback: series[k]
    final bracketMatch = RegExp(r'^(.+)\[([0-9]+)\]$').firstMatch(expr);
    if (bracketMatch != null) {
      final base = _evalSeriesExpr(bracketMatch.group(1)!, env, times, highs, lows, closes, n);
      final offset = int.tryParse(bracketMatch.group(2)!) ?? 1;
      return List<double>.generate(n, (i) => i - offset >= 0 ? base[i - offset] : double.nan);
    }

    // Function calls: ta.ema(close, 21), etc.
    final fnMatch = RegExp(r'^([a-zA-Z_][a-zA-Z0-9_\.]*)\s*\((.*)\)$').firstMatch(expr);
    if (fnMatch != null) {
      final fn = fnMatch.group(1)!.toLowerCase();
      final args = _splitCallArgs(fnMatch.group(2)!);
      return _evalCall(fn, args, env, times, highs, lows, closes, n);
    }

    if (expr == 'true') return List<double>.filled(n, 1.0);
    if (expr == 'false') return List<double>.filled(n, 0.0);
    if (expr == 'na') return List<double>.filled(n, double.nan);
    return List<double>.filled(n, double.nan);
  }

  static List<double> _evalCall(
    String fn,
    List<String> args,
    Map<String, List<double>> env,
    List<int> times,
    List<double> highs,
    List<double> lows,
    List<double> closes,
    int n,
  ) {
    List<double> sArg(int idx, List<double> fallback) =>
        idx < args.length ? _evalSeriesExpr(_stripNamedArg(args[idx]), env, times, highs, lows, closes, n) : fallback;
    int intArg(int idx, int defVal) {
      if (idx >= args.length) return defVal;
      final v = _evalSeriesExpr(_stripNamedArg(args[idx]), env, times, highs, lows, closes, n);
      if (v.isEmpty || v.last.isNaN) return defVal;
      return v.last.round().clamp(1, 500);
    }
    double dblArg(int idx, double defVal) {
      if (idx >= args.length) return defVal;
      final v = _evalSeriesExpr(_stripNamedArg(args[idx]), env, times, highs, lows, closes, n);
      if (v.isEmpty || v.last.isNaN) return defVal;
      return v.last;
    }

    switch (fn) {
      case 'ta.ema':
      case 'ema':
        return _calcEma(sArg(0, closes), intArg(1, 20));
      case 'ta.sma':
      case 'sma':
        return _calcSma(sArg(0, closes), intArg(1, 20));
      case 'ta.wma':
      case 'wma':
        return _calcWma(sArg(0, closes), intArg(1, 20));
      case 'ta.rma':
      case 'rma':
        return _calcRma(sArg(0, closes), intArg(1, 14));
      case 'ta.vwap':
      case 'vwap':
        return _calcVwap(times, highs, lows, sArg(0, closes), env['volume']!);
      case 'ta.rsi':
      case 'rsi':
        return _calcRsiSeries(sArg(0, closes), intArg(1, 14));
      case 'ta.atr':
      case 'atr':
        return _calcRma(env['tr']!, intArg(0, 14));
      case 'ta.stdev':
      case 'stdev':
        return _calcStdev(sArg(0, closes), intArg(1, 20));
      case 'ta.highest':
      case 'highest':
        final srcH = args.length >= 2 ? sArg(0, highs) : highs;
        final lenH = args.length >= 2 ? intArg(1, 20) : intArg(0, 20);
        return _calcHighest(srcH, lenH);
      case 'ta.lowest':
      case 'lowest':
        final srcL = args.length >= 2 ? sArg(0, lows) : lows;
        final lenL = args.length >= 2 ? intArg(1, 20) : intArg(0, 20);
        return _calcLowest(srcL, lenL);
      case 'ta.change':
      case 'change':
        final srcC = sArg(0, closes);
        final off = args.length >= 2 ? intArg(1, 1) : 1;
        return List<double>.generate(n, (i) => i - off >= 0 ? srcC[i] - srcC[i - off] : double.nan);
      case 'ta.crossover':
      case 'crossover':
        final a = sArg(0, closes);
        final b = sArg(1, closes);
        return List<double>.generate(n, (i) => (i > 0 && a[i - 1] <= b[i - 1] && a[i] > b[i]) ? 1.0 : 0.0);
      case 'ta.crossunder':
      case 'crossunder':
        final a = sArg(0, closes);
        final b = sArg(1, closes);
        return List<double>.generate(n, (i) => (i > 0 && a[i - 1] >= b[i - 1] && a[i] < b[i]) ? 1.0 : 0.0);
      case 'ta.stoch':
      case 'stoch':
        final c = sArg(0, closes);
        final h = sArg(1, highs);
        final l = sArg(2, lows);
        final kLen = intArg(3, 14);
        final hh = _calcHighest(h, kLen);
        final ll = _calcLowest(l, kLen);
        return List<double>.generate(n, (i) {
          final denom = hh[i] - ll[i];
          return denom <= 0 ? 50.0 : ((c[i] - ll[i]) / denom) * 100.0;
        });
      case 'ta.supertrend':
      case 'supertrend':
        return _calcSupertrend(highs, lows, closes, dblArg(0, 3.0), intArg(1, 10))[0];
      case 'math.abs':
      case 'abs':
        final v = sArg(0, closes);
        return List<double>.generate(n, (i) => v[i].abs());
      case 'math.sqrt':
      case 'sqrt':
        final v = sArg(0, closes);
        return List<double>.generate(n, (i) => v[i] >= 0 ? math.sqrt(v[i]) : double.nan);
      case 'math.max':
      case 'max':
        final a = sArg(0, closes);
        final b = sArg(1, closes);
        return List<double>.generate(n, (i) => math.max(a[i], b[i]));
      case 'math.min':
      case 'min':
        final a = sArg(0, closes);
        final b = sArg(1, closes);
        return List<double>.generate(n, (i) => math.min(a[i], b[i]));
      case 'math.avg':
      case 'avg':
        if (args.isEmpty) return closes;
        final parts = [for (int k = 0; k < args.length; k++) sArg(k, closes)];
        return List<double>.generate(n, (i) {
          double s = 0.0;
          for (final p in parts) {
            s += p[i];
          }
          return s / parts.length;
        });
      case 'nz':
        final a = sArg(0, closes);
        final rep = args.length > 1 ? sArg(1, List<double>.filled(n, 0.0)) : List<double>.filled(n, 0.0);
        return List<double>.generate(n, (i) => (a[i].isNaN || !a[i].isFinite) ? rep[i] : a[i]);
      case 'na':
        final a = sArg(0, closes);
        return List<double>.generate(n, (i) => (a[i].isNaN || !a[i].isFinite) ? 1.0 : 0.0);
      default:
        return List<double>.filled(n, double.nan);
    }
  }

  static List<List<double>> _evalTupleFunction(
    String rhs,
    Map<String, List<double>> env,
    List<int> times,
    List<double> highs,
    List<double> lows,
    List<double> closes,
  ) {
    final n = closes.length;
    final fnMatch = RegExp(r'^([a-zA-Z_][a-zA-Z0-9_\.]*)\s*\((.*)\)$').firstMatch(rhs);
    if (fnMatch == null) return const [];
    final fn = fnMatch.group(1)!.toLowerCase();
    final args = _splitCallArgs(fnMatch.group(2)!);

    List<double> sArg(int idx, List<double> fb) =>
        idx < args.length ? _evalSeriesExpr(_stripNamedArg(args[idx]), env, times, highs, lows, closes, n) : fb;
    int intArg(int idx, int defVal) {
      if (idx >= args.length) return defVal;
      final v = _evalSeriesExpr(_stripNamedArg(args[idx]), env, times, highs, lows, closes, n);
      return (v.isEmpty || v.last.isNaN) ? defVal : v.last.round().clamp(1, 500);
    }
    double dblArg(int idx, double defVal) {
      if (idx >= args.length) return defVal;
      final v = _evalSeriesExpr(_stripNamedArg(args[idx]), env, times, highs, lows, closes, n);
      return (v.isEmpty || v.last.isNaN) ? defVal : v.last;
    }

    if (fn == 'ta.macd' || fn == 'macd') {
      final src = sArg(0, closes);
      final fast = intArg(1, 12);
      final slow = intArg(2, 26);
      final sig = intArg(3, 9);
      final ef = _calcEma(src, fast);
      final es = _calcEma(src, slow);
      final macdLine = List<double>.generate(n, (i) => ef[i] - es[i]);
      final sigLine = _calcEma(macdLine, sig);
      final hist = List<double>.generate(n, (i) => macdLine[i] - sigLine[i]);
      return [macdLine, sigLine, hist];
    }
    if (fn == 'ta.supertrend' || fn == 'supertrend') {
      return _calcSupertrend(highs, lows, closes, dblArg(0, 3.0), intArg(1, 10));
    }
    if (fn == 'ta.bb' || fn == 'bb') {
      final src = sArg(0, closes);
      final len = intArg(1, 20);
      final mult = dblArg(2, 2.0);
      final mid = _calcSma(src, len);
      final sd = _calcStdev(src, len);
      final up = List<double>.generate(n, (i) => mid[i] + mult * sd[i]);
      final lo = List<double>.generate(n, (i) => mid[i] - mult * sd[i]);
      return [mid, up, lo];
    }
    return const [];
  }

  // ── Core Technical Series Implementations ───────────────────────────────

  static List<double> _calcEma(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    final k = 2.0 / (len + 1.0);
    double? ema;
    for (int i = 0; i < n; i++) {
      final v = src[i];
      if (v.isNaN || !v.isFinite) {
        out[i] = ema ?? double.nan;
        continue;
      }
      ema = ema == null ? v : (v * k) + (ema * (1.0 - k));
      out[i] = ema;
    }
    return out;
  }

  static List<double> _calcSma(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    for (int i = 0; i < n; i++) {
      final start = math.max(0, i - len + 1);
      double sum = 0.0;
      int cnt = 0;
      for (int j = start; j <= i; j++) {
        if (!src[j].isNaN && src[j].isFinite) {
          sum += src[j];
          cnt++;
        }
      }
      out[i] = cnt > 0 ? sum / cnt : double.nan;
    }
    return out;
  }

  static List<double> _calcWma(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    for (int i = 0; i < n; i++) {
      final start = math.max(0, i - len + 1);
      double numSum = 0.0;
      double denSum = 0.0;
      for (int j = start; j <= i; j++) {
        if (!src[j].isNaN && src[j].isFinite) {
          final w = (j - start + 1).toDouble();
          numSum += src[j] * w;
          denSum += w;
        }
      }
      out[i] = denSum > 0 ? numSum / denSum : double.nan;
    }
    return out;
  }

  static List<double> _calcRma(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    final alpha = 1.0 / len;
    double? rma;
    for (int i = 0; i < n; i++) {
      final v = src[i];
      if (v.isNaN || !v.isFinite) {
        out[i] = rma ?? double.nan;
        continue;
      }
      rma = rma == null ? v : (alpha * v) + ((1.0 - alpha) * rma);
      out[i] = rma;
    }
    return out;
  }

  static List<double> _calcStdev(List<double> src, int len) {
    final n = src.length;
    final sma = _calcSma(src, len);
    final out = List<double>.filled(n, 0.0);
    for (int i = 0; i < n; i++) {
      final start = math.max(0, i - len + 1);
      final m = sma[i];
      if (m.isNaN) continue;
      double sq = 0.0;
      int cnt = 0;
      for (int j = start; j <= i; j++) {
        if (!src[j].isNaN) {
          final d = src[j] - m;
          sq += d * d;
          cnt++;
        }
      }
      out[i] = cnt > 0 ? math.sqrt(sq / cnt) : 0.0;
    }
    return out;
  }

  static List<double> _calcHighest(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    for (int i = 0; i < n; i++) {
      final start = math.max(0, i - len + 1);
      double hi = -double.infinity;
      for (int j = start; j <= i; j++) {
        if (!src[j].isNaN && src[j] > hi) hi = src[j];
      }
      out[i] = hi.isFinite ? hi : double.nan;
    }
    return out;
  }

  static List<double> _calcLowest(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    for (int i = 0; i < n; i++) {
      final start = math.max(0, i - len + 1);
      double lo = double.infinity;
      for (int j = start; j <= i; j++) {
        if (!src[j].isNaN && src[j] < lo) lo = src[j];
      }
      out[i] = lo.isFinite ? lo : double.nan;
    }
    return out;
  }

  static List<double> _calcRsiSeries(List<double> src, int len) {
    final n = src.length;
    final out = List<double>.filled(n, double.nan);
    double avgGain = 0.0;
    double avgLoss = 0.0;
    for (int i = 1; i < n; i++) {
      final diff = src[i] - src[i - 1];
      final gain = diff > 0 ? diff : 0.0;
      final loss = diff < 0 ? -diff : 0.0;
      if (i <= len) {
        avgGain += gain / len;
        avgLoss += loss / len;
      } else {
        avgGain = ((avgGain * (len - 1)) + gain) / len;
        avgLoss = ((avgLoss * (len - 1)) + loss) / len;
      }
      if (i >= len) {
        out[i] = avgLoss == 0 ? 100.0 : 100.0 - (100.0 / (1.0 + (avgGain / avgLoss)));
      }
    }
    return out;
  }

  static List<double> _calcVwap(
    List<int> times,
    List<double> highs,
    List<double> lows,
    List<double> closes,
    List<double> vols,
  ) {
    final n = closes.length;
    final out = List<double>.filled(n, 0.0);
    double cumPv = 0.0;
    double cumV = 0.0;
    int lastDay = -1;
    for (int i = 0; i < n; i++) {
      final day = times[i] ~/ 86400;
      if (day != lastDay) {
        cumPv = 0.0;
        cumV = 0.0;
        lastDay = day;
      }
      final tp = (highs[i] + lows[i] + closes[i]) / 3.0;
      final v = vols[i] > 0 ? vols[i] : 1.0;
      cumPv += tp * v;
      cumV += v;
      out[i] = cumPv / cumV;
    }
    return out;
  }

  static List<List<double>> _calcSupertrend(
    List<double> highs,
    List<double> lows,
    List<double> closes,
    double factor,
    int atrPeriod,
  ) {
    final n = closes.length;
    final st = List<double>.filled(n, 0.0);
    final dir = List<double>.filled(n, -1.0); // -1 = bull, +1 = bear (matches Pine v5)
    double atr = 0.0;
    double prevUpper = 0.0;
    double prevLower = 0.0;
    bool bullish = true;

    for (int i = 0; i < n; i++) {
      final tr = i == 0
          ? highs[0] - lows[0]
          : math.max(highs[i] - lows[i], math.max((highs[i] - closes[i - 1]).abs(), (lows[i] - closes[i - 1]).abs()));
      atr = i == 0 ? tr : ((atr * (atrPeriod - 1)) + tr) / atrPeriod;
      final hl2 = (highs[i] + lows[i]) / 2.0;
      double upper = hl2 + factor * atr;
      double lower = hl2 - factor * atr;
      if (i > 0) {
        upper = (upper < prevUpper || closes[i - 1] > prevUpper) ? upper : prevUpper;
        lower = (lower > prevLower || closes[i - 1] < prevLower) ? lower : prevLower;
        if (!bullish && closes[i] > prevUpper) {
          bullish = true;
        } else if (bullish && closes[i] < prevLower) {
          bullish = false;
        }
      }
      prevUpper = upper;
      prevLower = lower;
      st[i] = bullish ? lower : upper;
      dir[i] = bullish ? -1.0 : 1.0;
    }
    return [st, dir];
  }

  // ── String / Syntax Utilities ───────────────────────────────────────────

  static int _findLineComment(String s) {
    bool inSingle = false;
    bool inDouble = false;
    for (int i = 0; i < s.length - 1; i++) {
      final c = s[i];
      if (c == '\'' && !inDouble) inSingle = !inSingle;
      if (c == '"' && !inSingle) inDouble = !inDouble;
      if (!inSingle && !inDouble && c == '/' && s[i + 1] == '/') {
        return i;
      }
    }
    return -1;
  }

  static int _parenBalance(String s) {
    int bal = 0;
    bool inStr = false;
    String? quote;
    for (int i = 0; i < s.length; i++) {
      final c = s[i];
      if (inStr) {
        if (c == quote) inStr = false;
        continue;
      }
      if (c == '"' || c == '\'') {
        inStr = true;
        quote = c;
        continue;
      }
      if (c == '(') bal++;
      if (c == ')') bal--;
    }
    return bal;
  }

  static bool _hasMatchingOuterParens(String expr) {
    int depth = 0;
    bool inStr = false;
    String? quote;
    for (int i = 0; i < expr.length; i++) {
      final c = expr[i];
      if (inStr) {
        if (c == quote) inStr = false;
        continue;
      }
      if (c == '"' || c == '\'') {
        inStr = true;
        quote = c;
        continue;
      }
      if (c == '(') depth++;
      if (c == ')') {
        depth--;
        if (depth == 0 && i < expr.length - 1) return false;
      }
    }
    return depth == 0;
  }

  static String _extractParensBody(String call) {
    final open = call.indexOf('(');
    final close = call.lastIndexOf(')');
    if (open < 0 || close <= open) return '';
    return call.substring(open + 1, close);
  }

  static List<String> _splitCallArgs(String body) {
    final out = <String>[];
    final buf = StringBuffer();
    int pDepth = 0;
    int bDepth = 0;
    bool inStr = false;
    String? quote;
    for (int i = 0; i < body.length; i++) {
      final c = body[i];
      if (inStr) {
        buf.write(c);
        if (c == quote) inStr = false;
        continue;
      }
      if (c == '"' || c == '\'') {
        inStr = true;
        quote = c;
        buf.write(c);
        continue;
      }
      if (c == '(') pDepth++;
      if (c == ')') pDepth--;
      if (c == '[') bDepth++;
      if (c == ']') bDepth--;
      if (c == ',' && pDepth == 0 && bDepth == 0) {
        final s = buf.toString().trim();
        if (s.isNotEmpty) out.add(s);
        buf.clear();
        continue;
      }
      buf.write(c);
    }
    final last = buf.toString().trim();
    if (last.isNotEmpty) out.add(last);
    return out;
  }

  static String _stripNamedArg(String arg) {
    int p = 0;
    int b = 0;
    bool inStr = false;
    for (int i = 0; i < arg.length; i++) {
      final c = arg[i];
      if (c == '"' || c == '\'') inStr = !inStr;
      if (inStr) continue;
      if (c == '(') p++;
      if (c == ')') p--;
      if (c == '[') b++;
      if (c == ']') b--;
      if (c == '=' && p == 0 && b == 0) {
        final prev = i > 0 ? arg[i - 1] : '';
        final next = i + 1 < arg.length ? arg[i + 1] : '';
        if (prev != '=' && prev != '!' && prev != '<' && prev != '>' && next != '=') {
          return arg.substring(i + 1).trim();
        }
      }
    }
    return arg.trim();
  }

  static String? _extractNamedArg(List<String> args, String name) {
    final prefix = RegExp('^$name\\s*=\\s*(.+)\$', caseSensitive: false);
    for (final a in args) {
      final m = prefix.firstMatch(a.trim());
      if (m != null) return m.group(1)!.trim();
    }
    return null;
  }

  static String? _extractNamedString(List<String> args, String name) {
    final raw = _extractNamedArg(args, name);
    return raw == null ? null : _cleanStringLiteral(raw);
  }

  static String? _extractStringNamedOrPos(List<String> args, String name, int pos) {
    final named = _extractNamedString(args, name);
    if (named != null) return named;
    if (pos < args.length) {
      final a = args[pos].trim();
      if ((a.startsWith('"') && a.endsWith('"')) || (a.startsWith("'") && a.endsWith("'"))) {
        return _cleanStringLiteral(a);
      }
    }
    return null;
  }

  static String _cleanStringLiteral(String s) {
    final t = s.trim();
    if (t.length >= 2 && ((t.startsWith('"') && t.endsWith('"')) || (t.startsWith("'") && t.endsWith("'")))) {
      return t.substring(1, t.length - 1);
    }
    return t;
  }

  static int _findTopLevelChar(String expr, String ch) {
    int p = 0, b = 0;
    bool inStr = false;
    for (int i = 0; i < expr.length; i++) {
      final c = expr[i];
      if (c == '"' || c == '\'') inStr = !inStr;
      if (inStr) continue;
      if (c == '(') p++;
      if (c == ')') p--;
      if (c == '[') b++;
      if (c == ']') b--;
      if (p == 0 && b == 0 && c == ch) return i;
    }
    return -1;
  }

  static int _findTopLevelCharAfter(String expr, String ch, int start) {
    int p = 0, b = 0;
    bool inStr = false;
    for (int i = start; i < expr.length; i++) {
      final c = expr[i];
      if (c == '"' || c == '\'') inStr = !inStr;
      if (inStr) continue;
      if (c == '(') p++;
      if (c == ')') p--;
      if (c == '[') b++;
      if (c == ']') b--;
      if (p == 0 && b == 0 && c == ch) return i;
    }
    return -1;
  }

  static _OpMatch? _findTopLevelKeywordOp(String expr, List<String> ops) {
    int p = 0, b = 0;
    bool inStr = false;
    for (int i = 0; i < expr.length; i++) {
      final c = expr[i];
      if (c == '"' || c == '\'') inStr = !inStr;
      if (inStr) continue;
      if (c == '(') p++;
      if (c == ')') p--;
      if (c == '[') b++;
      if (c == ']') b--;
      if (p != 0 || b != 0) continue;
      for (final op in ops) {
        if (i + op.length <= expr.length && expr.substring(i, i + op.length) == op) {
          return _OpMatch(op, i, i + op.length);
        }
      }
    }
    return null;
  }

  static _OpMatch? _findLastTopLevelBinaryChar(String expr, List<String> ops) {
    int p = 0, b = 0;
    bool inStr = false;
    _OpMatch? last;
    for (int i = 0; i < expr.length; i++) {
      final c = expr[i];
      if (c == '"' || c == '\'') inStr = !inStr;
      if (inStr) continue;
      if (c == '(') p++;
      if (c == ')') p--;
      if (c == '[') b++;
      if (c == ']') b--;
      if (p != 0 || b != 0) continue;
      if (ops.contains(c)) {
        // Avoid treating scientific notation 1e-5 or unary prefix operator as binary +/-
        if (i > 0 && (expr[i - 1] == 'e' || expr[i - 1] == 'E')) continue;
        if (c == '-' || c == '+') {
          int k = i - 1;
          while (k >= 0 && expr[k] == ' ') {
            k--;
          }
          if (k < 0 || '+-*/%<>(=?:'.contains(expr[k])) continue;
        }
        last = _OpMatch(c, i, i + 1);
      }
    }
    return last;
  }

  static String _parsePineColor(String raw, String fallback) {
    final s = raw.toLowerCase();
    final hexMatch = RegExp(r'#[0-9a-f]{6}').firstMatch(s);
    if (hexMatch != null) return hexMatch.group(0)!;
    if (s.contains('green') || s.contains('lime')) return '#089981';
    if (s.contains('red') || s.contains('maroon')) return '#f23645';
    if (s.contains('blue') || s.contains('navy')) return '#2962FF';
    if (s.contains('aqua') || s.contains('teal')) return '#06b6d4';
    if (s.contains('orange') || s.contains('yellow')) return '#f59e0b';
    if (s.contains('purple') || s.contains('fuchsia')) return '#a855f7';
    if (s.contains('white')) return '#64748b';
    return fallback;
  }
}

class _PineStmt {
  final String text;
  final String? guardCond;
  const _PineStmt({required this.text, this.guardCond});
}

class _OpMatch {
  final String op;
  final int start;
  final int end;
  const _OpMatch(this.op, this.start, this.end);
}
