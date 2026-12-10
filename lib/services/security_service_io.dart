import 'dart:io';
import 'package:flutter/foundation.dart';

bool isJailbroken() {
  if (kIsWeb) return false;
  if (Platform.isAndroid) return _checkAndroidRoot();
  if (Platform.isIOS) return _checkIOSJailbreak();
  return false;
}

bool _checkAndroidRoot() {
  const paths = [
    '/system/app/Superuser.apk',
    '/sbin/su',
    '/system/bin/su',
    '/system/xbin/su',
    '/data/local/xbin/su',
    '/data/local/bin/su',
    '/system/sd/xbin/su',
    '/system/bin/failsafe/su',
    '/data/local/su',
    '/su/bin/su',
  ];
  try {
    for (final path in paths) {
      if (File(path).existsSync()) return true;
    }
    final result = Process.runSync('which', ['su']);
    if (result.exitCode == 0 && result.stdout.toString().trim().isNotEmpty) {
      return true;
    }
  } catch (_) {}
  return false;
}

bool _checkIOSJailbreak() {
  const paths = [
    '/Applications/Cydia.app',
    '/Applications/blackra1n.app',
    '/Applications/FakeCarrier.app',
    '/Applications/Icy.app',
    '/Applications/IntelliScreen.app',
    '/Applications/MxTube.app',
    '/Applications/RockApp.app',
    '/Applications/SBSettings.app',
    '/Applications/WinterBoard.app',
    '/Library/MobileSubstrate/MobileSubstrate.dylib',
    '/bin/bash',
    '/usr/sbin/sshd',
    '/etc/apt',
  ];
  try {
    for (final path in paths) {
      if (File(path).existsSync()) return true;
    }
  } catch (_) {}
  return false;
}
