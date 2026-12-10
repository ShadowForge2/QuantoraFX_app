import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'security_service_io.dart' if (dart.library.html) 'security_service_web.dart' as platform_sec;

class SecurityService {
  SecurityService._();
  static final instance = SecurityService._();
  final _secure = const FlutterSecureStorage();

  static const _deviceIdKey = 'device_id';
  static const _credsTsKey = 'credentials_saved_at';
  static const _botStartedKey = 'bot_started_once';
  static const _accountTiedKey = 'account_tied';
  static const _tradingEmailKey = 'trading_email';

  Future<String?> getDeviceId() => _secure.read(key: _deviceIdKey);
  Future<void> setDeviceId(String v) =>
      _secure.write(key: _deviceIdKey, value: v);

  Future<String?> getCredsSavedAt() => _secure.read(key: _credsTsKey);
  Future<void> setCredsSavedAt(String v) =>
      _secure.write(key: _credsTsKey, value: v);

  Future<String?> getBotStarted() => _secure.read(key: _botStartedKey);
  Future<void> setBotStarted(String v) =>
      _secure.write(key: _botStartedKey, value: v);

  Future<String?> getAccountTied() => _secure.read(key: _accountTiedKey);
  Future<void> setAccountTied(String v) =>
      _secure.write(key: _accountTiedKey, value: v);

  Future<String?> getTradingEmail() => _secure.read(key: _tradingEmailKey);
  Future<void> setTradingEmail(String v) =>
      _secure.write(key: _tradingEmailKey, value: v);

  Future<void> clearAll() => _secure.deleteAll();

  static bool isJailbroken() => platform_sec.isJailbroken();
}
