import 'dart:async';

bool get isStandalonePwa => false;
bool get canInstallPwa => false;
Future<bool> triggerPwaInstall() async => false;
StreamSubscription<void>? listenPwaInstallAvailable(void Function() onAvailable) => null;
String get pwaPlatformHint => '';