import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/bot_provider.dart';
import '../models/bot_state.dart';
import '../models/performance.dart';
import '../widgets/status_indicator.dart';
import '../widgets/equity_chart.dart';
import '../widgets/skeletons/dashboard_skeleton.dart';
import '../widgets/fade_in_scale.dart';
import '../widgets/terminal_log.dart';
import '../widgets/ui/haptic.dart';
import 'subscription_screen.dart';
import 'analytics_screen.dart';
import '../theme.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _dismissedWithdrawNotice = false;
  bool _dismissedSubscriptionNotice = false;
  bool _dismissedDemoNotice = false;
  bool _analyticsExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadDismissedDemoNotice();
  }

  Future<void> _loadDismissedDemoNotice() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt('_dismissedDemoNotice');
    if (ts != null && DateTime.now().millisecondsSinceEpoch - ts < 86400000) {
      if (mounted) setState(() => _dismissedDemoNotice = true);
    }
  }

  Future<void> _dismissDemoNotice() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        '_dismissedDemoNotice', DateTime.now().millisecondsSinceEpoch);
    if (mounted) setState(() => _dismissedDemoNotice = true);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BotProvider>(
      builder: (context, bp, _) {
        final s = bp.state;
        if (s == null || !bp.dataLoaded) {
          if (bp.serverUnreachable) return _buildLoadingState(bp);
          return const DashboardSkeleton();
        }

        return RefreshIndicator(
          onRefresh: () async => bp.refresh(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FadeInScale(
                child: _buildHeader(s, bp),
              ),
              if (bp.connectionError != null) ...[
                const SizedBox(height: 12),
                FadeInScale(
                  child: _buildConnectionErrorNotice(bp.connectionError!),
                ),
              ],
              if (bp.botRunning && !_dismissedWithdrawNotice)
                _buildWithdrawNotice(),
              if (!bp.canTrade &&
                  !bp.isDemo &&
                  !bp.hasNoAccounts &&
                  !bp.botRunning &&
                  !_dismissedSubscriptionNotice &&
                  bp.subscription.isNotEmpty)
                _buildSubscriptionBanner(context),
              if (bp.isDemo && !_dismissedDemoNotice) _buildDemoNotice(),
              const SizedBox(height: 16),
              FadeInScale(
                delay: const Duration(milliseconds: 100),
                child: _buildPriceRow(s),
              ),
              if (s.openTrades.isNotEmpty) ...[
                const SizedBox(height: 20),
                FadeInScale(
                  delay: const Duration(milliseconds: 150),
                  child: _buildOpenTradesCard(s),
                ),
              ],
              const SizedBox(height: 20),
              const FadeInScale(
                delay: Duration(milliseconds: 200),
                child: _SectionTitle('Analytics'),
              ),
              const SizedBox(height: 10),
              FadeInScale(
                delay: const Duration(milliseconds: 260),
                child: _buildAnalyticsSummary(bp),
              ),
              const SizedBox(height: 20),
              FadeInScale(
                delay: const Duration(milliseconds: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('Terminal'),
                    const SizedBox(height: 8),
                    TerminalLog(logs: bp.logs, height: 200),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLoadingState(BotProvider bp) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: kGold),
          ),
          const SizedBox(height: 16),
          Text(
            bp.connectionError ?? 'Connecting to server...',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: bp.connectionError != null ? kDanger : Colors.white70,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            bp.connectionError != null
                ? 'Please try again in a moment.'
                : 'This may take a moment on first load',
            style: TextStyle(color: kTextSecondary, fontSize: 12),
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: hapt(() => bp.refresh()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: kGold.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kGold.withValues(alpha: 0.3)),
              ),
              child: const Text(
                'Retry',
                style: TextStyle(
                    color: kGold, fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionErrorNotice(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kDanger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kDanger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, color: kDanger, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: kDanger, fontSize: 12, height: 1.3),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: hapt(() => context.read<BotProvider>().refresh()),
            child: const Text(
              'RETRY',
              style: TextStyle(
                  color: kGold, fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(s, BotProvider bp) {
    final isBullish = s.bias == 'BULLISH' || s.bias == 'BUY';
    final isConnecting = bp.connecting;
    final connectionError = bp.connectionError;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), kDarkSurface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildLogo(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [kGold, Color(0xFFD4AF37), kGold],
                          stops: [0.0, 0.5, 1.0],
                        ).createShader(bounds),
                        blendMode: BlendMode.srcIn,
                        child: const Text('QuantoraFX',
                            style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 1.5,
                                height: 1.2)),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'AI-Powered Forex Trading',
                      style: TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: Colors.white.withValues(alpha: 0.6),
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    StatusIndicator(
                      active: s.connected || isConnecting,
                      label: isConnecting
                          ? 'Connecting...'
                          : connectionError != null
                              ? 'Error'
                              : s.broker,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildStateBadge(s),
            ],
          ),
          const SizedBox(height: 12),
          Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [_buildSubscriptionBtn()]),
          const SizedBox(height: 12),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.04)),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('MARKET BIAS',
                        style: TextStyle(
                            color: kTextSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          isBullish
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          color: isBullish ? kSuccess : kDanger,
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isBullish ? 'BULLISH' : 'BEARISH',
                          style: TextStyle(
                            color: isBullish ? kSuccess : kDanger,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'STR: ${s.biasStrength}%',
                          style: TextStyle(
                            color: (isBullish ? kSuccess : kDanger)
                                .withValues(alpha: 0.5),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('BALANCE',
                      style: TextStyle(
                          color: kTextSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.8)),
                  const SizedBox(height: 2),
                  Text(
                    '\$${s.balance.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: kTextPrimary,
                      letterSpacing: -1.0,
                    ),
                  ),
                  if (s.openTrades.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: (s.openPnl >= 0 ? kSuccess : kDanger)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${s.openPnl >= 0 ? '+' : ''}\$${s.openPnl.toStringAsFixed(2)} live',
                        style: TextStyle(
                          color: s.openPnl >= 0 ? kSuccess : kDanger,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text('OPEN POSITIONS',
                  style: TextStyle(
                      color: kTextSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8)),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: kGold.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${s.openPositions}',
                  style: const TextStyle(
                    color: kGold,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOpenTradesCard(BotState s) {
    final pnlColor = s.openPnl >= 0 ? kSuccess : kDanger;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kGold.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('OPEN POSITIONS',
                  style: TextStyle(
                      color: kTextSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: kGold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('${s.openTrades.length} LIVE',
                    style: const TextStyle(
                        color: kGold,
                        fontSize: 10,
                        fontWeight: FontWeight.w800)),
              ),
              const Spacer(),
              Text(
                '${s.openPnl >= 0 ? '+' : ''}\$${s.openPnl.toStringAsFixed(2)}',
                style: TextStyle(
                    color: pnlColor, fontSize: 15, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final p in s.openTrades) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: (p.direction == 'BUY' ? kSuccess : kDanger)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(p.direction,
                            style: TextStyle(
                                color:
                                    p.direction == 'BUY' ? kSuccess : kDanger,
                                fontSize: 10,
                                fontWeight: FontWeight.w800)),
                      ),
                      if (p.symbol.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(p.symbol,
                            style: const TextStyle(
                                color: kTextPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      ],
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ticket ${p.ticket}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: kTextSecondary.withValues(alpha: 0.8),
                              fontSize: 10),
                        ),
                      ),
                      Text(
                        '${p.profit >= 0 ? '+' : ''}\$${p.profit.toStringAsFixed(2)}',
                        style: TextStyle(
                            color: p.profit >= 0 ? kSuccess : kDanger,
                            fontSize: 14,
                            fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _miniStat(
                          'Entry',
                          '\$${p.entryPrice.toStringAsFixed(p.priceDecimals)}',
                          kTextPrimary),
                      _miniStat(
                          'Current',
                          '\$${p.currentPrice.toStringAsFixed(p.priceDecimals)}',
                          kTextPrimary),
                      _miniStat('Lot', p.volume.toStringAsFixed(2), kGold),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLogo() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [kGold.withValues(alpha: 0.3), kGold.withValues(alpha: 0.05)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kGold.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
              color: kGold.withValues(alpha: 0.1),
              blurRadius: 8,
              spreadRadius: 1)
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset('assets/images/logo.png',
            width: 48, height: 48, fit: BoxFit.cover),
      ),
    );
  }

  Widget _buildStateBadge(s) {
    final bp = context.read<BotProvider>();
    final isConnecting = bp.connecting;
    final connectionError = bp.connectionError;
    final displayState = isConnecting ? 'CONNECTING' : s.state;
    final displayColor = isConnecting
        ? Colors.amber
        : connectionError != null
            ? Colors.red
            : _stateColor(s.state);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: displayColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: displayColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isConnecting)
            const SizedBox(
              width: 8,
              height: 8,
              child: CircularProgressIndicator(
                  strokeWidth: 1.5, color: Colors.amber),
            ),
          if (isConnecting) const SizedBox(width: 4),
          Text(
            displayState.replaceAll('_', ' '),
            style: TextStyle(
                color: displayColor,
                fontWeight: FontWeight.w700,
                fontSize: 9,
                letterSpacing: 0.6),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionBtn() {
    return GestureDetector(
      onTap: hapt(() => Navigator.push(context,
          MaterialPageRoute(builder: (_) => const SubscriptionScreen()))),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: kGold.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kGold.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.credit_card_rounded,
                color: kGold.withValues(alpha: 0.7), size: 12),
            const SizedBox(width: 4),
            Text('SUBSCRIPTION',
                style: TextStyle(
                    color: kGold.withValues(alpha: 0.7),
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4)),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceRow(BotState? s) {
    final quotes = s?.quotes ?? const <PairQuote>[];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.03)),
      ),
      child: quotes.isEmpty
          ? _singleQuoteRow(s)
          : Column(
              children: [
                _quoteHeader(),
                const SizedBox(height: 6),
                for (int i = 0; i < quotes.length; i++) ...[
                  if (i > 0)
                    Divider(
                        height: 18,
                        color: Colors.white.withValues(alpha: 0.05)),
                  _quoteRow(quotes[i]),
                ],
              ],
            ),
    );
  }

  Widget _singleQuoteRow(BotState? s) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _priceItem('BID', (s?.bid ?? 0).toStringAsFixed(s?.priceDecimals ?? 2),
            kTextPrimary),
        _divider(),
        _priceItem('ASK', (s?.ask ?? 0).toStringAsFixed(s?.priceDecimals ?? 2),
            kTextPrimary),
        _divider(),
        _priceItem('SPREAD',
            (s?.spread ?? 0).toStringAsFixed(s?.priceDecimals ?? 2), kGold),
      ],
    );
  }

  Widget _quoteHeader() {
    const style = TextStyle(
        color: kTextSecondary,
        fontSize: 9,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8);
    return const Row(
      children: [
        Expanded(flex: 4, child: Text('PAIR', style: style)),
        Expanded(
            flex: 3,
            child: Text('BID', textAlign: TextAlign.right, style: style)),
        Expanded(
            flex: 3,
            child: Text('ASK', textAlign: TextAlign.right, style: style)),
        Expanded(
            flex: 3,
            child: Text('SPREAD', textAlign: TextAlign.right, style: style)),
      ],
    );
  }

  Widget _quoteRow(PairQuote q) {
    final dotColor = q.spread > 0 ? kSuccess : kTextMuted;
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration:
                    BoxDecoration(color: dotColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  q.symbol,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: kTextPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            q.bid.toStringAsFixed(q.digits),
            textAlign: TextAlign.right,
            style: const TextStyle(
                color: kTextPrimary, fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            q.ask.toStringAsFixed(q.digits),
            textAlign: TextAlign.right,
            style: const TextStyle(
                color: kTextPrimary, fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            q.spread.toStringAsFixed(q.digits),
            textAlign: TextAlign.right,
            style: const TextStyle(
                color: kGold, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _divider() {
    return Container(
      height: 24,
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 24),
      color: Colors.white.withValues(alpha: 0.06),
    );
  }

  Widget _priceItem(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(
                color: kTextSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0)),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: valueColor,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }

  Widget _buildAnalyticsSummary(BotProvider bp) {
    final expanded = _analyticsExpanded;
    final p = expanded ? bp.performance : (bp.dayPerformance ?? bp.performance);
    final net = p?.netPnl ?? 0.0;
    final netColor = net >= 0 ? kSuccess : kDanger;
    final netSign = net >= 0 ? '+' : '';
    final curve = expanded
        ? (bp.yearlyCurve.isNotEmpty ? bp.yearlyCurve : bp.equityCurve)
        : <EquityPoint>[];
    return GestureDetector(
      onTap:
          hapt(() => setState(() => _analyticsExpanded = !_analyticsExpanded)),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kDarkCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          expanded ? 'Lifetime Net P&L' : 'Today Net P&L (24h)',
                          style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text(
                        p == null
                            ? '--'
                            : '$netSign\$${net.toStringAsFixed(2)}',
                        style: TextStyle(
                            color: p == null ? kTextPrimary : netColor,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: hapt(() => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const AnalyticsScreen()))),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: kGold.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: kGold.withValues(alpha: 0.18))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(expanded ? 'Collapse' : 'Details',
                          style: const TextStyle(
                              color: kGold,
                              fontSize: 11,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 4),
                      Icon(
                          expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.arrow_forward_rounded,
                          color: kGold,
                          size: 13),
                    ]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _miniStat(
                    'Win rate',
                    p != null ? '${p.winRate.toStringAsFixed(0)}%' : '--',
                    kSuccess),
                _miniStat(
                    'Profit factor',
                    p != null ? p.profitFactor.toStringAsFixed(2) : '--',
                    kGold),
                _miniStat(
                    'Trades', p != null ? '${p.totalTrades}' : '--', kInfo),
              ],
            ),
            if (expanded && curve.length >= 2) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                    height: 120,
                    child: IgnorePointer(child: EquityChart(data: curve))),
              ),
            ] else if (!expanded) ...[
              const SizedBox(height: 10),
              Text('Tap to expand lifetime analytics',
                  style: TextStyle(color: kTextMuted, fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  color: kTextSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 15, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildWithdrawNotice() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, color: Colors.amber, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'For optimal performance, avoid withdrawing from your broker account until the next subscription cycle.',
                style: TextStyle(
                    color: Colors.amber.shade200, fontSize: 12, height: 1.3),
              ),
            ),
            GestureDetector(
              onTap:
                  hapt(() => setState(() => _dismissedWithdrawNotice = true)),
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.close_rounded,
                    color: Colors.amber.shade400, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubscriptionBanner(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: hapt(() {
          _dismissedSubscriptionNotice = true;
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Your free instance has been exhausted. Subscribe to continue using the service.',
                  style: TextStyle(
                      color: Colors.orange.shade200, fontSize: 12, height: 1.3),
                ),
              ),
              GestureDetector(
                onTap: hapt(
                    () => setState(() => _dismissedSubscriptionNotice = true)),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.close_rounded,
                      color: Colors.orange.shade400, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDemoNotice() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, color: Colors.blue, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Demo account connection is always free. Live accounts have a monthly quota with subscription.',
                style: TextStyle(
                    color: Colors.blue.shade200, fontSize: 12, height: 1.3),
              ),
            ),
            GestureDetector(
              onTap: hapt(() => _dismissDemoNotice()),
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.close_rounded,
                    color: Colors.blue.shade400, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _stateColor(String state) {
    switch (state) {
      case 'IN_TRADE':
        return Colors.green;
      case 'AWAITING_SIGNAL':
        return Colors.amber;
      case 'IDLE':
        return Colors.grey;
      case 'STOPPED':
        return Colors.red;
      case 'MARKET_CLOSED':
        return Colors.blue;
      case 'ENTERING':
        return Colors.cyan;
      case 'WAITING_FOR_FUNDS':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}
