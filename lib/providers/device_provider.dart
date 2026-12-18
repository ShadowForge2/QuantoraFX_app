import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/security_service.dart';
import '../utils/app_constants.dart';

class DeviceProvider extends ChangeNotifier {
  String? _deviceId;
  bool _loading = true;
  bool _firstLaunch = true;
  DateTime? _credentialsSavedAt;
  DateTime? _lastWelcomeAt;
  bool _botStartedOnce = false;
  bool _accountTied = false;
  bool _accountDetached = false;
  bool _tutorialSeen = false;
  String? _tradingEmail;

  static const _launchCountKey = 'launch_count';
  static const _tutorialSeenKey = 'tutorial_seen';
  static const _lastWelcomeKey = 'last_welcome_at';
  static const _accountDetachedKey = 'account_detached';

  String? get deviceId => _deviceId;
  String get deviceDisplayId {
    final id = (_deviceId ?? '').trim();
    if (id.isEmpty) return '--';
    final m = RegExp(r'^QFX\d{6}$').firstMatch(id);
    if (m != null) return id;
    // Backward-compat: present legacy fp_/uuid ids as stable QFX######.
    final n = _fnv1a(id) % 1000000;
    return 'QFX${n.toString().padLeft(6, '0')}';
  }
  bool get loading => _loading;
  bool get firstLaunch => _firstLaunch;
  String? get tradingEmail => _tradingEmail;
  bool get hasTradingEmail => (_tradingEmail ?? '').trim().isNotEmpty;

  bool get shouldShowWelcome {
    // Keep welcome/sign-in persistent until an email is added, or after local sign-out.
    if (!hasTradingEmail) return true;
    if (_accountDetached) return true;
    if (_lastWelcomeAt == null) return true;
    return DateTime.now().difference(_lastWelcomeAt!) >=
        const Duration(hours: 24);
  }

  DateTime? get credentialsSavedAt => _credentialsSavedAt;
  bool get botStartedOnce => _botStartedOnce;
  bool get accountTied => _accountTied;
  bool get accountDetached => _accountDetached;
  bool get tutorialSeen => _tutorialSeen;

  Duration? get cooldownRemaining {
    if (_accountTied) return null;
    if (_credentialsSavedAt == null) return Duration.zero;
    final elapsed = DateTime.now().difference(_credentialsSavedAt!);
    const cooldown = Duration(hours: 24);
    if (elapsed >= cooldown) return Duration.zero;
    return cooldown - elapsed;
  }

  bool get canEditCredentials =>
      !_accountTied &&
      (_credentialsSavedAt == null ||
          DateTime.now().difference(_credentialsSavedAt!) >=
              const Duration(hours: 24));

  DeviceProvider() {
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final sec = SecurityService.instance;
    try {
      final cached = await sec.getTradingEmail().timeout(const Duration(seconds: 3));
      if ((cached ?? '').trim().isNotEmpty) {
        _tradingEmail = cached!.trim().toLowerCase();
        // Show the connected state immediately while the full init runs.
        if (_loading) {
          _loading = false;
          notifyListeners();
        }
      }
    } catch (_) {}
    await init(silent: true);
  }

  Future<void> init({bool silent = false}) async {
    if (!silent) {
      _loading = true;
      notifyListeners();
    }
    try {
      await _loadState().timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('DeviceProvider init failed: $e');
    } finally {
      _deviceId ??= _generateFingerprint();
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadState() async {
    final sec = SecurityService.instance;
    final prefs = await SharedPreferences.getInstance();

    _deviceId = await sec.getDeviceId();
    if (_deviceId == null) {
      _deviceId = _generateFingerprint();
      await sec.setDeviceId(_deviceId!);
    }

    _firstLaunch = (prefs.getInt(_launchCountKey) ?? 0) == 0;
    await prefs.setInt(
        _launchCountKey, (prefs.getInt(_launchCountKey) ?? 0) + 1);

    final savedTs = await sec.getCredsSavedAt();
    if (savedTs != null) {
      _credentialsSavedAt = DateTime.tryParse(savedTs);
    }

    final lastWelcome = prefs.getString(_lastWelcomeKey);
    if (lastWelcome != null) {
      _lastWelcomeAt = DateTime.tryParse(lastWelcome);
    }

    final botStarted = await sec.getBotStarted();
    _botStartedOnce = botStarted == 'true';

    final accountTied = await sec.getAccountTied();
    _accountTied = accountTied == 'true';
    _accountDetached = prefs.getBool(_accountDetachedKey) ?? false;

    _tutorialSeen = prefs.getBool(_tutorialSeenKey) ?? false;

    _tradingEmail = await sec.getTradingEmail();
  }

  Future<void> saveCredentialsTimestamp() async {
    _credentialsSavedAt = DateTime.now();
    await SecurityService.instance
        .setCredsSavedAt(_credentialsSavedAt!.toIso8601String());
    notifyListeners();
  }

  Future<void> markBotStarted() async {
    _botStartedOnce = true;
    final sec = SecurityService.instance;
    await sec.setBotStarted('true');
    if (_credentialsSavedAt != null && !_accountTied) {
      _accountTied = true;
      await sec.setAccountTied('true');
    }
    notifyListeners();
  }

  Future<void> markTutorialSeen() async {
    _tutorialSeen = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tutorialSeenKey, true);
    notifyListeners();
  }

  Future<void> markWelcomeShown() async {
    _lastWelcomeAt = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastWelcomeKey, _lastWelcomeAt!.toIso8601String());
  }

  Future<String?> saveTradingEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalized);
    if (!ok) return 'Enter a valid email address.';
    final previous = (_tradingEmail ?? '').trim().toLowerCase();
    final switched = previous.isNotEmpty && previous != normalized;
    _tradingEmail = normalized;
    await SecurityService.instance.setTradingEmail(normalized);
    // Explicit sign-in action: allow account restore/load.
    _accountDetached = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_accountDetachedKey, false);
    if (switched) {
      // New email on same device: clear previous account-local markers.
      _credentialsSavedAt = null;
      _botStartedOnce = false;
      _accountTied = false;
      await SecurityService.instance.setCredsSavedAt('');
      await SecurityService.instance.setBotStarted('false');
      await SecurityService.instance.setAccountTied('false');
    }
    // Email was added/confirmed: start the 24h welcome cadence from now.
    _lastWelcomeAt = DateTime.now();
    await prefs.setString(_lastWelcomeKey, _lastWelcomeAt!.toIso8601String());
    notifyListeners();
    return null;
  }

  Future<void> clearTradingEmail() async {
    // Disconnect/logout on this device only: clear local email/credentials state.
    // Account data and bot state remain on backend and can be restored by email.
    _loading = false;
    await SecurityService.instance.setCredsSavedAt('');
    await SecurityService.instance.setBotStarted('false');
    await SecurityService.instance.setAccountTied('false');
    await SecurityService.instance.setTradingEmail('');
    _credentialsSavedAt = null;
    _botStartedOnce = false;
    _accountTied = false;
    _accountDetached = true;
    _tradingEmail = null;
    _lastWelcomeAt = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_accountDetachedKey, true);
    await prefs.remove(_lastWelcomeKey);
    notifyListeners();
  }

  Map<String, String> get headers => {
        'X-Device-Id': _deviceId ?? '',
        'Content-Type': 'application/json',
        'X-App-Key': AppConstants.appApiKey,
      };

  String _generateFingerprint() {
    final seed = DateTime.now().microsecondsSinceEpoch.toString() +
        (DateTime.now().timeZoneOffset.inMinutes.toString());
    final n = _fnv1a(seed) % 1000000;
    return 'QFX${n.toString().padLeft(6, '0')}';
  }

  int _fnv1a(String input) {
    final bytes = utf8.encode(input);
    int hash = 0x811C9DC5;
    const prime = 0x01000193;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * prime) & 0xFFFFFFFF;
    }
    return hash;
  }
}



