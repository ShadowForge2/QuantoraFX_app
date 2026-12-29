import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../models/bot_state.dart';
import '../models/trade.dart';
import '../models/performance.dart';
import '../models/config.dart';
import '../models/notification_item.dart';
import '../models/email_prefs.dart';
import '../widgets/terminal_log.dart';
import '../services/notification_service.dart';
import 'device_provider.dart';

class BotProvider extends ChangeNotifier {
  final DeviceProvider _device;
  final http.Client _client = http.Client();
  Timer? _timer;

  bool _initialized = false;
  bool _backendReady = false;
  bool _dataLoaded = false;

  BotState? _state;
  List<Trade> _recentTrades = [];
  Performance? _performance;
  Performance? _dayPerformance;
  final Map<String, Performance> _periodPerformance = {};
  final Map<String, List<EquityPoint>> _periodCurves = {};
  BotConfig _config = BotConfig();
  List<EquityPoint> _equityCurve = [];
  List<EquityPoint> _yearlyCurve = [];
  List<EquityPoint> _monthlyCurve = [];
  final List<LogEntry> _logs = [];
  bool _loading = true;
  bool _botRunning = false;
  Map<String, dynamic> _subscription = {};

  String? _activeUrl;
  Future<bool>? _resolveInFlight;
  DateTime? _lastHealthCheck;
  DateTime? _lastSuccessfulResponseAt;
  bool _serverUnreachableLogged = false;
  final Set<String> _failedUrls = <String>{};
  int? _navigateToTab;
  bool _highlightCredentials = false;
  bool _subscriptionBlocked = false;
  bool _navigateToSubscription = false;
  bool? _accountDemo;

  bool _connecting = false;
  bool _serverUnreachable = false;
  String? _connectionError;
  String? _accountNotice;
  String? _startProgress;
  Timer? _connectionStatusTimer;

  List<NotificationItem> _notifications = [];
  int _unreadCount = 0;
  final Set<String> _seenNotificationIds = {};
  RealtimeChannel? _realtimeChannel;

  EmailPrefs _emailPrefs = const EmailPrefs();
  bool _emailPermissionPending = false;

  String? _lastRestoreEmail;
  String? _restoredEmail;
  String? _restoreError;
  bool _restoreSucceededThisSession = false;
  int _restoreEpoch = 0;
  Future<bool>? _restoreInFlight;

  Future<void>? _fetchAllInFlight;
  bool _initialDataLoadedThisSession = false;
  bool _loadingOlderTrades = false;
  bool _hasMoreTrades = true;

  List<Map<String, dynamic>>? _accountsCache;
  bool _accountsCacheValid = false;
  Future<List<Map<String, dynamic>>>? _accountsInFlight;

  static const _configKey = 'saved_bot_config';
  static const _cachePrefix = 'bp_cache_';

  static const _botConnectionErrorMessage =
      'Bot connection issue. Check your credentials and try again.';
  static const _accountSaveErrorMessage =
      'Account could not be saved. Please try again.';
  static const _botStopErrorMessage =
      'Bot could not be stopped. Please try again.';
  static const _closePositionsErrorMessage =
      'Positions could not be closed. Please try again.';
  static const invalidCredentialsMessage =
      'Invalid credentials. Update your API key and password.';
  static const restoreInvalidCredentialsMessage =
      'Account restore failed: invalid credentials. Consider changing your API key.';

  static List<String> _baseUrls = [
    'https://quantorafx-scalping-machine.onrender.com',
    'https://gold-scalper-22xr.onrender.com',
  ];

  BotProvider(this._device);

  String get baseUrl => _activeUrl ?? _baseUrls.first;
  bool get backendReady => _backendReady;
  bool get serverUnreachable => _serverUnreachable;
  Future<bool> refreshServerAvailability() => _resolveUrl(force: true);
  int? get navigateToTab => _navigateToTab;
  bool get highlightCredentials => _highlightCredentials;

  BotState? get state => _state;
  List<Trade> get recentTrades => _recentTrades;
  Performance? get performance => _performance;
  Performance? get dayPerformance => _dayPerformance;
  Performance? get todayPerformance => _periodPerformance['today'];
  List<EquityPoint> equityCurveForPeriod(String period) =>
      _periodCurves[period] ?? _equityCurve;
  bool get loadingOlderTrades => _loadingOlderTrades;
  bool get hasMoreTrades => _hasMoreTrades;
  Performance? periodPerformance(String period) {
    if (period == 'all') return _performance;
    return _periodPerformance[period] ??
        (period == '24h' ? _dayPerformance : null);
  }

  BotConfig get config => _config;
  List<EquityPoint> get equityCurve => _equityCurve;
  List<EquityPoint> get yearlyCurve => _yearlyCurve;
  List<EquityPoint> get monthlyCurve => _monthlyCurve;
  List<LogEntry> get logs => _logs;
  bool get loading => _loading;
  bool get dataLoaded => _dataLoaded;
  int get restoreEpoch => _restoreEpoch;
  bool get botRunning => _botRunning;
  Map<String, dynamic> get subscription => _subscription;
  bool get canTrade => _subscription['can_trade'] == true;
  bool get isDemo => _subscription['demo'] == true;
  bool get trialActive => _subscription['trial_active'] == true;
  int get daysRemaining => _subscription['days_remaining'] ?? 0;
  double get dueAmount => (_subscription['due_amount'] ?? 0).toDouble();
  double get unpaidFees => (_subscription['unpaid_fees'] ?? 0).toDouble();
  double get currentMonthProfit =>
      (_subscription['current_month_profit'] ?? 0).toDouble();
  double get currentMonthFee =>
      (_subscription['current_month_fee'] ?? 0).toDouble();
  List<Map<String, dynamic>> get monthlyPeriods =>
      List<Map<String, dynamic>>.from(_subscription['monthly_periods'] ?? []);
  bool get hasNoAccounts =>
      _subscription['error'] != null || _subscription['is_new'] == true;
  bool get subscriptionKnown =>
      _subscription.isNotEmpty &&
      (_subscription.containsKey('can_trade') ||
          _subscription.containsKey('demo'));
  bool get subscriptionBlocked => _subscriptionBlocked;
  bool get navigateToSubscription => _navigateToSubscription;
  List<NotificationItem> get notifications => _notifications;
  int get unreadCount => _unreadCount;
  EmailPrefs get emailPrefs => _emailPrefs;
  bool get emailPermissionPending => _emailPermissionPending;
  bool get connecting => _connecting;
  String? get connectionError => _connectionError;
  String? get accountNotice => _accountNotice;
  String? get restoreError => _restoreError;
  String? get startProgress => _startProgress;

  String _failureMessage(String fallback) => fallback;

  String _friendlyError(Object error, String fallback, {String? authFallback}) {
    final text = error.toString().toLowerCase();
    if (text.contains('invalid credential') ||
        text.contains('authentication failed') ||
        text.contains('auth failed') ||
        text.contains('auth_dropped') ||
        text.contains('unauthorized') ||
        text.contains('api key') ||
        text.contains('password') ||
        text.contains('401')) {
      return authFallback ?? invalidCredentialsMessage;
    }
    final raw = error.toString();
    final m = RegExp(r'(\{.*\})').firstMatch(raw);
    if (m != null) {
      try {
        final decoded = jsonDecode(m.group(1)!);
        if (decoded is Map && decoded['error'] != null) {
          final msg = decoded['error'].toString().trim();
          if (msg.isNotEmpty) return msg;
        }
      } catch (_) {}
    }
    if (text.contains('could not verify capital.com credentials') ||
        text.contains('credential validation timed out') ||
        text.contains('capital.com did not respond in time') ||
        text.contains('capital.com could not validate')) {
      return 'Could not verify Capital.com credentials. Please try again.';
    }
    if (text.contains('credentials verified, but account could not be saved')) {
      return 'Credentials verified, but account could not be saved right now. Please try again.';
    }
    if (text.contains('bot connection')) return _botConnectionErrorMessage;
    return fallback;
  }

  Future<bool> _resolveUrl({bool force = false}) {
    final inFlight = _resolveInFlight;
    if (inFlight != null) {
      if (!force) return inFlight;
      return inFlight.then((_) => _resolveUrlNow());
    }
    final recentSuccess = _lastSuccessfulResponseAt;
    if (!force &&
        _backendReady &&
        _activeUrl != null &&
        recentSuccess != null &&
        DateTime.now().difference(recentSuccess) <
            const Duration(seconds: 30)) {
      return Future.value(true);
    }
    final lastCheck = _lastHealthCheck;
    if (!force &&
        _backendReady &&
        lastCheck != null &&
        DateTime.now().difference(lastCheck) < const Duration(seconds: 15)) {
      return Future.value(true);
    }
    final future = _resolveUrlNow();
    _resolveInFlight = future;
    return future.whenComplete(() {
      if (identical(_resolveInFlight, future)) _resolveInFlight = null;
    });
  }

  Future<bool> _resolveUrlNow() async {
    final urls = List<String>.from(_baseUrls);
    final results = await Future.wait(urls.map(_probeUrl));
    final healthy = <String>[];
    final unhealthy = <String>[];
    for (var i = 0; i < urls.length; i++) {
      (results[i] ? healthy : unhealthy).add(urls[i]);
    }
    _baseUrls = [...healthy, ...unhealthy];
    _failedUrls
      ..clear()
      ..addAll(unhealthy);
    _lastHealthCheck = DateTime.now();
    if (healthy.isEmpty) {
      _markAllUrlsUnreachable();
      return false;
    }
    _activeUrl = healthy.first;
    _markUrlHealthy(healthy.first, notify: false);
    debugPrint(
        '_resolveUrl: reachable=${healthy.join(', ')} using ${healthy.first}');
    return true;
  }

  Future<bool> _probeUrl(String url) async {
    for (final path in const ['/', '/api/config', '/health']) {
      try {
        final r =
            await _client.get(Uri.parse('$url$path')).timeout(_probeTimeout);
        if (r.statusCode == 200) return true;
      } catch (e) {
        debugPrint('_probeUrl failed: $url$path -> $e');
      }
    }
    return false;
  }

  List<String> _candidateUrls() {
    final urls = <String>[];
    final active = _activeUrl;
    if (active != null) urls.add(active);
    for (final url in _baseUrls) {
      if (!urls.contains(url)) urls.add(url);
    }
    return urls;
  }

  bool _retryableStatus(int status) =>
      status == 408 || status == 429 || status >= 500;

  void _deprioritizeUrl(String url) {
    _failedUrls.add(url);
    if (_activeUrl == url) _activeUrl = null;
    final ordered = <String>[];
    for (final candidate in _baseUrls) {
      if (!_failedUrls.contains(candidate)) ordered.add(candidate);
    }
    for (final candidate in _baseUrls) {
      if (_failedUrls.contains(candidate)) ordered.add(candidate);
    }
    _baseUrls = ordered;
    if (_activeUrl == null) {
      for (final candidate in _baseUrls) {
        if (!_failedUrls.contains(candidate)) {
          _activeUrl = candidate;
          break;
        }
      }
    }
  }

  void _markUrlHealthy(String url, {bool notify = true}) {
    _failedUrls.remove(url);
    final wasUnreachable = !_backendReady || _serverUnreachable;
    if (_activeUrl != url) {
      _baseUrls.remove(url);
      _baseUrls.insert(0, url);
      _activeUrl = url;
    }
    _backendReady = true;
    _serverUnreachable = false;
    _serverUnreachableLogged = false;
    _logs.removeWhere(
        (entry) => entry.message == 'Connection problem. Please try again.');
    if (notify && wasUnreachable) notifyListeners();
  }

  void _markAllUrlsUnreachable() {
    final changed = _backendReady || !_serverUnreachableLogged;
    _activeUrl = null;
    _backendReady = false;
    _serverUnreachable = true;
    _serverUnreachableLogged = true;
    if (changed) notifyListeners();
  }

  Map<String, String> get _getHeaders => _device.headers;

  static const _timeout = Duration(seconds: 20);
  static const _probeTimeout = Duration(seconds: 30);
  static const _longTimeout = Duration(seconds: 40);

  Map<String, dynamic> _decodeMap(String body) {
    try {
      return Map<String, dynamic>.from(jsonDecode(body));
    } catch (_) {
      return {'error': body};
    }
  }

  Future<http.Response> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = _timeout,
  }) async {
    final urls = _candidateUrls();
    Object? lastError;
    for (final url in urls) {
      try {
        final uri = Uri.parse('$url$path');
        late Future<http.Response> pending;
        if (method == 'GET') {
          pending = _client.get(uri, headers: _getHeaders);
        } else if (method == 'DELETE') {
          pending = _client.delete(uri, headers: _device.headers);
        } else {
          pending = _client.post(
            uri,
            headers: _device.headers,
            body: jsonEncode(body ?? <String, dynamic>{}),
          );
        }
        final r = await pending.timeout(timeout);
        if (_retryableStatus(r.statusCode)) {
          lastError = Exception('$method $path: ${r.statusCode}');
          _deprioritizeUrl(url);
          debugPrint(
              '_request $method $path via $url returned ${r.statusCode}');
          continue;
        }
        _lastSuccessfulResponseAt = DateTime.now();
        _markUrlHealthy(url);
        return r;
      } catch (e) {
        lastError = e;
        _deprioritizeUrl(url);
        debugPrint('_request $method $path via $url failed: $e');
      }
    }
    await _resolveUrl(force: true);
    throw lastError ?? Exception('Connection failed. Please try again.');
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final r = await _request('GET', path);
    if (r.statusCode == 200) return jsonDecode(r.body);
    throw Exception('GET $path: ${r.statusCode}');
  }

  Future<Map<String, dynamic>> _post(
      String path, Map<String, dynamic> body) async {
    final r = await _request('POST', path, body: body);
    final data = _decodeMap(r.body);
    if (r.statusCode == 200) return data;
    throw Exception('POST $path: ${data['error'] ?? r.body}');
  }

  Future<Map<String, dynamic>> _delete(String path) async {
    final r = await _request('DELETE', path);
    final data = _decodeMap(r.body);
    if (r.statusCode == 200) return data;
    throw Exception('DELETE $path: ${data['error'] ?? r.body}');
  }

  Future<Map<String, dynamic>> _postLong(
      String path, Map<String, dynamic> body) async {
    final r = await _request('POST', path, body: body, timeout: _longTimeout);
    final data = _decodeMap(r.body);
    if (r.statusCode == 200) return data;
    throw Exception('POST $path: ${data['error'] ?? r.body}');
  }

  Future<Map<String, dynamic>> _fetchConnectionStatus() async {
    try {
      return await _get('/api/device/bot/connection-status');
    } catch (e) {
      debugPrint('_fetchConnectionStatus failed: $e');
      return {
        'connected': false,
        'connecting': false,
        'error': null,
        'broker': null
      };
    }
  }

  void _startConnectionPolling(
      {required Duration interval, int maxPolls = 30}) {
    _connectionStatusTimer?.cancel();
    int polls = 0;
    _connectionStatusTimer = Timer.periodic(interval, (timer) {
      polls++;
      if (polls > maxPolls) {
        timer.cancel();
        return;
      }
      _pollConnectionStatus();
    });
  }

  Future<void> _pollConnectionStatus() async {
    try {
      final status = await _fetchConnectionStatus();
      final connected = status['connected'] == true;
      final error = status['error'] as String?;
      if (connected) {
        _connecting = false;
        _connectionError = null;
        _connectionStatusTimer?.cancel();
        addLog('Connected to Capital.com', level: 'TRADE');
        notifyListeners();
      } else if (error != null) {
        _connecting = false;
        final message = _failureMessage(_botConnectionErrorMessage);
        _connectionError = message;
        _connectionStatusTimer?.cancel();
        addLog(message, level: 'ERROR');
        notifyListeners();
      }
    } catch (e) {
      debugPrint('_pollConnectionStatus error: $e');
    }
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await _loadCache();
    if (_state != null) {
      _loading = false;
      _dataLoaded = true;
      notifyListeners();
    }

    final reachFuture = _resolveUrl();
    final configFuture = _loadConfig();

    // Only call the heavy /accounts/restore endpoint when this device has no
    // linked account for the stored email. A normal relaunch just reads state.
    final email = (_device.tradingEmail ?? '').trim().toLowerCase();
    Future<void> prepFuture = Future.value();
    if (email.isNotEmpty && !_device.accountDetached) {
      prepFuture = () async {
        final accounts = await getAccounts();
        final linked = accounts.any((a) =>
            (a['identifier'] ?? '').toString().trim().toLowerCase() == email);
        if (linked) {
          _markAccountReady(email);
        } else {
          await restoreAccountByEmail(email);
        }
      }();
    }

    await Future.wait([reachFuture, configFuture, prepFuture]);

    _fetchAll().whenComplete(() {
      _subscribeRealtimeNotifications();
      if (!kIsWeb) _initFirebaseMessaging();
      _loading = false;
      notifyListeners();

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        _tickLive().catchError((e) {
          debugPrint('_tickLive unhandled: $e');
        });
      });
    });
  }

  void _initFirebaseMessaging() async {
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
          alert: true, badge: true, sound: true);
      debugPrint('FCM permission: ${settings.authorizationStatus}');

      final token = await messaging.getToken();
      if (token != null) {
        debugPrint('FCM token: ${token.substring(0, 20)}...');
        _registerFcmToken(token);
      }
      messaging.onTokenRefresh.listen(_registerFcmToken);

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final data = message.data;
        final title =
            message.notification?.title ?? data['title'] ?? 'Notification';
        final body = message.notification?.body ?? data['message'] ?? '';
        if (!kIsWeb) {
          try {
            NotificationService.instance.showNotification(
              id: NotificationService.nextId,
              title: title,
              body: body,
              payload: data['notification_id'] ?? '',
            );
          } catch (_) {}
        }
      });
    } catch (e) {
      debugPrint('FCM init failed: $e');
    }
  }

  Future<void> _registerFcmToken(String token) async {
    try {
      await _post('/api/device/fcm-token', {'fcm_token': token});
    } catch (e) {
      debugPrint('FCM token register failed: $e');
    }
  }

  Future<void> refresh() async {
    await _resolveUrl(force: true);
    await _fetchAll(force: true);
  }

  void _subscribeRealtimeNotifications({int attempt = 0}) {
    _realtimeChannel?.unsubscribe();
    try {
      final client = Supabase.instance.client;
      _realtimeChannel = client
          .channel('notifications-${_device.deviceId}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'device_id',
              value: _device.deviceId ?? '',
            ),
            callback: (payload) {
              final n = NotificationItem.fromJson(
                  Map<String, dynamic>.from(payload.newRecord));
              if (_seenNotificationIds.contains(n.id)) return;
              _seenNotificationIds.add(n.id);
              _notifications.insert(0, n);
              _unreadCount++;
              if (n.type == 'trade_open' ||
                  n.type == 'trade_close' ||
                  n.type == 'news_alert') {
                if (!kIsWeb) {
                  try {
                    NotificationService.instance.showNotification(
                      id: NotificationService.nextId,
                      title: n.title,
                      body: n.message,
                      payload: n.id,
                    );
                  } catch (_) {}
                }
              }
              notifyListeners();
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint(
          '_subscribeRealtimeNotifications failed (attempt $attempt): $e');
      if (attempt < 6) {
        Future.delayed(Duration(seconds: 1 + attempt), () {
          if (_initialized) {
            _subscribeRealtimeNotifications(attempt: attempt + 1);
          }
        });
      }
    }
  }

  Future<void> _fetchAll({bool force = false}) {
    if (!force && _initialDataLoadedThisSession && _dataLoaded) {
      return Future.value();
    }
    if (!force) {
      final inFlight = _fetchAllInFlight;
      if (inFlight != null) return inFlight;
    }
    final future = _fetchAllNow();
    if (!force) {
      _fetchAllInFlight = future;
    }
    return future.whenComplete(() {
      if (!force) _fetchAllInFlight = null;
    });
  }

  Future<void> _fetchAllNow() async {
    final accountsFuture = getAccounts();
    await _fetchState();
    _syncOpenTradesToRecent();
    _loading = false;
    _dataLoaded = true;
    _initialDataLoadedThisSession = true;
    _cacheState();
    notifyListeners();

    await Future.wait([
      accountsFuture,
      _fetchSubscription(),
      _fetchPerformance(),
      _fetchPerformance(period: '24h'),
      _fetchPerformance(period: 'today'),
      _fetchPeriodCurve('today'),
      _fetchEquityCurvePeriod('all', (raw, points) {
        _lastEquityRaw = raw;
        _equityCurve = points;
      }),
      _fetchEmailPrefs(),
      _fetchTrades(incremental: false),
    ]);
    _syncOpenTradesToRecent();
    _cacheState();
    notifyListeners();
    _ackDeviceSync();

    await Future.wait([
      _fetchLogs(),
      _fetchNotifications(),
      _fetchConfig(),
      _fetchEquityCurvePeriod('yearly', (raw, points) {
        _lastYearlyRaw = raw;
        _yearlyCurve = points;
      }),
      _fetchEquityCurvePeriod('monthly', (raw, points) {
        _lastMonthlyRaw = raw;
        _monthlyCurve = points;
      }),
    ]);
    _cacheState();
    notifyListeners();
    _ackDeviceSync();
  }

  Future<void> _ackDeviceSync() async {
    try {
      await _post('/api/device/sync/ack', {});
    } catch (_) {}
  }

  Future<void> _fetchEmailPrefs() async {
    try {
      _emailPrefs = EmailPrefs.fromJson(await _get('/api/device/email/status'));
    } catch (e) {
      debugPrint('_fetchEmailPrefs failed: $e');
    }
  }

  void updateEmailPrefsLocal({
    required bool allowEmail,
    required bool allowPush,
    bool allowMarketing = false,
  }) {
    _emailPrefs = EmailPrefs(
      configured: _emailPrefs.configured,
      email: _emailPrefs.email,
      allowEmail: allowEmail,
      allowPush: allowPush,
      allowMarketing: allowMarketing,
      isNew: false,
    );
    notifyListeners();
  }

  Future<bool> updateEmailPrefs({
    required bool allowEmail,
    required bool allowPush,
    bool allowMarketing = false,
    bool sendWelcome = false,
  }) async {
    try {
      final res = await _post('/api/device/email/prefs', {
        'allow_email': allowEmail,
        'allow_push': allowPush,
        'allow_marketing': allowMarketing,
        'send_welcome': sendWelcome,
      });
      _emailPrefs = EmailPrefs(
        configured: _emailPrefs.configured,
        email: _emailPrefs.email ?? res['email'] as String?,
        allowEmail: allowEmail,
        allowPush: allowPush,
        allowMarketing: allowMarketing,
        isNew: false,
      );
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('updateEmailPrefs failed: $e');
      return false;
    }
  }

  Future<bool> _fetchState() async {
    try {
      final stateData = await _get('/api/device/bot/state');
      _lastStateRaw = stateData;
      _state = BotState.fromApiResponse(stateData);
      _botRunning = stateData['running'] == true;
      return _syncOpenTradesToRecent();
    } catch (e) {
      debugPrint('_fetchState failed: $e');
      _state ??= _defaultState();
      return false;
    }
  }

  BotState _defaultState() {
    return BotState(
      status: 'stopped',
      state: 'IDLE',
      connected: false,
      broker: 'Capital.com',
      symbol: '--',
      balance: 0,
      dailyPnl: 0,
      bid: 0,
      ask: 0,
      bias: 'NEUTRAL',
      biasStrength: 0,
      openPositions: 0,
      timestamp: DateTime.now(),
    );
  }

  Future<void> _fetchLogs() async {
    try {
      final logData = await _get('/api/device/bot/logs');
      final cutoff = DateTime.now().subtract(const Duration(hours: 24));
      final backendLogs = (logData['logs'] as List)
          .map((l) => LogEntry.fromJson(Map<String, dynamic>.from(l as Map)))
          .where((entry) {
        final parsed = parseUtcTime(entry.time);
        return parsed == null || !parsed.isBefore(cutoff);
      }).toList();
      if (backendLogs.isNotEmpty) {
        final existing = _logs.map((e) => '${e.time}|${e.message}').toSet();
        for (final entry in backendLogs) {
          final key = '${entry.time}|${entry.message}';
          if (!existing.contains(key)) {
            _logs.add(entry);
            existing.add(key);
          }
        }
        _logs.removeWhere((e) {
          final parsed = parseUtcTime(e.time);
          return parsed != null && parsed.isBefore(cutoff);
        });
        _logs.sort((a, b) => (parseUtcTime(a.time) ?? DateTime.now())
            .compareTo(parseUtcTime(b.time) ?? DateTime.now()));
        if (_logs.length > 200) _logs.removeRange(0, _logs.length - 200);
      }
    } catch (e) {
      debugPrint('_fetchLogs failed: $e');
    }
  }

  Future<void> _fetchSubscription() async {
    try {
      _subscription = await _get('/api/device/subscription');
      // If account is demo, never keep stale trial-blocking state.
      if (isDemo) {
        _subscription = {
          ..._subscription,
          'demo': true,
          'can_trade': true,
          'trial_active': false,
          'unpaid_fees': 0.0,
          'current_month_fee': 0.0,
          'due_amount': 0.0,
        };
        _subscriptionBlocked = false;
      }
    } catch (e) {
      debugPrint('_fetchSubscription failed: $e');
    }
  }

  Future<void> _fetchConfig() async {
    try {
      final cfgData = await _get('/api/device/bot/config');
      _config = BotConfig.fromJson(cfgData);
    } catch (e) {
      debugPrint('_fetchConfig failed: $e');
    }
  }

  Future<void> _fetchPerformance({String period = 'all'}) async {
    try {
      final suffix = period == 'all' ? '' : '?period=$period';
      final perfData = await _get('/api/device/bot/performance$suffix');
      final parsed = Performance.fromJson(perfData);
      if (period == 'all') {
        _lastPerfRaw = perfData;
        _performance = parsed;
      } else {
        _periodPerformance[period] = parsed;
        if (period == '24h') _dayPerformance = parsed;
      }
    } catch (e) {
      debugPrint('_fetchPerformance $period failed: $e');
    }
  }

  Future<Performance?> fetchPeriodPerformance(String period) async {
    await Future.wait([
      _fetchPerformance(period: period),
      _fetchPeriodCurve(period),
    ]);
    notifyListeners();
    return periodPerformance(period);
  }

  final Map<String, Map<String, dynamic>> _closedByTicket = {};
  final Map<String, Map<String, dynamic>> _openFromTradesByTicket = {};
  final Map<String, Map<String, dynamic>> _prevOpenSnapshot = {};
  final Map<String, Map<String, dynamic>> _bridgeOpenByTicket = {};
  Set<String> _lastKnownOpenTickets = <String>{};
  int _lastTradesVersion = -1;

  String? _nonEmptyStr(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty || s == 'null' ? null : s;
  }

  String _mapTicket(Map<String, dynamic> m) {
    final t = _nonEmptyStr(m['ticket']) ?? _nonEmptyStr(m['id']) ?? '';
    return t.length > 2 && t.substring(0, 2).toLowerCase() == 'p_'
        ? t.substring(2)
        : t;
  }

  String _rowKey(Map<String, dynamic> m) {
    final t = _mapTicket(m);
    return t.isNotEmpty ? 'T:$t' : 'NK:${m['entry_time']}:${m['pnl']}';
  }

  bool _isClosedMap(Map<String, dynamic> m) {
    return (_nonEmptyStr(m['exit_time']) ?? _nonEmptyStr(m['closed_at'])) != null;
  }

  int _mapSortMs(Map<String, dynamic> m) {
    final raw = _nonEmptyStr(m['exit_time']) ??
        _nonEmptyStr(m['closed_at']) ??
        _nonEmptyStr(m['entry_time']) ??
        _nonEmptyStr(m['opened_at']);
    return parseUtcTime(raw)?.millisecondsSinceEpoch ?? 0;
  }

  void _putClosed(
      Map<String, Map<String, dynamic>> target, Map<String, dynamic> m) {
    final copy = Map<String, dynamic>.from(m);
    copy['ticket'] = _mapTicket(m);
    final key = _rowKey(copy);
    final prev = target[key];
    if (prev == null ||
        prev['estimated'] == true ||
        copy['estimated'] != true) {
      target[key] = copy;
    }
  }

  bool _syncOpenTradesToRecent() {
    final s = _state;
    final score = (s?.biasStrength ?? 0) / 100.0;

    for (final raw in _lastTradesRaw) {
      if (raw is Map) {
        final m = Map<String, dynamic>.from(raw);
        if (_isClosedMap(m)) _putClosed(_closedByTicket, m);
      }
    }
    for (final raw in s?.closedTrades ?? const <Map<String, dynamic>>[]) {
      final m = Map<String, dynamic>.from(raw);
      if (_isClosedMap(m)) _putClosed(_closedByTicket, m);
    }

    final currentOpen = <String, Map<String, dynamic>>{};
    for (final p in s?.openTrades ?? const <OpenPosition>[]) {
      if (p.ticket.isEmpty) continue;
      final row = Map<String, dynamic>.from(p.toTradeJson(s!.balance, score));
      final prevOpen = _openFromTradesByTicket[_rowKey(row)];
      if (prevOpen != null) {
        final sc = prevOpen['score'];
        if (toDoubleSafe(sc) != 0) row['score'] = sc;
        if (p.openedAt == null) {
          final prevEntry = _nonEmptyStr(prevOpen['entry_time']);
          if (prevEntry != null) row['entry_time'] = prevEntry;
        }
      }
      currentOpen[_rowKey(row)] = row;
    }

    final nowOpenTickets = currentOpen.keys.toSet();
    final disappeared = _lastKnownOpenTickets.difference(nowOpenTickets);
    final version = s?.tradesVersion ?? 0;
    final versionChanged =
        _lastTradesVersion >= 0 && version != _lastTradesVersion;
    _lastTradesVersion = version;
    _lastKnownOpenTickets = nowOpenTickets;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final key in disappeared) {
      if (_closedByTicket.containsKey(key)) continue;
      final last = _prevOpenSnapshot[key] ?? _openFromTradesByTicket.remove(key);
      if (last != null) {
        _bridgeOpenByTicket[key] = {
          ...last,
          '_bridge_until': nowMs + 35000,
        };
      }
    }
    for (final key in currentOpen.keys) {
      _bridgeOpenByTicket.remove(key);
    }
    _bridgeOpenByTicket.removeWhere((key, row) {
      final until = toIntSafe(row['_bridge_until']);
      return until <= nowMs || _closedByTicket.containsKey(key);
    });
    _openFromTradesByTicket
        .removeWhere((key, _) => !currentOpen.containsKey(key));

    _prevOpenSnapshot
      ..clear()
      ..addAll(currentOpen);

    if (_closedByTicket.length > 1200) {
      final keys = _closedByTicket.keys.toList()
        ..sort((a, b) => _mapSortMs(_closedByTicket[b]!)
            .compareTo(_mapSortMs(_closedByTicket[a]!)));
      for (final k in keys.skip(1200)) {
        _closedByTicket.remove(k);
      }
    }

    final openValues = currentOpen.entries
        .where((e) => !_closedByTicket.containsKey(e.key))
        .map((e) => e.value);
    final bridgeValues = _bridgeOpenByTicket.entries
        .where((e) =>
            !currentOpen.containsKey(e.key) &&
            !_closedByTicket.containsKey(e.key))
        .map((e) => e.value);

    final merged = <Map<String, dynamic>>[
      ..._closedByTicket.values,
      ...bridgeValues,
      ...openValues,
    ];
    merged.sort((a, b) => _mapSortMs(b).compareTo(_mapSortMs(a)));
    final capped = merged.length > 1000 ? merged.sublist(0, 1000) : merged;
    _lastTradesRaw = capped.map((m) {
      return Map<String, dynamic>.from(m)..remove('_bridge_until');
    }).toList();
    _recentTrades = _lastTradesRaw.map((t) => Trade.fromJson(t)).toList();
    return disappeared.isNotEmpty || versionChanged;
  }

  Future<void> _fetchTrades({
    bool incremental = true,
    String? before,
    int limit = 200,
  }) async {
    try {
      final useDelta = incremental &&
          before == null &&
          _lastTradeCursor != null &&
          _lastTradeCursor!.isNotEmpty;
      final url = before != null
          ? '/api/device/bot/trades?before=${Uri.encodeComponent(before)}&limit=$limit'
          : useDelta
              ? '/api/device/bot/trades?since=${Uri.encodeComponent(_lastTradeCursor!)}'
              : '/api/device/bot/trades?limit=$limit';
      final tradeData = await _get(url);
      final tradesList = tradeData['trades'] as List? ?? [];
      for (final raw in tradesList) {
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        if (_isClosedMap(m)) {
          _putClosed(_closedByTicket, m);
        } else if (before == null) {
          _openFromTradesByTicket[_rowKey(m)] = m;
        }
      }
      if (before != null) {
        _hasMoreTrades = tradesList.length >= limit;
      } else {
        final cursor = tradeData['cursor']?.toString();
        if (cursor != null && cursor.isNotEmpty) _lastTradeCursor = cursor;
      }
      _syncOpenTradesToRecent();
    } catch (e) {
      debugPrint('_fetchTrades failed: $e');
    }
  }

  Future<void> loadOlderTrades() async {
    if (_loadingOlderTrades || !_hasMoreTrades) return;
    _loadingOlderTrades = true;
    notifyListeners();
    try {
      String? oldest;
      int? oldestMs;
      for (final raw in _lastTradesRaw) {
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        if (!_isClosedMap(m)) continue;
        final rawTs =
            _nonEmptyStr(m['exit_time']) ?? _nonEmptyStr(m['closed_at']);
        final dt = parseUtcTime(rawTs);
        if (dt == null || dt.millisecondsSinceEpoch <= 0) continue;
        if (oldest == null || dt.millisecondsSinceEpoch < (oldestMs ?? 0)) {
          oldest = dt.toUtc().toIso8601String();
          oldestMs = dt.millisecondsSinceEpoch;
        }
      }
      if (oldest == null) {
        _hasMoreTrades = false;
        return;
      }
      await _fetchTrades(before: oldest, limit: 50);
    } finally {
      _loadingOlderTrades = false;
      notifyListeners();
    }
  }

  Future<void> _fetchEquityCurve() async {
    await Future.wait([
      _fetchEquityCurvePeriod('all', (raw, points) {
        _lastEquityRaw = raw;
        _equityCurve = points;
      }),
      _fetchEquityCurvePeriod('yearly', (_, points) => _yearlyCurve = points),
      _fetchEquityCurvePeriod('monthly', (_, points) => _monthlyCurve = points),
    ]);
  }

  Future<void> _fetchEquityCurvePeriod(String period,
      void Function(List<dynamic> raw, List<EquityPoint> points) setter) async {
    try {
      final data = await _get('/api/device/bot/equity_curve?period=$period');
      final raw = data['points'] as List? ?? [];
      final points = raw.whereType<Map>().map((p) {
        final m = Map<String, dynamic>.from(p);
        return EquityPoint(
          time: parseUtcTime(m['time']?.toString()) ?? DateTime.now(),
          balance: toDoubleSafe(m['balance']),
        );
      }).toList();
      points.sort((a, b) => a.time.compareTo(b.time));
      setter(raw, points);
    } catch (e) {
      debugPrint('_fetchEquityCurve $period failed: $e');
    }
  }

  Future<void> _fetchPeriodCurve(String period) async {
    await _fetchEquityCurvePeriod(period, (raw, points) {
      if (period == 'all') {
        _lastEquityRaw = raw;
        _equityCurve = points;
      } else {
        _periodCurves[period] = points;
      }
    });
  }

  Future<void> _fetchNotifications() async {
    try {
      final data = await _get('/api/device/notifications');
      final list = (data['notifications'] as List? ?? []);
      final parsed = list.map((n) => NotificationItem.fromJson(n)).toList();
      final newIds = parsed.map((n) => n.id).toSet();
      for (final n in parsed) {
        if (!_seenNotificationIds.contains(n.id)) {
          _seenNotificationIds.add(n.id);
          if (!kIsWeb &&
              (n.type == 'trade_open' ||
                  n.type == 'trade_close' ||
                  n.type == 'news_alert')) {
            try {
              NotificationService.instance.showNotification(
                id: NotificationService.nextId,
                title: n.title,
                body: n.message,
                payload: n.id,
              );
            } catch (_) {}
          }
        }
      }
      _seenNotificationIds.retainAll(newIds);
      _notifications = parsed;
      _lastNotificationsRaw = List<dynamic>.from(list);
      _unreadCount = (data['unread_count'] ?? 0) as int;
      _cachedUnreadCount = _unreadCount;
    } catch (e) {
      debugPrint('_fetchNotifications failed: $e');
    }
  }

  Future<void> markNotificationsRead({String? id}) async {
    try {
      await _post('/api/device/notifications/mark-read', {
        if (id != null) 'id': id,
      });
      if (id != null) {
        final idx = _notifications.indexWhere((n) => n.id == id);
        if (idx >= 0) {
          final old = _notifications[idx];
          _notifications[idx] = NotificationItem(
            id: old.id,
            type: old.type,
            title: old.title,
            message: old.message,
            data: old.data,
            isRead: true,
            createdAt: old.createdAt,
          );
          if (_unreadCount > 0) _unreadCount--;
        }
      } else {
        _notifications = _notifications
            .map((n) => NotificationItem(
                  id: n.id,
                  type: n.type,
                  title: n.title,
                  message: n.message,
                  data: n.data,
                  isRead: true,
                  createdAt: n.createdAt,
                ))
            .toList();
        _unreadCount = 0;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('markNotificationsRead failed: $e');
    }
  }

  int _tickCount = 0;
  bool _tickInFlight = false;

  Future<void> _tickLive() async {
    if (_tickInFlight) return;
    _tickInFlight = true;
    try {
      _tickCount++;
      bool tradeActivity = false;
      try {
        tradeActivity = await _fetchState();
      } catch (e) {
        debugPrint('_tickLive state: $e');
      }

      final extraFutures = <Future<void>>[];
      if (_tickCount == 1 || _tickCount % 8 == 0) {
        extraFutures.add(_fetchSubscription().catchError((e) {
          debugPrint('_tickLive subscription: $e');
        }));
      }

      if (tradeActivity || _tickCount == 1 || _tickCount % 2 == 0) {
        extraFutures.add(_fetchTrades(incremental: true).catchError((e) {
          debugPrint('_tickLive trades: $e');
        }));
      } else if (_tickCount % 30 == 0) {
        extraFutures.add(_fetchTrades(incremental: false).catchError((e) {
          debugPrint('_tickLive full trades: $e');
        }));
      }

      if (tradeActivity || _tickCount == 1 || _tickCount % 5 == 0) {
        extraFutures.add(_fetchPerformance(period: 'today').catchError((e) {
          debugPrint('_tickLive today perf: $e');
        }));
        extraFutures.add(_fetchPeriodCurve('today').catchError((e) {
          debugPrint('_tickLive today curve: $e');
        }));
        extraFutures.add(_fetchPerformance(period: '24h').catchError((e) {
          debugPrint('_tickLive 24h perf: $e');
        }));
      }

      if (tradeActivity || _tickCount == 1 || _tickCount % 15 == 0) {
        extraFutures.add(_fetchPerformance().catchError((e) {
          debugPrint('_tickLive perf: $e');
        }));
        extraFutures.add(_fetchPeriodCurve('all').catchError((e) {
          debugPrint('_tickLive all curve: $e');
        }));
      }

      if (_tickCount == 1 || _tickCount % 12 == 0) {
        extraFutures.add(_fetchLogs().catchError((e) {
          debugPrint('_tickLive logs: $e');
        }));
        extraFutures.add(_fetchNotifications().catchError((e) {
          debugPrint('_tickLive notifications: $e');
        }));
      }

      if (_tickCount == 1 || _tickCount % 30 == 0) {
        extraFutures.add(_fetchEmailPrefs().catchError((e) {
          debugPrint('_tickLive email prefs: $e');
        }));
      }

      if (extraFutures.isNotEmpty) {
        await Future.wait(extraFutures);
      }
      if (tradeActivity) {
        _syncOpenTradesToRecent();
      }
      if (tradeActivity || _tickCount % 8 == 0) {
        _cacheState();
      }
      if (_tickCount == 1 || _tickCount % 12 == 0) {
        _ackDeviceSync();
      }

      // Only enforce when subscription is explicitly known as LIVE + not tradeable.
      // Never block demo or unknown state (prevents false "trial expired" on demo).
      final knownLiveBlocked = _accountDemo == false &&
          subscriptionKnown &&
          (_subscription['demo'] == false) &&
          (_subscription['can_trade'] == false);
      if (_botRunning && knownLiveBlocked && !_subscriptionBlocked) {
        _subscriptionBlocked = true;
        addLog('Your free trial has ended. Please subscribe to continue trading.',
            level: 'WARNING');
        requestSubscription();
        _post('/api/device/bot/stop', {}).then((_) {
          _botRunning = false;
          addLog('Bot stopped automatically due to expired trial/subscription.',
              level: 'WARNING');
        }).catchError((e) {
          debugPrint('_tickLive stop: $e');
        });
      }
      if (_subscriptionBlocked && (!knownLiveBlocked || isDemo)) {
        _subscriptionBlocked = false;
      }

      notifyListeners();
    } finally {
      _tickInFlight = false;
    }
  }

  Future<void> _fetchStateAndLogs() async {
    try {
      final results = await Future.wait([
        _get('/api/device/bot/state').catchError((e) {
          debugPrint('_fetchStateAndLogs state: $e');
          return <String, dynamic>{};
        }),
        _get('/api/device/bot/logs').catchError((e) {
          debugPrint('_fetchStateAndLogs logs: $e');
          return <String, dynamic>{};
        }),
      ]);
      final stateData = results[0];
      if (stateData.isNotEmpty && stateData.containsKey('bot')) {
        _state = BotState.fromApiResponse(stateData);
        _botRunning = stateData['running'] == true;
      } else if (stateData.isEmpty) {
        _state ??= _defaultState();
      }
      if (stateData.containsKey('running')) {
        _botRunning = stateData['running'] == true;
      }

      final logData = results[1];
      final backendLogs = (logData['logs'] as List?)
              ?.map((l) => LogEntry.fromJson(l))
              .toList() ??
          [];
      if (backendLogs.isNotEmpty) {
        final existingMsgs = _logs.map((e) => e.message).toSet();
        for (final entry in backendLogs) {
          if (!existingMsgs.contains(entry.message)) {
            _logs.add(entry);
          }
        }
        if (_logs.length > 200) _logs.removeRange(0, _logs.length - 200);
      }
    } catch (e) {
      debugPrint('_fetchStateAndLogs failed: $e');
      _state ??= _defaultState();
    }
  }

  void addLog(String message, {String level = 'INFO'}) {
    _logs.add(LogEntry(
      time: DateTime.now().toIso8601String(),
      message: message,
      level: level,
    ));
    if (_logs.length > 200) _logs.removeRange(0, _logs.length - 200);
    notifyListeners();
  }

  void requestCredentialsSetup() {
    _highlightCredentials = true;
    _navigateToTab = 4;
    notifyListeners();
  }

  void clearNavigation() {
    _navigateToTab = null;
    notifyListeners();
  }

  void clearHighlight() {
    _highlightCredentials = false;
    notifyListeners();
  }

  void requestSubscription() {
    if (_accountDemo == true) return;
    _navigateToSubscription = true;
    notifyListeners();
  }

  void clearSubscriptionNavigation() {
    _navigateToSubscription = false;
    notifyListeners();
  }

  Future<bool> startBot() async {
    _startProgress = 'Starting bot...';
    _connectionError = null;
    notifyListeners();
    addLog('Starting bot...');
    try {
      final accts = await getAccounts();
      if (accts.isEmpty) {
        _startProgress = null;
        addLog('No account configured. Please add credentials first.',
            level: 'WARNING');
        notifyListeners();
        return false;
      }
      final demo = accts.isNotEmpty && accts.first['demo'] == true;
      if (demo) {
        // Demo is always free/unlimited; seed local state to avoid stale-block races.
        _subscription = {
          ..._subscription,
          'demo': true,
          'can_trade': true,
          'trial_active': false,
          'is_new': false,
          'unpaid_fees': 0.0,
          'current_month_fee': 0.0,
          'due_amount': 0.0,
        };
        _subscriptionBlocked = false;
      } else if (subscriptionKnown && !canTrade) {
        _startProgress = null;
        _subscriptionBlocked = true;
        addLog('Please subscribe to continue using the service.',
            level: 'WARNING');
        requestSubscription();
        notifyListeners();
        return false;
      }
      _startProgress = 'Connecting to Capital.com...';
      notifyListeners();
      final result = await _startBotRequest();
      if (result['status'] == 'started') {
        _botRunning = true;
        _subscriptionBlocked = false;
        _connecting = true;
        _startProgress = 'Bot started, waiting for connection...';
        addLog('Bot started, waiting for connection...', level: 'TRADE');
        await _device.markBotStarted();
        _startConnectionPolling(
            interval: const Duration(seconds: 3), maxPolls: 20);
        _startProgress = null;
        notifyListeners();
        return true;
      }
      _startProgress = null;
      if (result['status'] == 'subscription_needed') {
        _subscriptionBlocked = true;
        addLog('Trial expired. Please subscribe to continue.',
            level: 'WARNING');
        requestSubscription();
        notifyListeners();
        return false;
      }
      final message = _failureMessage(_botConnectionErrorMessage);
      addLog(message, level: 'ERROR');
      _connectionError = message;
      notifyListeners();
      return false;
    } catch (e) {
      _startProgress = null;
      final message = _failureMessage(_botConnectionErrorMessage);
      _connectionError = message;
      addLog(message, level: 'ERROR');
      notifyListeners();
      return false;
    }
  }

  Future<Map<String, dynamic>> _startBotRequest() async {
    final r = await _request(
      'POST',
      '/api/device/bot/start',
      body: <String, dynamic>{},
      timeout: _longTimeout,
    );
    final data = _decodeMap(r.body);
    if (r.statusCode == 200) return {'status': 'started'};
    if (r.statusCode == 402) return {'status': 'subscription_needed'};
    return {'status': 'error', 'error': data['error'] ?? r.body};
  }

  Future<String?> stopBot() async {
    addLog('Stopping bot...', level: 'WARNING');
    _connectionStatusTimer?.cancel();
    _connecting = false;
    _connectionError = null;
    _startProgress = null;
    try {
      await _post('/api/device/bot/stop', {});
      _botRunning = false;
      addLog('Bot stopped successfully', level: 'WARNING');
      notifyListeners();
      return null;
    } catch (_) {
      final message = _failureMessage(_botStopErrorMessage);
      addLog(message, level: 'ERROR');
      notifyListeners();
      return message;
    }
  }

  Future<Map<String, dynamic>> closeAllPositions() async {
    addLog('Closing all positions...', level: 'WARNING');
    try {
      final result = await _post('/api/device/trades/close_all', {});
      final count = result['closed_count'] ?? 0;
      addLog('All positions closed: $count position(s)', level: 'TRADE');
      _state = _state?.copyWith(state: 'IDLE', openPositions: 0);
      notifyListeners();
      return result;
    } catch (_) {
      final message = _failureMessage(_closePositionsErrorMessage);
      addLog(message, level: 'ERROR');
      return {'message': message, 'closed_count': 0};
    }
  }

  Future<List<Map<String, dynamic>>> getAccounts({bool force = false}) async {
    if (force) _invalidateAccountsCache();
    final cached = _accountsCache;
    if (_accountsCacheValid && cached != null) {
      return List<Map<String, dynamic>>.from(cached);
    }
    final inFlight = _accountsInFlight;
    if (inFlight != null) return inFlight;
    final future = _fetchAccounts();
    _accountsInFlight = future;
    try {
      final accounts = await future;
      _accountsCache = accounts;
      _accountsCacheValid = true;
      _accountDemo = accounts.isEmpty ? null : accounts.first['demo'] == true;
      return List<Map<String, dynamic>>.from(accounts);
    } finally {
      _accountsInFlight = null;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchAccounts() async {
    final data = await _get('/api/device/accounts');
    return List<Map<String, dynamic>>.from(data['accounts'] ?? []);
  }

  void _invalidateAccountsCache() {
    _accountsCache = null;
    _accountsCacheValid = false;
    _accountDemo = null;
  }

  void _markAccountReady(String ident) {
    _invalidateAccountsCache();
    _lastRestoreEmail = ident;
    _restoredEmail = ident;
    _restoreSucceededThisSession = true;
    _restoreError = null;
    _restoreEpoch++;
  }

  Future<String?> addAccount(
      String apiKey, String identifier, String password, bool demo) async {
    _connectionError = null;
    _accountNotice = null;
    _connecting = true;
    notifyListeners();
    var ident = identifier.trim().toLowerCase();
    addLog('Saving account: $ident');

    Future<bool> confirmSaved() async {
      try {
        final accounts = await getAccounts(force: true);
        return accounts.any((a) =>
            (a['identifier'] ?? '').toString().trim().toLowerCase() == ident);
      } catch (_) {
        return false;
      }
    }

    Future<void> afterSave(
        {required bool alreadySaved,
        bool autoStarted = false,
        bool alreadyRunning = false,
        bool confirmed = false}) async {
      await _device.saveCredentialsTimestamp();
      addLog(
        confirmed
            ? 'Account saved (confirmed): $ident'
            : (alreadySaved
                ? 'Account already saved: $ident'
                : 'Account saved: $ident'),
        level: 'TRADE',
      );
      _markAccountReady(ident);
      try {
        await getAccounts(force: true);
      } catch (_) {}
      if (autoStarted) {
        addLog('Bot auto-started after restore.', level: 'INFO');
      } else if (alreadyRunning) {
        addLog('Bot is already running for this account.', level: 'INFO');
      }
      try {
        await _fetchState();
      } catch (_) {}
      try {
        await _fetchEmailPrefs();
      } catch (_) {}
      _emailPermissionPending = _emailPrefs.isNew && _emailPrefs.configured;
      _connecting = false;
      notifyListeners();
    }

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        if (attempt > 0) {
          if (!await _resolveUrl()) break;
          addLog('Retrying account save...');
        } else {
          addLog('Validating Capital.com credentials...');
        }
        final res = await _postLong('/api/device/accounts', {
          'api_key': apiKey,
          'identifier': ident,
          'password': password,
          'demo': demo,
        });
        if (res['success'] == true) {
          _accountNotice = res['notice']?.toString();
          final canonical =
              res['canonical_identifier']?.toString().trim().toLowerCase();
          if (canonical != null && canonical.isNotEmpty && canonical != ident) {
            await _device.saveTradingEmail(canonical);
            ident = canonical;
          }
          if (_accountNotice != null) {
            addLog(_accountNotice!, level: 'INFO');
          }
          await afterSave(
            alreadySaved: res['already_saved'] == true,
            autoStarted: res['auto_started'] == true,
            alreadyRunning: res['already_running'] == true,
          );
          return null;
        }
      } catch (e) {
        if (_serverUnreachable) {
          _connecting = false;
          _connectionError = _accountSaveErrorMessage;
          addLog(_accountSaveErrorMessage, level: 'ERROR');
          notifyListeners();
          return _accountSaveErrorMessage;
        }
        final msg = e.toString();
        final lower = msg.toLowerCase();
        if (lower
            .contains('credentials verified, but account could not be saved')) {
          for (int i = 0; i < 2; i++) {
            if (await confirmSaved()) {
              await afterSave(alreadySaved: true, confirmed: true);
              return null;
            }
            if (i + 1 < 2) {
              await Future.delayed(const Duration(seconds: 2));
            }
          }
        }
        final credentialError = _friendlyError(e, _accountSaveErrorMessage);
        if (credentialError == invalidCredentialsMessage ||
            lower.contains('could not verify capital.com credentials') ||
            lower.contains('capital.com did not respond in time') ||
            lower.contains('capital.com could not validate') ||
            lower.contains('api key is disabled')) {
          _connecting = false;
          _connectionError = credentialError;
          addLog(credentialError, level: 'ERROR');
          notifyListeners();
          return credentialError;
        }
        final transient = e is TimeoutException ||
            lower.contains('timed out') ||
            lower.contains('clientexception') ||
            lower.contains('socketexception') ||
            lower.contains('failed host lookup') ||
            lower.contains('failed to fetch') ||
            lower.contains('networkerror') ||
            lower.contains('xmlhttprequest') ||
            lower.contains('connection error') ||
            lower.contains('connection failed');
        // Save may have completed server-side even when the response failed.
        final confirmAttempts = !_serverUnreachable ? 2 : 1;
        for (int i = 0; i < confirmAttempts; i++) {
          if (await confirmSaved()) {
            await afterSave(alreadySaved: true, confirmed: true);
            return null;
          }
          if (i + 1 < confirmAttempts) {
            await Future.delayed(const Duration(seconds: 2));
          }
        }
        if (attempt < 1 && transient && !_serverUnreachable) {
          await Future.delayed(const Duration(seconds: 2));
          continue;
        }
      }
    }

    _connecting = false;
    addLog(_accountSaveErrorMessage, level: 'ERROR');
    _connectionError = _accountSaveErrorMessage;
    notifyListeners();
    return _accountSaveErrorMessage;
  }

  Future<void> resolveEmailPermissionPending() async {
    if (_emailPermissionPending) {
      _emailPermissionPending = false;
      notifyListeners();
    }
  }

  void resetRestoreForEmail(String email) {
    final ident = email.trim().toLowerCase();
    if (ident.isEmpty) return;
    if (_lastRestoreEmail != ident) {
      _restoredEmail = null;
      _restoreSucceededThisSession = false;
    }
    _lastRestoreEmail = ident;
    _restoreError = null;
  }

  Future<bool> accountExists(String email) async {
    final ident = email.trim().toLowerCase();
    if (ident.isEmpty) return false;
    try {
      final data = await _get(
          '/api/device/account/exists?identifier=${Uri.encodeQueryComponent(ident)}');
      return data['exists'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> beginEmailSession(String email, {bool force = false}) async {
    final ident = email.trim().toLowerCase();
    if (ident.isEmpty) return;
    final switched = _lastRestoreEmail != null && _lastRestoreEmail != ident;
    _lastRestoreEmail = ident;
    _restoredEmail = null;
    _restoreSucceededThisSession = false;
    _restoreInFlight = null;
    _restoreError = null;
    _restoreEpoch++;
    _invalidateAccountsCache();
    if (force || switched) {
      _state = null;
      _recentTrades = [];
      _performance = null;
      _dayPerformance = null;
      _periodPerformance.clear();
      _hasMoreTrades = true;
      _equityCurve = [];
      _yearlyCurve = [];
      _monthlyCurve = [];
      _botRunning = false;
      _subscription = {};
      _subscriptionBlocked = false;
      _navigateToSubscription = false;
      _accountDemo = null;
      _connectionError = null;
      _connecting = false;
      _dataLoaded = false;
      _lastStateRaw = {};
      _lastPerfRaw = {};
      _lastEquityRaw = [];
      _lastYearlyRaw = [];
      _lastMonthlyRaw = [];
      _lastTradesRaw = [];
      _lastTradeCursor = null;
      _closedByTicket.clear();
      _openFromTradesByTicket.clear();
      _prevOpenSnapshot.clear();
      _bridgeOpenByTicket.clear();
      _periodCurves.clear();
      _lastKnownOpenTickets = <String>{};
      _lastTradesVersion = -1;
      _tickCount = 0;
      _lastNotificationsRaw = [];
      _logs.clear();
      _notifications = [];
      _unreadCount = 0;
      await _clearDeviceCache();
      notifyListeners();
    }
  }

  Future<bool> restoreAccountByEmail(String email) async {
    final ident = email.trim().toLowerCase();
    if (ident.isEmpty) return false;
    if (_restoreSucceededThisSession && _restoredEmail == ident) {
      await _fetchAll();
      return true;
    }
    final inFlight = _restoreInFlight;
    if (inFlight != null) return inFlight;
    if (_lastRestoreEmail != ident) {
      _lastRestoreEmail = ident;
      _restoredEmail = null;
      _restoreSucceededThisSession = false;
    }
    _restoreError = null;
    final future = _restoreAccountByEmailOnce(ident);
    _restoreInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_restoreInFlight, future)) _restoreInFlight = null;
    }
  }

  Future<bool> _restoreAccountByEmailOnce(String ident) async {
    if (!_backendReady) {
      await _resolveUrl();
    }
    try {
      final res =
          await _post('/api/device/accounts/restore', {'identifier': ident});
      if (res['account'] != null) {
        final canonical =
            res['canonical_identifier']?.toString().trim().toLowerCase();
        if (canonical != null && canonical.isNotEmpty && canonical != ident) {
          await _device.saveTradingEmail(canonical);
          ident = canonical;
        }
        addLog('Account restored for $ident', level: 'INFO');
        _markAccountReady(ident);
        if (res['auto_started'] == true) {
          addLog('Bot auto-started after restore.', level: 'INFO');
        } else if (res['already_running'] == true) {
          addLog('Bot is already running for this account.', level: 'INFO');
        }
        await _fetchAll(force: true);
        return true;
      }

      final accounts = await getAccounts(force: true);
      final existing =
          accounts.whereType<Map>().cast<Map<String, dynamic>>().firstWhere(
                (a) =>
                    (a['identifier'] ?? '').toString().trim().toLowerCase() ==
                    ident,
                orElse: () => <String, dynamic>{},
              );
      if (existing.isNotEmpty) {
        addLog('Account ready for $ident', level: 'INFO');
        _markAccountReady(ident);
        await _fetchAll(force: true);
        return true;
      }
      _restoreError = null;
      addLog('No saved account yet for $ident — enter your API key to connect.', level: 'INFO');
    } catch (e) {
      final message = _friendlyError(
          e, 'Account restore failed. Please try again.',
          authFallback: restoreInvalidCredentialsMessage);
      _restoreError = message;
      debugPrint('restoreAccountByEmail failed: $message');
      addLog(message, level: 'ERROR');
      if (message == restoreInvalidCredentialsMessage) {
        return false;
      }
      try {
        final accounts = await getAccounts(force: true);
        final existing =
            accounts.whereType<Map>().cast<Map<String, dynamic>>().firstWhere(
                  (a) =>
                      (a['identifier'] ?? '').toString().trim().toLowerCase() ==
                      ident,
                  orElse: () => <String, dynamic>{},
                );
        if (existing.isNotEmpty) {
          _markAccountReady(ident);
          await _fetchAll(force: true);
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  Future<bool> removeAccount(String identifier) async {
    final ident = identifier.trim().toLowerCase();
    var detachedRemote = ident.isEmpty;
    if (ident.isNotEmpty) {
      try {
        await _delete('/api/device/accounts/$ident');
        detachedRemote = true;
        addLog('Disconnected on this device: $ident', level: 'WARNING');
      } catch (e) {
        // Device-only logout must still work offline; backend account remains restorable.
        addLog('Signed out on this device. Server sync will retry later.',
            level: 'WARNING');
        debugPrint('removeAccount backend detach failed: $e');
      }
    }

    _invalidateAccountsCache();
    _lastRestoreEmail = null;
    _restoredEmail = null;
    _restoreSucceededThisSession = false;
    _restoreError = null;
    _restoreEpoch++;
    // Clear local account-bound state to avoid stale live/demo leakage.
    _state = null;
    _recentTrades = [];
    _performance = null;
    _dayPerformance = null;
    _periodPerformance.clear();
    _hasMoreTrades = true;
    _equityCurve = [];
    _yearlyCurve = [];
    _monthlyCurve = [];
    _botRunning = false;
    _subscription = {};
    _subscriptionBlocked = false;
    _navigateToSubscription = false;
    _accountDemo = null;
    _connectionError = null;
    _connecting = false;
    _dataLoaded = false;
    _lastStateRaw = {};
    _lastPerfRaw = {};
    _lastEquityRaw = [];
    _lastYearlyRaw = [];
    _lastMonthlyRaw = [];
    _lastTradesRaw = [];
    _lastTradeCursor = null;
    _closedByTicket.clear();
    _openFromTradesByTicket.clear();
    _prevOpenSnapshot.clear();
    _bridgeOpenByTicket.clear();
    _periodCurves.clear();
    _lastKnownOpenTickets = <String>{};
    _lastTradesVersion = -1;
    _tickCount = 0;
    _lastNotificationsRaw = [];
    _logs.clear();
    _notifications = [];
    _unreadCount = 0;
    await _clearDeviceCache();
    notifyListeners();
    return detachedRemote || ident.isNotEmpty;
  }

  Future<Map<String, dynamic>?> initializePayment(String email,
      {List<String>? channels}) async {
    final data = await _post('/api/payment/initialize', {
      'email': email,
      if (channels != null) 'channels': channels,
    });
    if (data['access_code'] != null) {
      addLog('Payment link generated');
    }
    return data;
  }

  Future<bool> verifyPayment(String reference) async {
    await _post('/api/payment/verify', {'reference': reference});
    addLog('Payment verified', level: 'INFO');
    _subscription['unpaid_fees'] = 0.0;
    _subscription['subscribed'] = true;
    notifyListeners();
    return true;
  }

  Future<void> _loadConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_configKey);
      if (raw != null) {
        final json = Map<String, dynamic>.from(jsonDecode(raw));
        _config = BotConfig.fromJson(json);
      }
    } catch (e) {
      debugPrint('_loadConfig failed: $e');
    }
  }

  void updateConfig(BotConfig config) {
    _config = config;
    notifyListeners();
  }

  Future<bool> saveConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_configKey, jsonEncode(_config.toJson()));
      addLog('Settings saved locally', level: 'INFO');
      return true;
    } catch (_) {
      addLog('Settings could not be saved. Please try again.', level: 'ERROR');
      return false;
    }
  }

  Map<String, dynamic> _lastStateRaw = {};
  Map<String, dynamic> _lastPerfRaw = {};
  List<dynamic> _lastEquityRaw = [];
  List<dynamic> _lastYearlyRaw = [];
  List<dynamic> _lastMonthlyRaw = [];
  List<dynamic> _lastTradesRaw = [];
  String? _lastTradeCursor;
  List<dynamic> _lastNotificationsRaw = [];
  int _cachedUnreadCount = 0;

  String _cacheKey(String suffix) => '${_cachePrefix}$suffix';

  Future<void> _clearDeviceCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        if (key.startsWith(_cachePrefix)) {
          await prefs.remove(key);
        }
      }
    } catch (_) {}
  }

  Future<void> _cacheState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_lastStateRaw.isNotEmpty) {
        await prefs.setString(_cacheKey('state'), jsonEncode(_lastStateRaw));
      }
      if (_lastPerfRaw.isNotEmpty) {
        await prefs.setString(
            _cacheKey('performance'), jsonEncode(_lastPerfRaw));
      }
      if (_dayPerformance != null) {
        await prefs.setString(_cacheKey('performance_24h'),
            jsonEncode(_dayPerformance!.toJson()));
      }
      if (_lastEquityRaw.isNotEmpty) {
        await prefs.setString(_cacheKey('equity'), jsonEncode(_lastEquityRaw));
      }
      if (_lastYearlyRaw.isNotEmpty) {
        await prefs.setString(
            _cacheKey('equity_yearly'), jsonEncode(_lastYearlyRaw));
      }
      if (_lastMonthlyRaw.isNotEmpty) {
        await prefs.setString(
            _cacheKey('equity_monthly'), jsonEncode(_lastMonthlyRaw));
      }
      if (_lastTradesRaw.isNotEmpty) {
        await prefs.setString(_cacheKey('trades'), jsonEncode(_lastTradesRaw));
      }
      if (_lastTradeCursor != null && _lastTradeCursor!.isNotEmpty) {
        await prefs.setString(_cacheKey('trade_cursor'), _lastTradeCursor!);
      }
      if (_subscription.isNotEmpty) {
        await prefs.setString(
            _cacheKey('subscription'), jsonEncode(_subscription));
      }
      if (_lastNotificationsRaw.isNotEmpty) {
        await prefs.setString(
            _cacheKey('notifications'), jsonEncode(_lastNotificationsRaw));
        await prefs.setInt(_cacheKey('unread_count'), _cachedUnreadCount);
      }
      await prefs.setString(
          _cacheKey('email_prefs'), jsonEncode(_emailPrefs.toJson()));
      await prefs.setString(_cacheKey('config'), jsonEncode(_config.toJson()));
    } catch (e) {
      debugPrint('_cacheState failed: $e');
    }
  }

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey('logs'));
      final stateRaw = prefs.getString(_cacheKey('state'));
      if (stateRaw != null) {
        _lastStateRaw = Map<String, dynamic>.from(jsonDecode(stateRaw));
        _state = BotState.fromApiResponse(_lastStateRaw);
        _botRunning = _lastStateRaw['running'] == true;
      }
      final perfRaw = prefs.getString(_cacheKey('performance'));
      if (perfRaw != null) {
        _lastPerfRaw = Map<String, dynamic>.from(jsonDecode(perfRaw));
        _performance = Performance.fromJson(_lastPerfRaw);
      }
      final dayRaw = prefs.getString(_cacheKey('performance_24h'));
      if (dayRaw != null) {
        _dayPerformance =
            Performance.fromJson(Map<String, dynamic>.from(jsonDecode(dayRaw)));
        _periodPerformance['24h'] = _dayPerformance!;
      }
      final eqRaw = prefs.getString(_cacheKey('equity'));
      if (eqRaw != null) {
        _lastEquityRaw = jsonDecode(eqRaw) as List;
        _equityCurve = _lastEquityRaw
            .map((p) => EquityPoint.fromJson(Map<String, dynamic>.from(p)))
            .toList();
      }
      final yearlyRaw = prefs.getString(_cacheKey('equity_yearly'));
      if (yearlyRaw != null) {
        _lastYearlyRaw = jsonDecode(yearlyRaw) as List;
        _yearlyCurve = _lastYearlyRaw
            .map((p) => EquityPoint.fromJson(Map<String, dynamic>.from(p)))
            .toList();
      }
      final monthlyRaw = prefs.getString(_cacheKey('equity_monthly'));
      if (monthlyRaw != null) {
        _lastMonthlyRaw = jsonDecode(monthlyRaw) as List;
        _monthlyCurve = _lastMonthlyRaw
            .map((p) => EquityPoint.fromJson(Map<String, dynamic>.from(p)))
            .toList();
      }
      final tradesRaw = prefs.getString(_cacheKey('trades'));
      if (tradesRaw != null) {
        _lastTradesRaw = jsonDecode(tradesRaw) as List;
        _recentTrades = _lastTradesRaw
            .map((t) => Trade.fromJson(Map<String, dynamic>.from(t)))
            .toList();
      }
      _lastTradeCursor = prefs.getString(_cacheKey('trade_cursor'));
      final subRaw = prefs.getString(_cacheKey('subscription'));
      if (subRaw != null) {
        _subscription = Map<String, dynamic>.from(jsonDecode(subRaw));
      }
      final notesRaw = prefs.getString(_cacheKey('notifications'));
      if (notesRaw != null) {
        _lastNotificationsRaw = jsonDecode(notesRaw) as List;
        _notifications = _lastNotificationsRaw
            .map((n) => NotificationItem.fromJson(Map<String, dynamic>.from(n)))
            .toList();
        _unreadCount = prefs.getInt(_cacheKey('unread_count')) ?? 0;
      }
      final emailRaw = prefs.getString(_cacheKey('email_prefs'));
      if (emailRaw != null) {
        _emailPrefs = EmailPrefs.fromJson(
            Map<String, dynamic>.from(jsonDecode(emailRaw)));
      }
      final cfgRaw = prefs.getString(_cacheKey('config'));
      if (cfgRaw != null) {
        _config =
            BotConfig.fromJson(Map<String, dynamic>.from(jsonDecode(cfgRaw)));
      }
      notifyListeners();
    } catch (e) {
      debugPrint('_loadCache failed: $e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _connectionStatusTimer?.cancel();
    _realtimeChannel?.unsubscribe();
    _client.close();
    super.dispose();
  }
}
