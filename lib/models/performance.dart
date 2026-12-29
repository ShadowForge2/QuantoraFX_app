import 'bot_state.dart';

class Performance {
  final String period;
  final int totalTrades;
  final int wins;
  final int losses;
  final double winRate;
  final double grossProfit;
  final double grossLoss;
  final double netPnl;
  final double profitFactor;
  final double avgWin;
  final double avgLoss;
  final double maxDrawdown;
  final double startingBalance;
  final double endingBalance;
  final double returnPct;
  final double netDeposits;
  final double deposits;
  final double withdrawals;
  final double tradingPnl;
  final List<MonthlyBreakdown> monthly;
  final List<DailyBreakdown> daily;

  Performance({
    this.period = 'all',
    required this.totalTrades,
    required this.wins,
    required this.losses,
    required this.winRate,
    required this.grossProfit,
    required this.grossLoss,
    required this.netPnl,
    required this.profitFactor,
    required this.avgWin,
    required this.avgLoss,
    required this.maxDrawdown,
    required this.startingBalance,
    required this.endingBalance,
    required this.returnPct,
    this.netDeposits = 0,
    this.deposits = 0,
    this.withdrawals = 0,
    this.tradingPnl = 0,
    required this.monthly,
    required this.daily,
  });

  factory Performance.fromJson(Map<String, dynamic> json) {
    return Performance(
      period: (json['period'] ?? 'all').toString(),
      totalTrades: toIntSafe(json['trades']),
      wins: toIntSafe(json['wins']),
      losses: toIntSafe(json['losses']),
      winRate: toDoubleSafe(json['win_rate']),
      grossProfit: toDoubleSafe(json['gross_profit']),
      grossLoss: toDoubleSafe(json['gross_loss']),
      netPnl: toDoubleSafe(json['net_pnl']),
      profitFactor: toDoubleSafe(json['profit_factor']),
      avgWin: toDoubleSafe(json['avg_win']),
      avgLoss: toDoubleSafe(json['avg_loss']),
      maxDrawdown: toDoubleSafe(json['max_dd']),
      startingBalance: toDoubleSafe(json['starting_balance']),
      endingBalance: toDoubleSafe(json['ending_balance']),
      returnPct: toDoubleSafe(json['return_pct']),
      netDeposits: toDoubleSafe(json['net_deposits']),
      deposits: toDoubleSafe(json['deposits']),
      withdrawals: toDoubleSafe(json['withdrawals']),
      tradingPnl: toDoubleSafe(json['trading_pnl'] ?? json['net_pnl']),
      monthly: (json['monthly'] as List?)
              ?.whereType<Map>()
              .map((m) => MonthlyBreakdown.fromJson(
                  Map<String, dynamic>.from(m)))
              .toList() ??
          [],
      daily: (json['daily'] as List?)
              ?.whereType<Map>()
              .map((d) => DailyBreakdown.fromJson(
                  Map<String, dynamic>.from(d)))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
        'period': period,
        'trades': totalTrades,
        'wins': wins,
        'losses': losses,
        'win_rate': winRate,
        'gross_profit': grossProfit,
        'gross_loss': grossLoss,
        'net_pnl': netPnl,
        'profit_factor': profitFactor,
        'avg_win': avgWin,
        'avg_loss': avgLoss,
        'max_dd': maxDrawdown,
        'starting_balance': startingBalance,
        'ending_balance': endingBalance,
        'return_pct': returnPct,
        'net_deposits': netDeposits,
        'deposits': deposits,
        'withdrawals': withdrawals,
        'trading_pnl': tradingPnl,
        'monthly': monthly
            .map((m) => {
                  'month': m.month,
                  'trades': m.trades,
                  'pnl': m.pnl,
                  'wr': m.winRate
                })
            .toList(),
        'daily': daily
            .map((d) => {
                  'date': d.date,
                  'trades': d.trades,
                  'pnl': d.pnl,
                  'wr': d.winRate
                })
            .toList(),
      };
}

class DailyBreakdown {
  final String date;
  final int trades;
  final double pnl;
  final double winRate;

  DailyBreakdown({
    required this.date,
    required this.trades,
    required this.pnl,
    required this.winRate,
  });

  factory DailyBreakdown.fromJson(Map<String, dynamic> json) {
    return DailyBreakdown(
      date: (json['date'] ?? '').toString(),
      trades: toIntSafe(json['trades']),
      pnl: toDoubleSafe(json['pnl']),
      winRate: toDoubleSafe(json['wr']),
    );
  }
}

class MonthlyBreakdown {
  final String month;
  final int trades;
  final double pnl;
  final double winRate;

  MonthlyBreakdown({
    required this.month,
    required this.trades,
    required this.pnl,
    required this.winRate,
  });

  factory MonthlyBreakdown.fromJson(Map<String, dynamic> json) {
    return MonthlyBreakdown(
      month: (json['month'] ?? '').toString(),
      trades: toIntSafe(json['trades']),
      pnl: toDoubleSafe(json['pnl']),
      winRate: toDoubleSafe(json['wr']),
    );
  }
}

class EquityPoint {
  final DateTime time;
  final double balance;

  EquityPoint({required this.time, required this.balance});

  factory EquityPoint.fromJson(Map<String, dynamic> json) {
    return EquityPoint(
      time: parseUtcTime(json['time']?.toString()) ?? DateTime.now(),
      balance: toDoubleSafe(json['balance']),
    );
  }
}
