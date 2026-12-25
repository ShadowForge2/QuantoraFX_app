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
    final d = json['digits'];
    return PairQuote(
      symbol: (json['symbol'] ?? '').toString(),
      bid: (json['bid'] ?? 0).toDouble(),
      ask: (json['ask'] ?? 0).toDouble(),
      digits: d is num ? d.toInt() : 2,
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
    return OpenPosition(
      ticket: (json['ticket'] ?? '').toString(),
      symbol: (json['symbol'] ?? '').toString(),
      direction: (json['type'] ?? 'BUY').toString(),
      volume: (json['volume'] ?? 0).toDouble(),
      entryPrice: (json['price_open'] ?? 0).toDouble(),
      currentPrice: (json['price_current'] ?? 0).toDouble(),
      profit: (json['profit'] ?? 0).toDouble(),
      openedAt: parseUtcTime(json['time']?.toString()),
    );
  }

  Map<String, dynamic> toTradeJson(double balance, double score) {
    return {
      'entry_time': openedAt?.toUtc().toIso8601String() ?? '',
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
      connected: json['connected'] ?? false,
      broker: json['broker'] ?? '',
      symbol: json['symbol'] ?? '--',
      balance: (json['balance'] ?? 0).toDouble(),
      dailyPnl: (json['daily_pnl'] ?? 0).toDouble(),
      bid: (json['bid'] ?? 0).toDouble(),
      ask: (json['ask'] ?? 0).toDouble(),
      bias: json['bias'] ?? 'NEUTRAL',
      biasStrength: (json['bias_strength'] ?? 0).toDouble(),
      openPositions: json['open_positions'] ?? 0,
      openPnl: (json['open_pnl'] ?? 0).toDouble(),
      timestamp: DateTime.now(),
    );
  }

  factory BotState.fromApiResponse(Map<String, dynamic> json) {
    final bot = json['bot'] as Map<String, dynamic>? ?? {};
    final account = json['account'] as Map<String, dynamic>? ?? {};
    final bias = bot['bias'] as Map<String, dynamic>? ?? {};
    final positions = bot['positions'] as Map<String, dynamic>? ?? {};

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
            .toList()
        : <OpenPosition>[];

    final rawOpenPnl = account['profit'];
    final openPnl = rawOpenPnl is num
        ? rawOpenPnl.toDouble()
        : openTrades.fold<double>(0, (sum, p) => sum + p.profit);
    final cashBalance = (account['balance'] ?? 0).toDouble();
    final rawEquity = account['equity'];
    final displayBalance =
        rawEquity is num ? rawEquity.toDouble() : cashBalance + openPnl;

    return BotState(
      status: isRunning ? 'running' : 'stopped',
      state: bot['state'] ?? (isRunning ? 'AWAITING_SIGNAL' : 'IDLE'),
      connected: !hasError,
      broker: 'Capital.com',
      symbol: bot['symbol'] ?? '--',
      balance: displayBalance,
      dailyPnl: (positions['daily_pnl'] ?? 0).toDouble(),
      bid: (account['bid'] ?? 0).toDouble(),
      ask: (account['ask'] ?? 0).toDouble(),
      bias: bias['bias'] ?? 'NEUTRAL',
      biasStrength: ((bias['strength'] ?? 0) * 100).toDouble(),
      openPositions: (positions['open_count'] ?? openTrades.length).toInt(),
      openPnl: openPnl,
      openTrades: openTrades,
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
      timestamp: DateTime.now(),
      quotes: quotes ?? this.quotes,
    );
  }
}
