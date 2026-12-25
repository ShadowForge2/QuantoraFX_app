import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bot_provider.dart';
import '../providers/device_provider.dart';
import '../widgets/status_indicator.dart';
import '../widgets/fade_in_scale.dart';
import '../widgets/ui/haptic.dart';
import '../theme.dart';
import 'subscription_screen.dart';

class ControlsScreen extends StatefulWidget {
  const ControlsScreen({super.key});

  @override
  State<ControlsScreen> createState() => _ControlsScreenState();
}

class _ControlsScreenState extends State<ControlsScreen> {
  bool _isStarting = false;
  bool _autoSessions = true;
  bool? _draftAsiaSession;
  bool? _draftLondonSession;
  bool? _draftNewYorkSession;

  @override
  Widget build(BuildContext context) {
    return Consumer<BotProvider>(
      builder: (context, bp, _) {
        final s = bp.state;
        return RefreshIndicator(
          onRefresh: () async => bp.refresh(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FadeInScale(
                child: _buildBotControlCard(context, s, bp),
              ),
              const SizedBox(height: 16),
              FadeInScale(
                delay: const Duration(milliseconds: 100),
                child: _buildConfigCard(bp),
              ),
              const SizedBox(height: 16),
              FadeInScale(
                delay: const Duration(milliseconds: 200),
                child: _buildSessionsCard(bp),
              ),
              const SizedBox(height: 16),
              FadeInScale(
                delay: const Duration(milliseconds: 300),
                child: _buildDangerZone(context, bp),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _startBot(BuildContext context, BotProvider bp) async {
    if (_isStarting) return;
    setState(() => _isStarting = true);
    final ok = await bp.startBot();
    if (mounted) setState(() => _isStarting = false);
    if (!ok && context.mounted) {
      if (bp.subscriptionBlocked) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                const Text('Please subscribe to continue using the service'),
            backgroundColor: Colors.orange.shade700,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'SUBSCRIBE',
              textColor: Colors.white,
              onPressed: hapt(() => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const SubscriptionScreen()),
                  )),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(bp.connectionError ??
                'No account configured. Please add credentials first.'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'SETTINGS',
              textColor: Colors.white,
              onPressed: hapt(() => bp.requestCredentialsSetup()),
            ),
          ),
        );
      }
    }
  }

  Widget _buildBotControlCard(BuildContext context, s, BotProvider bp) {
    final isRunning = bp.botRunning || (s != null && s.status == 'running');
    final isConnecting = bp.connecting;
    final progressText = bp.startProgress;
    final connectionError = bp.connectionError;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isRunning
              ? [Colors.green.withValues(alpha: 0.08), kDarkCard]
              : [Colors.red.withValues(alpha: 0.08), kDarkCard],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kDarkBorder.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              StatusIndicator(
                active: isRunning || isConnecting,
                label: isConnecting
                    ? 'Connecting...'
                    : isRunning
                        ? 'Running'
                        : 'Stopped',
                size: 14,
              ),
              const Spacer(),
              if (s != null && !isConnecting)
                Text(s.state.replaceAll('_', ' '),
                    style: const TextStyle(color: kTextSecondary)),
              if (isConnecting && progressText != null)
                Text(progressText,
                    style: const TextStyle(color: kGold, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 20),
          if (connectionError != null && !isRunning) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: Colors.redAccent, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      connectionError,
                      style: const TextStyle(
                          color: Colors.redAccent, fontSize: 12, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!isRunning)
                ElevatedButton.icon(
                  onPressed: (_isStarting || isConnecting)
                      ? null
                      : hapt(() => _startBot(context, bp)),
                  icon: (_isStarting || isConnecting)
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.play_arrow),
                  label: Text(isConnecting
                      ? 'Connecting...'
                      : _isStarting
                          ? 'Starting...'
                          : 'Start Bot'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        Colors.green.withValues(alpha: 0.4),
                    disabledForegroundColor: Colors.white60,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: hapt(() => _confirmStopBot(context, bp)),
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop Bot'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConfigCard(BotProvider bp) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kDarkBorder.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Risk Protection',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: -0.2)),
          const SizedBox(height: 12),
          _riskRow('Risk per trade', 'Fixed by strategy'),
          _riskRow('Stop loss', 'Automatic'),
          _riskRow('Take profit', 'Automatic'),
          _riskRow('Max open positions', '1 at a time'),
          _riskRow('Pre-trade check',
              'Bot validates risk thresholds before every trade'),
          const SizedBox(height: 10),
          Text(
            'These safeguards are managed by the bot to protect your account.',
            style: TextStyle(color: kTextSecondary, fontSize: 11, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _riskRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(color: kTextSecondary, fontSize: 13))),
          const SizedBox(width: 12),
          Flexible(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  Widget _buildSessionsCard(BotProvider bp) {
    final cfg = bp.config;
    final asia = _draftAsiaSession ?? cfg.asiaSession;
    final london = _draftLondonSession ?? cfg.londonSession;
    final ny = _draftNewYorkSession ?? cfg.newYorkSession;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kDarkBorder.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Trading Sessions',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: -0.2)),
          const SizedBox(height: 12),
          _sessionToggle(
            'Auto',
            '',
            _autoSessions,
            (v) {
              setState(() {
                _autoSessions = v;
                if (v) {
                  _draftAsiaSession = false;
                  _draftLondonSession = false;
                  _draftNewYorkSession = false;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text(
                          'The bot auto-selects the best time for you'),
                      backgroundColor: kGold,
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 3),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  );
                }
              });
            },
          ),
          const SizedBox(height: 8),
          Opacity(
            opacity: _autoSessions ? 0.35 : 1.0,
            child: IgnorePointer(
              ignoring: _autoSessions,
              child: Column(
                children: [
                  _sessionToggle(
                    'Asia (00:00-08:00 UTC)',
                    '',
                    asia,
                    (v) => setState(() => _draftAsiaSession = v),
                  ),
                  _sessionToggle(
                    'London (07:00-16:00 UTC)',
                    '',
                    london,
                    (v) => setState(() => _draftLondonSession = v),
                  ),
                  _sessionToggle(
                    'New York (12:00-21:00 UTC)',
                    '',
                    ny,
                    (v) => setState(() => _draftNewYorkSession = v),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sessionToggle(
      String label, String subtitle, bool value, Function(bool) onChanged) {
    return SwitchListTile(
      title: Text(label,
          style: const TextStyle(color: Colors.white70, fontSize: 13)),
      subtitle: subtitle.isNotEmpty
          ? Text(subtitle,
              style: const TextStyle(color: kTextMuted, fontSize: 11))
          : null,
      value: value,
      onChanged: onChanged,
      activeTrackColor: kGold,
      contentPadding: EdgeInsets.zero,
      dense: true,
    );
  }

  Future<void> _confirmStopBot(BuildContext context, BotProvider bp) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.stop_circle_outlined, color: Colors.redAccent, size: 22),
            SizedBox(width: 10),
            Text('Stop Bot',
                style: TextStyle(color: Colors.redAccent, fontSize: 16)),
          ],
        ),
        content: const Text(
          'Are you sure you want to stop the bot?',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop(false)),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop(true)),
            child: const Text('Stop',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final error = await bp.stopBot();
      if (error != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error, style: const TextStyle(color: Colors.white)),
            backgroundColor: const Color(0xFF2A2A2A),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Future<void> _confirmCloseAll(BuildContext context, BotProvider bp) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: Colors.redAccent, size: 22),
            SizedBox(width: 10),
            Text('Close All Positions',
                style: TextStyle(color: Colors.redAccent, fontSize: 16)),
          ],
        ),
        content: const Text(
          'This will close ALL open positions â€” both profitable and losing.\n\n'
          'This action cannot be undone.',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop(false)),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop(true)),
            child: const Text('Close All',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await bp.closeAllPositions();
    }
  }

  Future<void> _confirmDisconnect(BuildContext context, BotProvider bp) async {
    final device = context.read<DeviceProvider>();
    String identifier = (device.tradingEmail ?? '').trim().toLowerCase();
    if (identifier.isEmpty) {
      try {
        final accounts = await bp.getAccounts();
        if (accounts.isNotEmpty) {
          identifier = (accounts.first['identifier'] as String? ?? '')
              .trim()
              .toLowerCase();
        }
      } catch (_) {}
    }
    if (!context.mounted) return;
    // Always allow local sign-out so user can return to welcome/login.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.link_off, color: Colors.redAccent, size: 22),
            SizedBox(width: 10),
            Text('Disconnect Account',
                style: TextStyle(color: Colors.redAccent, fontSize: 16)),
          ],
        ),
        content: const Text(
          'This signs you out on this device only.\n\n'
          'Your account, bot, and trading history stay safe. '
          'You can sign in again with the same email to continue where you left off.',
          style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop(false)),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop(true)),
            child: const Text('Disconnect',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    await bp.removeAccount(identifier);
    await device.clearTradingEmail();
    bp.resetRestoreForEmail(identifier);
    messenger.showSnackBar(
      const SnackBar(content: Text('Disconnected on this device.')),
    );
  }

  Widget _buildDangerZone(BuildContext context, BotProvider bp) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Danger Zone',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: hapt(() => _confirmCloseAll(context, bp)),
              icon: const Icon(Icons.close),
              label: const Text('Close All Positions'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: hapt(() => _confirmDisconnect(context, bp)),
              icon: const Icon(Icons.link_off),
              label: const Text('Disconnect Account'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
