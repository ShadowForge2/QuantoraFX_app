double toDoubleSafe(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

int toIntSafe(dynamic v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  if (v is String) {
    return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? fallback;
  }
  return fallback;
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

class PairQuote {
  final String symbol;
  final double bid;
  final double ask;
  final int digits;

  PairQuote({
    required this.symbol,
    required this.bid,
    required this.ask,
    this.digits = 2,
  });

  double get spread => ask - bid;

  factory PairQuote.fromJson(Map<String, dynamic> json) {
    return PairQuote(
      symbol: (json['symbol'] ?? '').toString(),
      bid: toDoubleSafe(json['bid']),
      ask: toDoubleSafe(json['ask']),
      digits: toIntSafe(json['digits'], 2),
    );
  }
}

DateTime? parseUtcTime(String? val) {
  if (val == null || val.isEmpty) return null;
  final s = val.trim();
  final hasZone = s.endsWith('Z') || RegExp(r'[+-]\d{2}:\d{2}$').hasMatch(s);
  return DateTime.tryParse(hasZone ? s : '${s}Z')?.toLocal();
}

class OpenPosition {
  final String ticket;
  final String symbol;
  final String direction;
  final double volume;
  final double entryPrice;
  final double currentPrice;
  final double profit;
  final DateTime? openedAt;

  OpenPosition({
    required this.ticket,
    required this.symbol,
    required this.direction,
    required this.volume,
    required this.entryPrice,
    required this.currentPrice,
    required this.profit,
    this.openedAt,
  });

  int get priceDecimals {
    final s = symbol.toUpperCase();
    if (s.contains('US100') || s.contains('NASD') || s.contains('NAS')) {
      return 1;
    }
    if (s.contains('XAU') || s.contains('GOLD')) return 2;
    return entryPrice > 10000 ? 1 : 2;
  }

  factory OpenPosition.fromJson(Map<String, dynamic> json) {
    final rawSym = (json['symbol'] ?? '').toString();
    return OpenPosition(
      ticket: (json['ticket'] ?? json['id'] ?? '').toString(),
      symbol: rawSym.isNotEmpty ? rawSym : (json['_symbol_code'] ?? '').toString(),
      direction: (json['type'] ?? json['direction'] ?? 'BUY').toString().toUpperCase(),
      volume: toDoubleSafe(json['volume'] ?? json['lot']),
      entryPrice: toDoubleSafe(json['price_open'] ?? json['entry_price']),
      currentPrice: toDoubleSafe(json['price_current'] ?? json['current_price']),
      profit: toDoubleSafe(json['profit'] ?? json['pnl']),
      openedAt: parseUtcTime(
          (json['time'] ?? json['opened_at'] ?? json['entry_time'])?.toString()),
    );
  }

  Map<String, dynamic> toTradeJson(double balance, double score) {
    return {
      'entry_time':
          (openedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'direction': direction,
      'lot': volume,
      'entry_price': entryPrice,
      'current_price': currentPrice,
      'exit_time': null,
      'exit_price': null,
      'pnl': profit,
      'ticket': ticket,
      'symbol': symbol,
      'score': score,
      'exit_reason': '',
      'balance': balance,
      'estimated': false,
    };
  }
}

class BotState {
  final String status;
  final String state;
  final bool connected;
  final String broker;
  final String symbol;
  final double balance;
  final double dailyPnl;
  final double bid;
  final double ask;
  final String bias;
  final double biasStrength;
  final int openPositions;
  final double openPnl;
  final List<OpenPosition> openTrades;
  final List<Map<String, dynamic>> closedTrades;
  final int tradesVersion;
  final DateTime timestamp;
  final List<PairQuote> quotes;

  BotState({
    required this.status,
    required this.state,
    required this.connected,
    required this.broker,
    required this.symbol,
    required this.balance,
    required this.dailyPnl,
    required this.bid,
    required this.ask,
    required this.bias,
    required this.biasStrength,
    required this.openPositions,
    this.openPnl = 0,
    this.openTrades = const [],
    this.closedTrades = const [],
    this.tradesVersion = 0,
    required this.timestamp,
    this.quotes = const [],
  });

  double get spread => ask - bid;
  bool get isTradeable => bias == "BULLISH" || bias == "BEARISH";
  int get priceDecimals {
    final s = symbol.toUpperCase();
    if (s.contains('US100') || s.contains('NASD') || s.contains('NAS')) {
      return 1;
    }
    if (s.contains('XAU') || s.contains('GOLD')) return 2;
    return bid > 10000 ? 1 : 2;
  }

  factory BotState.fromJson(Map<String, dynamic> json) {
    return BotState(
      status: json['status'] ?? 'unknown',
      state: json['state'] ?? 'IDLE',
      connected: json['connected'] == true,
      broker: json['broker'] ?? '',
      symbol: json['symbol'] ?? '--',
      balance: toDoubleSafe(json['balance']),
      dailyPnl: toDoubleSafe(json['daily_pnl']),
      bid: toDoubleSafe(json['bid']),
      ask: toDoubleSafe(json['ask']),
      bias: json['bias'] ?? 'NEUTRAL',
      biasStrength: toDoubleSafe(json['bias_strength']),
      openPositions: toIntSafe(json['open_positions']),
      openPnl: toDoubleSafe(json['open_pnl']),
      timestamp: DateTime.now(),
    );
  }

  factory BotState.fromApiResponse(Map<String, dynamic> json) {
    final bot = _map(json['bot']);
    final topAccount = _map(json['account']);
    final account = topAccount.isNotEmpty ? topAccount : _map(bot['account']);
    final bias = _map(bot['bias']);
    final botPositions = _map(bot['positions']);
    final positions =
        botPositions.isNotEmpty ? botPositions : _map(json['positions']);

    final isRunning = json['running'] == true;
    final hasError = account['error'] != null;

    final rawQuotes = account['quotes'];
    final quotes = rawQuotes is List
        ? rawQuotes
            .whereType<Map>()
            .map((q) => PairQuote.fromJson(Map<String, dynamic>.from(q)))
            .where((q) => q.symbol.isNotEmpty)
            .toList()
        : <PairQuote>[];

    final rawPositions = positions['positions'];
    final openTrades = rawPositions is List
        ? rawPositions
            .whereType<Map>()
            .map((p) => OpenPosition.fromJson(Map<String, dynamic>.from(p)))
            .where((p) => p.ticket.isNotEmpty)
            .toList()
        : <OpenPosition>[];

    final rawOpenPnl = account['profit'] ?? positions['open_pnl'];
    final openPnl = rawOpenPnl != null
        ? toDoubleSafe(rawOpenPnl)
        : openTrades.fold<double>(0, (sum, p) => sum + p.profit);
    final cashBalance = toDoubleSafe(account['balance']);
    final rawEquity = account['equity'];
    final displayBalance = rawEquity != null
        ? toDoubleSafe(rawEquity)
        : cashBalance + openPnl;

    final rawClosed = bot['closed_trades'];
    final closedTrades = rawClosed is List
        ? rawClosed
            .whereType<Map>()
            .map((c) => Map<String, dynamic>.from(c))
            .toList()
        : <Map<String, dynamic>>[];

    return BotState(
      status: isRunning ? 'running' : 'stopped',
      state: bot['state'] ?? (isRunning ? 'AWAITING_SIGNAL' : 'IDLE'),
      connected: !hasError && account.isNotEmpty,
      broker: 'Capital.com',
      symbol: bot['symbol'] ?? '--',
      balance: displayBalance,
      dailyPnl: toDoubleSafe(positions['daily_pnl']),
      bid: toDoubleSafe(account['bid']),
      ask: toDoubleSafe(account['ask']),
      bias: bias['bias'] ?? 'NEUTRAL',
      biasStrength: toDoubleSafe(bias['strength']) * 100,
      openPositions: toIntSafe(positions['open_count'], openTrades.length),
      openPnl: openPnl,
      openTrades: openTrades,
      closedTrades: closedTrades,
      tradesVersion: toIntSafe(bot['trades_version'] ?? positions['trades_version']),
      timestamp: DateTime.now(),
      quotes: quotes,
    );
  }

  BotState copyWith({
    String? status,
    String? state,
    bool? connected,
    String? broker,
    String? symbol,
    double? balance,
    double? dailyPnl,
    double? bid,
    double? ask,
    String? bias,
    double? biasStrength,
    int? openPositions,
    double? openPnl,
    List<OpenPosition>? openTrades,
    List<Map<String, dynamic>>? closedTrades,
    int? tradesVersion,
    List<PairQuote>? quotes,
  }) {
    return BotState(
      status: status ?? this.status,
      state: state ?? this.state,
      connected: connected ?? this.connected,
      broker: broker ?? this.broker,
      symbol: symbol ?? this.symbol,
      balance: balance ?? this.balance,
      dailyPnl: dailyPnl ?? this.dailyPnl,
      bid: bid ?? this.bid,
      ask: ask ?? this.ask,
      bias: bias ?? this.bias,
      biasStrength: biasStrength ?? this.biasStrength,
      openPositions: openPositions ?? this.openPositions,
      openPnl: openPnl ?? this.openPnl,
      openTrades: openTrades ?? this.openTrades,
      closedTrades: closedTrades ?? this.closedTrades,
      tradesVersion: tradesVersion ?? this.tradesVersion,
      timestamp: DateTime.now(),
      quotes: quotes ?? this.quotes,
    );
  }
}
