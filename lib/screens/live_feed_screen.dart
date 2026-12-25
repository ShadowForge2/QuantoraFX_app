import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bot_provider.dart';
import '../models/trade.dart';
import '../widgets/trade_tile.dart';
import '../theme.dart';

class LiveFeedScreen extends StatefulWidget {
  const LiveFeedScreen({super.key});

  @override
  State<LiveFeedScreen> createState() => _LiveFeedScreenState();
}

class _LiveFeedScreenState extends State<LiveFeedScreen> {
  final ScrollController _scrollCtrl = ScrollController();
  int _batchSize = 20;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    if (_scrollCtrl.position.pixels <
        _scrollCtrl.position.maxScrollExtent - 180) {
      return;
    }
    final bp = context.read<BotProvider>();
    final visible = _visibleTrades(bp);
    if (_batchSize < visible.length) {
      setState(() => _batchSize += 20);
      return;
    }
    if (!bp.hasMoreTrades || bp.loadingOlderTrades || _loadingMore) return;
    _loadMore(bp);
  }

  Future<void> _loadMore(BotProvider bp) async {
    setState(() => _loadingMore = true);
    try {
      await bp.loadOlderTrades();
      if (mounted) setState(() => _batchSize += 20);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  List<Trade> _visibleTrades(BotProvider bp) {
    final cutoff = DateTime.now().subtract(const Duration(hours: 24));
    return bp.recentTrades.where((t) {
      if (t.isOpen) return true;
      final ref = t.exitTime ?? t.entryTime;
      return !ref.isBefore(cutoff);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BotProvider>(
      builder: (context, bp, _) {
        if (bp.loading || !bp.dataLoaded) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 28,
                  height: 28,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: kGold),
                ),
                const SizedBox(height: 12),
                const Text('Loading trades...',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ],
            ),
          );
        }

        final visible = _visibleTrades(bp);
        if (visible.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => bp.refresh(),
            child: ListView(
              children: [
                SizedBox(height: MediaQuery.of(context).size.height * 0.2),
                Icon(Icons.inbox, size: 64, color: Colors.grey[700]),
                const SizedBox(height: 16),
                Center(
                    child: Text('No trades in the last 24 hrs',
                        style:
                            TextStyle(color: Colors.grey[500], fontSize: 18))),
              ],
            ),
          );
        }

        final shown = visible.take(_batchSize).toList();
        final busy = _loadingMore || bp.loadingOlderTrades;
        return RefreshIndicator(
          onRefresh: () async => bp.refresh(),
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            itemCount: shown.length + 1,
            itemBuilder: (_, i) {
              if (i == shown.length) {
                if (busy) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: kGold),
                      ),
                    ),
                  );
                }
                if (_batchSize < visible.length) {
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: GestureDetector(
                        onTap: () => setState(() => _batchSize += 20),
                        child: const Text('LOAD MORE',
                            style: TextStyle(
                                color: kGold,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  );
                }
                if (bp.hasMoreTrades) {
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Center(
                      child: GestureDetector(
                        onTap: () => _loadMore(bp),
                        child: const Text('LOAD OLDER TRADES',
                            style: TextStyle(
                                color: kGold,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  );
                }
                return const SizedBox(height: 8);
              }
              return TradeTile(trade: shown[i]);
            },
          ),
        );
      },
    );
  }
}
