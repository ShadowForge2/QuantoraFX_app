import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/performance.dart';
import '../models/trade.dart';
import '../providers/bot_provider.dart';
import '../theme.dart';
import '../widgets/equity_chart.dart';
import '../widgets/ui/haptic.dart';

enum _Period { h24, d7, d30, d90, ytd, all }

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  _Period _period = _Period.h24;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bp = context.read<BotProvider>();
      bp.fetchPeriodPerformance(_periodKey(_period));
    });
  }

  static String _periodKey(_Period p) {
    switch (p) {
      case _Period.h24:
        return '24h';
      case _Period.d7:
        return '7d';
      case _Period.d30:
        return '30d';
      case _Period.d90:
        return '90d';
      case _Period.ytd:
        return 'ytd';
      case _Period.all:
        return 'all';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BotProvider>(
      builder: (context, bp, _) {
        final key = _periodKey(_period);
        final periodPerf = bp.periodPerformance(key);
        final perf = key == 'all' ? bp.performance : periodPerf;
        final trades = bp.recentTrades.where((t) => !t.isOpen).toList();
        final metrics = _Metrics.compute(
            perf: perf,
            trades: trades,
            period: _period,
            periodPerf: periodPerf);
        final curve = _filteredCurve(bp.equityCurve, _period);
        final rangeLabel = _rangeLabel(_period, curve);

        return Scaffold(
          backgroundColor: kDarkBg,
          appBar: AppBar(
            backgroundColor: kDarkBg,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.close_rounded, color: kTextPrimary),
              onPressed: hapt(() => Navigator.pop(context)),
            ),
            centerTitle: true,
            title: const Text('Analytics',
                style: TextStyle(
                    color: kTextPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              Center(
                child: Text(rangeLabel,
                    style: const TextStyle(
                        color: kTextSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
              ),
              const SizedBox(height: 14),
              _PeriodFilter(
                selected: _period,
                onChanged: (p) {
                  setState(() => _period = p);
                  context
                      .read<BotProvider>()
                      .fetchPeriodPerformance(_periodKey(p));
                },
              ),
              const SizedBox(height: 20),
              _PrimaryMetrics(metrics: metrics),
              const SizedBox(height: 16),
              _HoldingSection(metrics: metrics),
              const SizedBox(height: 16),
              _EquitySection(curve: curve),
              const SizedBox(height: 10),
              if (!metrics.fromTrades && metrics.totalTrades > 0)
                const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Text(
                      'Holding time & sentiment shown from available trade history.',
                      style: TextStyle(color: kTextMuted, fontSize: 10)),
                ),
            ],
          ),
        );
      },
    );
  }

  static List<EquityPoint> _filteredCurve(List<EquityPoint> points, _Period p) {
    if (points.isEmpty) return points;
    final now = DateTime.now();
    DateTime? from;
    switch (p) {
      case _Period.h24:
        from = now.subtract(const Duration(hours: 24));
        break;
      case _Period.d7:
        from = now.subtract(const Duration(days: 7));
        break;
      case _Period.d30:
        from = now.subtract(const Duration(days: 30));
        break;
      case _Period.d90:
        from = now.subtract(const Duration(days: 90));
        break;
      case _Period.ytd:
        from = DateTime(now.year, 1, 1);
        break;
      case _Period.all:
        from = null;
        break;
    }
    if (from == null) return points;
    final filtered = points.where((e) => !e.time.isBefore(from!)).toList();
    return filtered.isEmpty ? [points.last] : filtered;
  }

  static String _rangeLabel(_Period p, List<EquityPoint> curve) {
    final now = DateTime.now();
    DateTime from;
    switch (p) {
      case _Period.h24:
        from = now.subtract(const Duration(hours: 24));
        break;
      case _Period.d7:
        from = now.subtract(const Duration(days: 7));
        break;
      case _Period.d30:
        from = now.subtract(const Duration(days: 30));
        break;
      case _Period.d90:
        from = now.subtract(const Duration(days: 90));
        break;
      case _Period.ytd:
        from = DateTime(now.year, 1, 1);
        break;
      case _Period.all:
        from = curve.isNotEmpty ? curve.first.time : now;
        break;
    }
    String fmt(DateTime d) {
      const m = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec'
      ];
      return '${d.day} ${m[d.month - 1]}';
    }

    if (p == _Period.all) return 'All time';
    return '${fmt(from)} - ${fmt(now)}';
  }
}

class _Metrics {
  final double netPnl;
  final double grossProfit;
  final double grossLoss;
  final double winRate;
  final int totalTrades;
  final int wins;
  final int losses;
  final double profitFactor;
  final int longCount;
  final int shortCount;
  final Duration avgWinHold;
  final Duration avgLossHold;
  final Duration avgHold;
  final double avgWin;
  final double avgLoss;
  final double avgCombined;
  final bool fromTrades;

  const _Metrics({
    required this.netPnl,
    required this.grossProfit,
    required this.grossLoss,
    required this.winRate,
    required this.totalTrades,
    required this.wins,
    required this.losses,
    required this.profitFactor,
    required this.longCount,
    required this.shortCount,
    required this.avgWinHold,
    required this.avgLossHold,
    required this.avgHold,
    required this.avgWin,
    required this.avgLoss,
    required this.avgCombined,
    required this.fromTrades,
  });

  static _Metrics compute({
    required Performance? perf,
    required List<Trade> trades,
    required _Period period,
    Performance? periodPerf,
  }) {
    final now = DateTime.now();
    final authoritative = periodPerf ?? (period == _Period.all ? perf : null);
    if (authoritative != null) {
      final total = authoritative.totalTrades;
      final wins = authoritative.wins;
      final losses = authoritative.losses;
      final longs = trades.where((t) {
        final d = t.direction.toUpperCase();
        return d == 'BUY' || d == 'LONG';
      }).length;
      Duration avgHoldOf(List<Trade> list) {
        final ds = list
            .where((t) => t.exitTime != null)
            .map((t) => t.exitTime!.difference(t.entryTime))
            .toList();
        if (ds.isEmpty) return Duration.zero;
        final ms = ds.fold<int>(0, (a, d) => a + d.inMilliseconds) ~/ ds.length;
        return Duration(milliseconds: ms);
      }

      final start = period == _Period.h24
          ? now.subtract(const Duration(hours: 24))
          : period == _Period.d7
              ? now.subtract(const Duration(days: 7))
              : period == _Period.d30
                  ? now.subtract(const Duration(days: 30))
                  : period == _Period.d90
                      ? now.subtract(const Duration(days: 90))
                      : period == _Period.ytd
                          ? DateTime(now.year, 1, 1)
                          : DateTime.fromMillisecondsSinceEpoch(0);
      final inWindow = trades.where((t) {
        final ref = t.exitTime ?? t.entryTime;
        return !ref.isBefore(start);
      }).toList();
      final periodTrades = inWindow.isEmpty ? trades : inWindow;
      final winTrades = periodTrades.where((t) => t.pnl > 0).toList();
      final lossTrades = periodTrades.where((t) => t.pnl < 0).toList();
      return _Metrics(
        netPnl: authoritative.netPnl,
        grossProfit: authoritative.grossProfit,
        grossLoss: authoritative.grossLoss,
        winRate: authoritative.winRate,
        totalTrades: total,
        wins: wins,
        losses: losses,
        profitFactor: authoritative.profitFactor,
        longCount: longs,
        shortCount: periodTrades.length - longs,
        avgWinHold: avgHoldOf(winTrades),
        avgLossHold: avgHoldOf(lossTrades),
        avgHold: avgHoldOf(periodTrades),
        avgWin: authoritative.avgWin,
        avgLoss: authoritative.avgLoss,
        avgCombined: total == 0 ? 0.0 : authoritative.netPnl / total,
        fromTrades: true,
      );
    }
    bool inPeriod(DateTime t) {
      switch (period) {
        case _Period.h24:
          return t.isAfter(now.subtract(const Duration(hours: 24)));
        case _Period.d7:
          return t.isAfter(now.subtract(const Duration(days: 7)));
        case _Period.d30:
          return t.isAfter(now.subtract(const Duration(days: 30)));
        case _Period.d90:
          return t.isAfter(now.subtract(const Duration(days: 90)));
        case _Period.ytd:
          return !t.isBefore(DateTime(now.year, 1, 1));
        case _Period.all:
          return true;
      }
    }

    final periodTrades = trades.where((t) {
      final ref = t.exitTime ?? t.entryTime;
      return inPeriod(ref);
    }).toList();

    final useTrades = period != _Period.all
        ? periodTrades.isNotEmpty
        : periodTrades.isNotEmpty;
    if (useTrades) {
      final wins = periodTrades.where((t) => t.pnl > 0).toList();
      final losses = periodTrades.where((t) => t.pnl < 0).toList();
      final grossProfit = wins.fold<double>(0, (a, t) => a + t.pnl);
      final grossLoss = losses.fold<double>(0, (a, t) => a + t.pnl.abs());
      final net = grossProfit - grossLoss;
      final total = periodTrades.length;
      final winRate = total == 0 ? 0.0 : (wins.length / total) * 100;
      final pf = grossLoss == 0
          ? (grossProfit > 0 ? double.infinity : 0.0)
          : grossProfit / grossLoss;
      final avgWin = wins.isEmpty ? 0.0 : grossProfit / wins.length;
      final avgLoss = losses.isEmpty ? 0.0 : grossLoss / losses.length;
      final avgCombined = total == 0 ? 0.0 : net / total;
      Duration avgHoldOf(List<Trade> list) {
        final ds = list
            .where((t) => t.exitTime != null)
            .map((t) => t.exitTime!.difference(t.entryTime))
            .toList();
        if (ds.isEmpty) return Duration.zero;
        final ms = ds.fold<int>(0, (a, d) => a + d.inMilliseconds) ~/ ds.length;
        return Duration(milliseconds: ms);
      }

      final longs = periodTrades.where((t) {
        final d = t.direction.toUpperCase();
        return d == 'BUY' || d == 'LONG';
      }).length;
      final shorts = periodTrades.length - longs;
      return _Metrics(
        netPnl: net,
        grossProfit: grossProfit,
        grossLoss: grossLoss,
        winRate: winRate,
        totalTrades: total,
        wins: wins.length,
        losses: losses.length,
        profitFactor: pf,
        longCount: longs,
        shortCount: shorts,
        avgWinHold: avgHoldOf(wins),
        avgLossHold: avgHoldOf(losses),
        avgHold: avgHoldOf(periodTrades),
        avgWin: avgWin,
        avgLoss: avgLoss,
        avgCombined: avgCombined,
        fromTrades: true,
      );
    }

    final p = perf;
    final total = p?.totalTrades ?? 0;
    final winsN = p?.wins ?? 0;
    final lossesN = p?.losses ?? 0;
    final grossProfit = p?.grossProfit ?? 0.0;
    final grossLoss = p?.grossLoss ?? 0.0;
    final net = p?.netPnl ?? (grossProfit - grossLoss);
    final winRate = p?.winRate ?? (total == 0 ? 0.0 : (winsN / total) * 100);
    final pf = p?.profitFactor ??
        (grossLoss == 0
            ? (grossProfit > 0 ? double.infinity : 0.0)
            : grossProfit / grossLoss);
    final avgWin = p?.avgWin ?? (winsN == 0 ? 0.0 : grossProfit / winsN);
    final avgLoss = p?.avgLoss ?? (lossesN == 0 ? 0.0 : grossLoss / lossesN);
    final avgCombined = total == 0 ? 0.0 : net / total;
    final allClosed = trades;
    Duration avgHoldOf(List<Trade> list) {
      final ds = list
          .where((t) => t.exitTime != null)
          .map((t) => t.exitTime!.difference(t.entryTime))
          .toList();
      if (ds.isEmpty) return Duration.zero;
      final ms = ds.fold<int>(0, (a, d) => a + d.inMilliseconds) ~/ ds.length;
      return Duration(milliseconds: ms);
    }

    final winTrades = allClosed.where((t) => t.pnl > 0).toList();
    final lossTrades = allClosed.where((t) => t.pnl < 0).toList();
    final longs = allClosed.where((t) {
      final d = t.direction.toUpperCase();
      return d == 'BUY' || d == 'LONG';
    }).length;
    final shorts = allClosed.length - longs;
    return _Metrics(
      netPnl: net,
      grossProfit: grossProfit,
      grossLoss: grossLoss,
      winRate: winRate,
      totalTrades: total,
      wins: winsN,
      losses: lossesN,
      profitFactor: pf,
      longCount: longs,
      shortCount: shorts,
      avgWinHold: avgHoldOf(winTrades),
      avgLossHold: avgHoldOf(lossTrades),
      avgHold: avgHoldOf(allClosed),
      avgWin: avgWin,
      avgLoss: avgLoss,
      avgCombined: avgCombined,
      fromTrades: allClosed.isNotEmpty,
    );
  }
}

class _PeriodFilter extends StatelessWidget {
  final _Period selected;
  final ValueChanged<_Period> onChanged;
  const _PeriodFilter({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const items = [
      (_Period.h24, '24H'),
      (_Period.d7, '7D'),
      (_Period.d30, '30D'),
      (_Period.d90, '90D'),
      (_Period.ytd, 'YTD'),
      (_Period.all, 'All'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((e) {
          final active = e.$1 == selected;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: hapt(() => onChanged(e.$1)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: active ? kGold : kDarkCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: active
                          ? kGold
                          : Colors.white.withValues(alpha: 0.06)),
                ),
                child: Text(
                  e.$2,
                  style: TextStyle(
                    color: active ? Colors.black : kTextSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PrimaryMetrics extends StatelessWidget {
  final _Metrics metrics;
  const _PrimaryMetrics({required this.metrics});

  @override
  Widget build(BuildContext context) {
    final pnlColor = metrics.netPnl >= 0 ? kSuccess : kDanger;
    final pnlSign = metrics.netPnl >= 0 ? '+' : '';
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: _MetricCard(
                height: 180,
                label: 'Profit and loss',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$pnlSign\$${metrics.netPnl.toStringAsFixed(2)}',
                        style: TextStyle(
                            color: pnlColor,
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      metrics.netPnl >= 0
                          ? 'Net profit for selected period'
                          : 'Net loss for selected period',
                      style:
                          const TextStyle(color: kTextSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: _MetricCard(
                height: 180,
                label: 'Win rate',
                trailing: _WinRateBadge(rate: metrics.winRate),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(),
                    Center(
                      child: _WinRateRing(rate: metrics.winRate),
                    ),
                    const SizedBox(height: 10),
                    Text('${metrics.winRate.toStringAsFixed(0)}%',
                        style: const TextStyle(
                            color: kTextPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                height: 120,
                label: 'Total trades',
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text('${metrics.totalTrades}',
                      style: const TextStyle(
                          color: kTextPrimary,
                          fontSize: 34,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricCard(
                height: 120,
                label: 'Profit factor',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(_fmtPf(metrics.profitFactor),
                        style: const TextStyle(
                            color: kTextPrimary,
                            fontSize: 30,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      metrics.grossLoss > 0
                          ? 'Made \$${(metrics.grossProfit / metrics.grossLoss).toStringAsFixed(2)} per \$1 lost'
                          : (metrics.grossProfit > 0
                              ? 'No losses in period'
                              : 'No closed trades'),
                      style: const TextStyle(
                          color: kTextSecondary, fontSize: 10, height: 1.25),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MetricCard(
                height: 120,
                label: 'Trade sentiment',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Text('${metrics.longCount}',
                            style: const TextStyle(
                                color: kTextPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w800)),
                        const Spacer(),
                        Text('${metrics.shortCount}',
                            style: const TextStyle(
                                color: kTextPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _SentimentBar(
                        longs: metrics.longCount, shorts: metrics.shortCount),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Text('Short',
                            style:
                                TextStyle(color: kTextSecondary, fontSize: 10)),
                        Spacer(),
                        Text('Long',
                            style:
                                TextStyle(color: kTextSecondary, fontSize: 10)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _fmtPf(double pf) {
    if (pf.isInfinite) return '∞';
    if (pf == 0 && pf.isNaN) return '--';
    return pf.toStringAsFixed(2);
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final Widget child;
  final Widget? trailing;
  final double? height;
  const _MetricCard(
      {required this.label, required this.child, this.trailing, this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(label,
                      style: const TextStyle(
                          color: kTextSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500))),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _WinRateBadge extends StatelessWidget {
  final double rate;
  const _WinRateBadge({required this.rate});

  @override
  Widget build(BuildContext context) {
    final label = rate >= 60 ? 'High' : (rate >= 45 ? 'Moderate' : 'Low');
    return Text(label,
        style: const TextStyle(
            color: kTextMuted, fontSize: 10, fontWeight: FontWeight.w500));
  }
}

class _WinRateRing extends StatelessWidget {
  final double rate;
  const _WinRateRing({required this.rate});

  @override
  Widget build(BuildContext context) {
    final v = (rate / 100).clamp(0.0, 1.0);
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: CircularProgressIndicator(
              value: 1,
              strokeWidth: 7,
              color: Colors.white.withValues(alpha: 0.06),
            ),
          ),
          SizedBox(
            width: 72,
            height: 72,
            child: CircularProgressIndicator(
              value: v,
              strokeWidth: 7,
              strokeCap: StrokeCap.round,
              color: kGold,
              backgroundColor: Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }
}

class _SentimentBar extends StatelessWidget {
  final int longs;
  final int shorts;
  const _SentimentBar({required this.longs, required this.shorts});

  @override
  Widget build(BuildContext context) {
    final total = longs + shorts;
    final longFrac = total == 0 ? 0.5 : longs / total;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 7,
        child: Row(
          children: [
            Expanded(
                flex: ((1 - longFrac) * 1000).round().clamp(1, 999),
                child: Container(color: const Color(0xFFE86A4A))),
            const SizedBox(width: 2),
            Expanded(
                flex: (longFrac * 1000).round().clamp(1, 999),
                child: Container(color: kGold)),
          ],
        ),
      ),
    );
  }
}

class _HoldingSection extends StatelessWidget {
  final _Metrics metrics;
  const _HoldingSection({required this.metrics});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Average holding time and return',
              style: TextStyle(
                  color: kTextSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(flex: 3, child: SizedBox()),
              Expanded(
                  flex: 3,
                  child: Text('Holding',
                      style: TextStyle(
                          color: kTextMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w600))),
              Expanded(
                  flex: 3,
                  child: Text('Return',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          color: kTextMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w600))),
            ],
          ),
          const SizedBox(height: 10),
          _holdRow(
              'Profit', metrics.avgWinHold, metrics.avgWin, kSuccess, true),
          const SizedBox(height: 10),
          _holdRow('Loss', metrics.avgLossHold, -metrics.avgLoss.abs(), kDanger,
              false),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(color: kDarkBorder, height: 1)),
          _holdRow(
              'Combined',
              metrics.avgHold,
              metrics.avgCombined,
              metrics.avgCombined >= 0 ? kSuccess : kDanger,
              metrics.avgCombined >= 0),
        ],
      ),
    );
  }

  Widget _holdRow(
      String label, Duration d, double amount, Color color, bool positive) {
    final amt = amount;
    final sign = amt >= 0 ? '+' : '';
    return Row(
      children: [
        Expanded(
            flex: 3,
            child: Text(label,
                style: const TextStyle(
                    color: kTextPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500))),
        Expanded(
            flex: 3,
            child: Text(_fmtDuration(d),
                style: const TextStyle(
                    color: kTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700))),
        Expanded(
          flex: 3,
          child: Text(
            '$sign\$${amt.abs().toStringAsFixed(2)}',
            textAlign: TextAlign.right,
            style: TextStyle(
                color: color, fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  static String _fmtDuration(Duration d) {
    if (d == Duration.zero) return '--';
    final totalMin = d.inMinutes;
    if (totalMin < 60) return '${totalMin}m';
    final h = totalMin ~/ 60;
    final m = totalMin % 60;
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }
}

class _EquitySection extends StatelessWidget {
  final List<EquityPoint> curve;
  const _EquitySection({required this.curve});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Equity curve',
                  style: TextStyle(
                      color: kTextSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
              const Spacer(),
              if (curve.length >= 2)
                _DeltaPill(start: curve.first.balance, end: curve.last.balance),
            ],
          ),
          const SizedBox(height: 12),
          if (curve.length >= 2)
            EquityChart(data: curve)
          else
            const SizedBox(
              height: 120,
              child: Center(
                  child: Text('Not enough data for curve',
                      style: TextStyle(color: kTextMuted, fontSize: 12))),
            ),
        ],
      ),
    );
  }
}

class _DeltaPill extends StatelessWidget {
  final double start;
  final double end;
  const _DeltaPill({required this.start, required this.end});

  @override
  Widget build(BuildContext context) {
    final delta = end - start;
    final up = delta >= 0;
    final color = up ? kSuccess : kDanger;
    final pct = start == 0 ? 0.0 : (delta / start) * 100;
    final sign = up ? '+' : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8)),
      child: Text('$sign${pct.toStringAsFixed(2)}%',
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }
}
