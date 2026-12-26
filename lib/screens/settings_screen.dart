import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/device_provider.dart';
import '../providers/bot_provider.dart';
import '../widgets/status_indicator.dart';
import '../widgets/fade_in_scale.dart';
import '../widgets/ui/haptic.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  final _apiKeyCtrl = TextEditingController();
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isDemo = true;
  bool _switchingMode = false;
  bool _isEditing = false;
  bool _saving = false;
  String? _saveProgress;
  bool _checkedAccounts = false;
  bool _loadingAccounts = false;
  bool _restoring = false;
  bool _checkingRestore = false;
  bool _canRestoreEmail = false;
  String _lastRestoreCheckEmail = '';
  int _lastRestoreEpoch = -1;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _pulseAnim = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bp = context.watch<BotProvider>();
    if (_lastRestoreEpoch == -1 || _lastRestoreEpoch != bp.restoreEpoch) {
      _lastRestoreEpoch = bp.restoreEpoch;
      _lastRestoreCheckEmail = '';
      _loadSavedAccounts();
      _refreshRestoreAvailability();
    } else {
      _refreshRestoreAvailability();
    }
  }

  Future<void> _refreshRestoreAvailability() async {
    final email =
        context.read<DeviceProvider>().tradingEmail?.trim().toLowerCase() ?? '';
    if (email.isEmpty) {
      if (_canRestoreEmail || _checkingRestore) {
        setState(() {
          _canRestoreEmail = false;
          _checkingRestore = false;
          _lastRestoreCheckEmail = '';
        });
      }
      return;
    }
    if (_checkingRestore || _lastRestoreCheckEmail == email) return;
    _lastRestoreCheckEmail = email;
    setState(() => _checkingRestore = true);
    try {
      final exists = await context.read<BotProvider>().accountExists(email);
      if (!mounted) return;
      final current =
          context.read<DeviceProvider>().tradingEmail?.trim().toLowerCase() ??
              '';
      if (current != email) return;
      setState(() {
        _canRestoreEmail = exists;
        _checkingRestore = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _canRestoreEmail = false;
          _checkingRestore = false;
        });
      }
    }
  }

  Future<void> _loadSavedAccounts({bool force = false}) async {
    if (_loadingAccounts) return;
    _loadingAccounts = true;
    final bp = context.read<BotProvider>();
    try {
      final accts = await bp.getAccounts(force: force);
      if (!mounted) return;
      final currentEmail =
          context.read<DeviceProvider>().tradingEmail?.trim().toLowerCase() ??
              '';
      final preferredId = currentEmail.isNotEmpty
          ? currentEmail
          : (_savedIdentifier ?? '').trim().toLowerCase();
      Map<String, dynamic>? acct;
      if (accts.isNotEmpty) {
        if (preferredId.isNotEmpty) {
          for (final a in accts) {
            final id = (a['identifier'] ?? '').toString().trim().toLowerCase();
            if (id == preferredId) {
              acct = a;
              break;
            }
          }
        }
        acct ??= accts.first;
      }
      if (acct != null) {
        _savedApiKey = acct['api_key'] as String?;
        _savedIdentifier = acct['identifier'] as String?;
        _hasSavedCredentials = true;
        _isDemo = acct['demo'] == true;
      } else {
        _hasSavedCredentials = false;
        _savedApiKey = null;
        _savedIdentifier = null;
        _isDemo = true;
        _isEditing = false;
      }
      _checkedAccounts = true;
      setState(() {});
    } catch (e) {
      debugPrint('_loadSavedAccounts failed: $e');
      _checkedAccounts = true;
    } finally {
      _loadingAccounts = false;
    }
  }

  Future<void> _restoreExisting() async {
    if (_restoring) return;
    final email =
        context.read<DeviceProvider>().tradingEmail?.trim().toLowerCase() ?? '';
    if (email.isEmpty) {
      _snack('Enter your account email to continue.');
      return;
    }
    final bp = context.read<BotProvider>();
    setState(() => _restoring = true);
    try {
      bp.resetRestoreForEmail(email);
      final restored = await bp.restoreAccountByEmail(email);
      if (!mounted) return;
      if (restored) {
        await _loadSavedAccounts(force: true);
        if (!mounted) return;
        final msg = bp.restoreError;
        _snack((msg == null || msg.isEmpty) ? 'Account restored.' : msg);
      } else {
        _snack(bp.restoreError ?? BotProvider.restoreInvalidCredentialsMessage);
      }
    } catch (_) {
      if (mounted) {
        _snack(context.read<BotProvider>().restoreError ??
            BotProvider.restoreInvalidCredentialsMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _restoring = false);
      }
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _apiKeyCtrl.dispose();
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  String? _savedApiKey;
  String? _savedIdentifier;
  bool _hasSavedCredentials = false;

  Future<void> _save() async {
    if (_saving) return;
    if (context.read<BotProvider>().botRunning) {
      _snack(
          'Stop the bot and close all positions before editing account credentials.');
      return;
    }
    final device = context.read<DeviceProvider>();
    final apiKey = _apiKeyCtrl.text.trim();
    final identifier =
        (device.tradingEmail ?? _savedIdentifier ?? _identifierCtrl.text)
            .trim()
            .toLowerCase();
    final password = _passwordCtrl.text.trim();
    if (apiKey.isEmpty || identifier.isEmpty || password.isEmpty) {
      _snack(identifier.isEmpty
          ? 'Account email missing. Please restart and enter your email first.'
          : 'API key and password are required');
      return;
    }

    if (!_hasSavedCredentials) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded,
                  color: Colors.amberAccent, size: 22),
              const SizedBox(width: 10),
              const Text('Permanent Link',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          content: const Text(
            'This email will be permanently linked to this device. '
            'To transfer it to another device, you must revoke your Capital.com API key '
            'and change your password first.\n\n'
            'Do you want to continue?',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Continue',
                  style: TextStyle(
                      color: Color(0xFFD4AF37), fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final bp = context.read<BotProvider>();
    setState(() {
      _saving = true;
      _saveProgress = 'Validating credentials...';
    });
    final error = await bp.addAccount(apiKey, identifier, password, _isDemo);
    if (mounted) {
      setState(() {
        _saving = false;
        _saveProgress = null;
      });
    }
    if (error == null && mounted) {
      final device = context.read<DeviceProvider>();
      _savedApiKey = apiKey;
      _savedIdentifier =
          (device.tradingEmail ?? identifier).trim().toLowerCase();
      _hasSavedCredentials = true;
      _isEditing = false;
      _apiKeyCtrl.clear();
      _identifierCtrl.clear();
      _passwordCtrl.clear();
      _snack(bp.accountNotice ?? 'Account saved');
      setState(() {});
    } else if (mounted) {
      _snack(error ??
          'Failed to save account. Check your credentials and try again.');
    }
  }

  void _startEditing() {
    _apiKeyCtrl.text =
        (_savedApiKey?.contains('*') ?? false) ? '' : (_savedApiKey ?? '');
    _identifierCtrl.text = _savedIdentifier ?? '';
    setState(() => _isEditing = true);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.watch<BotProvider>();
    final device = context.watch<DeviceProvider>();

    if (bp.highlightCredentials) {
      _pulseCtrl.repeat(reverse: true);
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          bp.clearHighlight();
          _pulseCtrl.stop();
          _pulseCtrl.reset();
        }
      });
    }

    return RefreshIndicator(
      onRefresh: () async {
        final bp = context.read<BotProvider>();
        await bp.refresh();
        _checkedAccounts = false;
        await _loadSavedAccounts(force: true);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FadeInScale(
            child: _buildSection('Device', [
              _infoTile('Device ID', device.deviceDisplayId),
            ]),
          ),
          const SizedBox(height: 16),
          FadeInScale(
            child: _buildCredentialsSection(bp, device),
          ),
          const SizedBox(height: 16),
          FadeInScale(
            child: _buildSection('Subscription', [
              if (bp.trialActive)
                _infoTile('Trial Active', '${bp.daysRemaining} day(s) left')
              else if (bp.subscription['subscribed'] == true)
                _infoTile('Subscribed', 'Active')
              else
                _infoTile('Status', 'Not started'),
              _infoTile('Monthly Profit',
                  '\$${bp.currentMonthProfit.toStringAsFixed(2)}'),
              _infoTile(
                  '15% Fee Due', '\$${bp.currentMonthFee.toStringAsFixed(2)}'),
              if (bp.unpaidFees > 0)
                _infoTile('Unpaid Fees (Total)',
                    '\$${bp.unpaidFees.toStringAsFixed(2)}',
                    valueColor: Colors.amberAccent),
              if (bp.dueAmount > 0)
                _infoTile('Due Amount', '\$${bp.dueAmount.toStringAsFixed(2)}',
                    valueColor: Colors.redAccent),
            ]),
          ),
          const SizedBox(height: 16),
          FadeInScale(
            child: _buildEmailSection(bp),
          ),
          const SizedBox(height: 16),
          FadeInScale(
            child: _buildFooter(),
          ),
        ],
      ),
    );
  }

  Widget _buildCredentialsSection(BotProvider bp, DeviceProvider device) {
    final hasSaved = _hasSavedCredentials;

    return AnimatedBuilder(
      animation: _pulseAnim,
      builder: (context, child) {
        final pulse = _pulseCtrl.isAnimating ? _pulseAnim.value : 0.0;
        final glow = kGold.withValues(alpha: (1.0 - pulse) * 0.4);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              if (_pulseCtrl.isAnimating)
                BoxShadow(
                    color: glow,
                    blurRadius: 12 + pulse * 8,
                    spreadRadius: pulse * 2),
            ],
          ),
          child: child,
        );
      },
      child: _buildSection('Capital.com Credentials', [
        _apiHelpTile(),
        const SizedBox(height: 8),
        if ((device.loading ||
                _loadingAccounts ||
                (!hasSaved && !_checkedAccounts)) &&
            !_isEditing) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: kGold)),
                const SizedBox(width: 10),
                Text('Loading account...',
                    style: TextStyle(color: kTextSecondary, fontSize: 13)),
              ],
            ),
          ),
        ] else if (hasSaved && !_isEditing) ...[
          _readOnlyField('API Key', _masked(_savedApiKey ?? '')),
          const SizedBox(height: 8),
          _readOnlyField(
              'Account', device.tradingEmail ?? _savedIdentifier ?? '--'),
          const SizedBox(height: 8),
          _readOnlyField('Password', 'â€¢â€¢â€¢â€¢â€¢â€¢â€¢â€¢'),
          const SizedBox(height: 12),
          Row(
            children: [
              _statusBadge(Icons.check_circle_rounded, 'Saved', Colors.green),
              const Spacer(),
              TextButton.icon(
                onPressed: bp.botRunning
                    ? () => _snack(
                        'Stop the bot and close all positions before editing credentials.')
                    : hapt(_startEditing),
                icon: Icon(Icons.edit_rounded,
                    size: 14, color: bp.botRunning ? kTextSecondary : kGold),
                label: Text('Edit',
                    style: TextStyle(
                        color: bp.botRunning ? kTextSecondary : kGold,
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ),
            ],
          ),
        ] else ...[
          if (bp.restoreError != null && bp.restoreError!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
              ),
              child: Text(
                bp.restoreError!,
                style: const TextStyle(
                    color: Colors.redAccent, fontSize: 12, height: 1.3),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (device.hasTradingEmail && _canRestoreEmail) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kGold.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: kGold.withValues(alpha: 0.25)),
              ),
              child: Text(
                'A saved account was found for ${device.tradingEmail}. Restore it or enter new credentials below.',
                style: TextStyle(color: kGold, fontSize: 12, height: 1.3),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _restoring ? null : hapt(_restoreExisting),
                icon: _restoring
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: kGold),
                      )
                    : const Icon(Icons.restore, size: 15, color: kGold),
                label: Text(
                  _restoring ? 'Restoring...' : 'Restore Saved Account',
                  style: const TextStyle(
                      color: kGold, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: kGold.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ] else if (device.hasTradingEmail && _checkingRestore) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: kGold)),
                  const SizedBox(width: 8),
                  Text('Checking saved account...',
                      style: TextStyle(color: kTextSecondary, fontSize: 12)),
                ],
              ),
            ),
          ],
          _field('API Key', _apiKeyCtrl),
          const SizedBox(height: 8),
          if (device.hasTradingEmail)
            _readOnlyField('Account', device.tradingEmail!)
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: kDanger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: kDanger.withValues(alpha: 0.2)),
              ),
              child: const Text(
                'Account email not found. Please restart the app and enter your email on the welcome screen.',
                style: TextStyle(color: kDanger, fontSize: 12, height: 1.3),
              ),
            ),
          const SizedBox(height: 8),
          _field('API Key Password', _passwordCtrl,
              obscure: true,
              hint:
                  'Custom password set during API key generation (NOT account login)'),
          const SizedBox(height: 6),
          if (device.hasTradingEmail)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Enter your API key and password to connect your account.',
                style:
                    TextStyle(color: kTextSecondary, fontSize: 11, height: 1.3),
              ),
            ),
          const SizedBox(height: 6),
          _demoToggle(),
          if (_isEditing) ...[
            const SizedBox(height: 8),
            Text(
              'Enter a new API key or password to update your saved credentials.',
              style:
                  TextStyle(color: kTextSecondary, fontSize: 11, height: 1.3),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : hapt(_save),
              style: ElevatedButton.styleFrom(
                backgroundColor: kGold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: _saving
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _saveProgress ?? 'Saving...',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    )
                  : Text(
                      _isEditing ? 'Save Changes' : 'Save Credentials',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _buildEmailSection(BotProvider bp) {
    final prefs = bp.emailPrefs;
    final tiles = <Widget>[
      _switchTile(
        icon: Icons.notifications_rounded,
        title: 'Push notifications',
        subtitle: 'Trade alerts, bot status and daily recaps',
        value: prefs.allowPush,
        onChanged: (v) => _saveEmailPrefs(bp,
            allowPush: v,
            allowEmail: prefs.allowEmail,
            allowMarketing: prefs.allowMarketing),
      ),
    ];
    if (prefs.configured) {
      tiles.addAll([
        const SizedBox(height: 4),
        _switchTile(
          icon: Icons.mark_email_read_rounded,
          title: 'Email updates',
          subtitle: 'Billing, receipts, PnL recaps and product news',
          value: prefs.allowEmail,
          onChanged: (v) => _saveEmailPrefs(bp,
              allowPush: prefs.allowPush,
              allowEmail: v,
              allowMarketing: prefs.allowMarketing),
        ),
        const SizedBox(height: 4),
        _switchTile(
          icon: Icons.local_offer_rounded,
          title: 'Occasional offers',
          subtitle: 'Special promotions, once in a while',
          value: prefs.allowMarketing,
          onChanged: (v) => _saveEmailPrefs(bp,
              allowPush: prefs.allowPush,
              allowEmail: prefs.allowEmail,
              allowMarketing: v),
        ),
        const SizedBox(height: 12),
        _infoTile('Delivered to', prefs.email ?? '--'),
      ]);
    }
    return _buildSection('Notifications & Email', tiles);
  }

  Future<void> _saveEmailPrefs(
    BotProvider bp, {
    required bool allowPush,
    required bool allowEmail,
    required bool allowMarketing,
  }) async {
    bp.updateEmailPrefsLocal(
      allowEmail: allowEmail,
      allowPush: allowPush,
      allowMarketing: allowMarketing,
    );
    final ok = await bp.updateEmailPrefs(
      allowEmail: allowEmail,
      allowPush: allowPush,
      allowMarketing: allowMarketing,
    );
    if (!ok && mounted) _snack('Failed to save notification preferences');
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: value ? kGold : kTextMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(subtitle,
                    style: const TextStyle(
                        color: kTextSecondary, fontSize: 12, height: 1.3)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: kGold.withValues(alpha: 0.35),
            activeThumbColor: kGold,
          ),
        ],
      ),
    );
  }

  Widget _readOnlyField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: kTextSecondary, fontSize: 13)),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: kDarkBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: kDarkBorder),
          ),
          child: Text(value,
              style: const TextStyle(color: Colors.white54, fontSize: 14)),
        ),
      ],
    );
  }

  Widget _statusBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  String _masked(String value) {
    if (value.length <= 6) return 'â€¢â€¢â€¢â€¢â€¢â€¢';
    return '${value.substring(0, 3)}â€¢â€¢â€¢â€¢${value.substring(value.length - 3)}';
  }

  Widget _buildSection(String title, List<Widget> children) {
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
          Text(title,
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: -0.2)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kDarkBorder.withValues(alpha: 0.3)),
      ),
      child: const Column(
        children: [
          StatusIndicator(active: true, label: 'Ready', size: 14),
          SizedBox(height: 12),
          Text('Quantorafx v2.0.0',
              style: TextStyle(color: kTextSecondary, fontSize: 13)),
          Text('Multi-User | Capital.com',
              style: TextStyle(color: kTextSecondary, fontSize: 11)),
          SizedBox(height: 8),
          Text('Developer: Agni Kai',
              style: TextStyle(color: kTextSecondary, fontSize: 11)),
          Text('Company: Fire Star LTD',
              style: TextStyle(color: kTextSecondary, fontSize: 11)),
        ],
      ),
    );
  }

  Future<void> _switchMode(bool isDemo) async {
    if (isDemo == _isDemo || _switchingMode) return;
    if (_hasSavedCredentials) {
      setState(() => _switchingMode = true);
      final bp = context.read<BotProvider>();
      final error = await bp.switchMode(
        isDemo,
        identifier: _savedIdentifier ?? _identifierCtrl.text,
      );
      if (!mounted) return;
      setState(() => _switchingMode = false);
      if (error == null) {
        _apiKeyCtrl.clear();
        _identifierCtrl.clear();
        _passwordCtrl.clear();
        await _loadSavedAccounts(force: true);
        if (!mounted) return;
        _isDemo = isDemo;
        setState(() {});
        _snack(isDemo
            ? 'Demo account active. Fresh demo data loaded.'
            : 'Live account active. Fresh live data loaded.');
      } else {
        try {
          final accts =
              await context.read<BotProvider>().getAccounts(force: true);
          final preferredId = (_savedIdentifier ?? '').trim().toLowerCase();
          Map<String, dynamic>? acct;
          for (final a in accts) {
            final id = (a['identifier'] ?? '').toString().trim().toLowerCase();
            if (id == preferredId) {
              acct = a;
              break;
            }
          }
          if (mounted) {
            _isDemo =
                (acct ?? (accts.isNotEmpty ? accts.first : null))?['demo'] ==
                    true;
          }
        } catch (_) {}
        if (mounted) _snack(error);
      }
      return;
    }
    setState(() {
      _isDemo = isDemo;
      _apiKeyCtrl.clear();
      _identifierCtrl.clear();
      _passwordCtrl.clear();
    });
    _snack(isDemo
        ? 'Input your demo credentials only'
        : 'Input your live credentials only');
  }

  Widget _demoToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Account Type',
              style: TextStyle(color: kTextSecondary, fontSize: 14)),
          Container(
            decoration: BoxDecoration(
              color: kDarkBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: kDarkBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: hapt(() => _switchMode(true)),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _isDemo ? kGold : Colors.transparent,
                      borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(7)),
                    ),
                    child: Text(
                      'Demo',
                      style: TextStyle(
                        color: _isDemo ? Colors.black : kTextSecondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: hapt(() => _switchMode(false)),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: !_isDemo ? kGold : Colors.transparent,
                      borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(7)),
                    ),
                    child: Text(
                      'Live',
                      style: TextStyle(
                        color: !_isDemo ? Colors.black : kTextSecondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl,
      {bool obscure = false, TextInputType? keyboardType, String? hint}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: kTextSecondary, fontSize: 13)),
        const SizedBox(height: 4),
        TextField(
          controller: ctrl,
          obscureText: obscure,
          keyboardType: keyboardType,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            filled: true,
            fillColor: kDarkBg,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: kDarkBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: kDarkBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: kGold),
            ),
          ),
        ),
      ],
    );
  }

  void _showApiHelp() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.help_outline_rounded, color: kGold, size: 22),
            const SizedBox(width: 10),
            const Text('Get Your API Key',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _helpStep('1', 'Open Capital.com in Chrome.'),
            const SizedBox(height: 10),
            _helpStep('2', 'Log in to your account.'),
            const SizedBox(height: 10),
            _helpStep('3', 'Go to Settings â†’ API integrations.'),
            const SizedBox(height: 10),
            _helpStep('4', 'Tap Generate API key.'),
            const SizedBox(height: 10),
            _helpStep('5', 'Enable 2FA if asked.'),
            const SizedBox(height: 10),
            _helpStep('6', 'Copy and save the key right away.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: hapt(() => Navigator.of(ctx).pop()),
            child: const Text('Got it',
                style: TextStyle(color: kGold, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _helpStep(String num, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: kGold.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(num,
              style: const TextStyle(
                  color: kGold, fontSize: 11, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 13, height: 1.3)),
        ),
      ],
    );
  }

  Widget _apiHelpTile() {
    return GestureDetector(
      onTap: hapt(_showApiHelp),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: kGold.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kGold.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(Icons.help_outline_rounded, color: kGold, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'How to get your API key',
                style: TextStyle(
                    color: kGold, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: kGold.withValues(alpha: 0.6), size: 18),
          ],
        ),
      ),
    );
  }

  Widget _infoTile(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: kTextSecondary, fontSize: 14)),
          Text(value,
              style: TextStyle(
                  color: valueColor ?? Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
