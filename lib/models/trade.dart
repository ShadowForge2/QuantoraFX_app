import 'bot_state.dart';

class Trade {
  final String id;
  final DateTime entryTime;
  final DateTime? exitTime;
  final String direction;
  final double entryPrice;
  final double? currentPrice;
  final double? exitPrice;
  final double pnl;
  final double lot;
  final int numTrades;
  final double score;
  final String exitReason;
  final double balance;
  final String symbol;
  final bool estimated;

  Trade({
    required this.id,
    required this.entryTime,
    this.exitTime,
    required this.direction,
    required this.entryPrice,
    this.currentPrice,
    this.exitPrice,
    required this.pnl,
    required this.lot,
    required this.numTrades,
    required this.score,
    this.exitReason = '',
    required this.balance,
    this.symbol = '',
    this.estimated = false,
  });

  bool get isWin => pnl > 0;
  bool get isOpen => exitTime == null;
  int get priceDecimals {
    final s = symbol.toUpperCase();
    if (s.contains('US100') || s.contains('NASD') || s.contains('NAS')) {
      return 1;
    }
    if (s.contains('XAU') || s.contains('GOLD')) return 2;
    return entryPrice > 10000 ? 1 : 2;
  }

  int get barsHeld =>
      exitTime != null ? exitTime!.difference(entryTime).inMinutes ~/ 5 : 0;

  factory Trade.fromJson(Map<String, dynamic> json) {
    String? strOrNull(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    final exitTime =
        parseUtcTime(strOrNull(json['exit_time']) ?? strOrNull(json['closed_at']));
    final curRaw = json['current_price'] ?? json['price_current'];
    final exitRaw = json['exit_price'] ?? json['price_close'];

    return Trade(
      id: (json['ticket'] ?? json['id'] ?? '').toString(),
      entryTime: parseUtcTime(
              strOrNull(json['entry_time']) ?? strOrNull(json['opened_at'])) ??
          DateTime.utc(1970),
      exitTime: exitTime,
      direction:
          (json['direction'] ?? json['type'] ?? 'BUY').toString().toUpperCase(),
      entryPrice: toDoubleSafe(json['entry_price'] ?? json['price_open']),
      currentPrice: curRaw != null ? toDoubleSafe(curRaw) : null,
      exitPrice: exitTime != null && exitRaw != null
          ? toDoubleSafe(exitRaw)
          : null,
      pnl: toDoubleSafe(json['pnl'] ?? json['profit']),
      lot: toDoubleSafe(json['lot'] ?? json['volume']),
      numTrades: toIntSafe(json['num_trades'], 1),
      score: toDoubleSafe(json['score'] ?? json['entry_score']),
      exitReason: (json['exit_reason'] ?? '').toString(),
      balance: toDoubleSafe(json['balance']),
      symbol: (json['symbol'] ?? '').toString(),
      estimated: json['estimated'] == true,
    );
  }
}
