import 'dart:async';
import 'dart:html' as html;
import 'dart:js_util' as js_util;

bool get isStandalonePwa {
  final mq = html.window.matchMedia('(display-mode: standalone)').matches;
  final iosStandalone = js_util.getProperty(html.window.navigator, 'standalone') == true;
  return mq || iosStandalone;
}

bool get canInstallPwa => js_util.getProperty(html.window, 'deferredPwaPrompt') != null;

Future<bool> triggerPwaInstall() async {
  final prompt = js_util.getProperty(html.window, 'deferredPwaPrompt');
  if (prompt == null) return false;
  js_util.callMethod(prompt, 'prompt', []);
  final choice = await js_util.promiseToFuture(js_util.getProperty(prompt, 'userChoice'));
  js_util.setProperty(html.window, 'deferredPwaPrompt', null);
  final outcome = js_util.getProperty(choice, 'outcome');
  return outcome == 'accepted';
}

StreamSubscription<void>? listenPwaInstallAvailable(void Function() onAvailable) {
  return html.window.on['beforeinstallprompt'].listen((_) => onAvailable());
}

String get pwaPlatformHint {
  final ua = html.window.navigator.userAgent.toLowerCase();
  if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod')) {
    return 'On iPhone/iPad: tap Share, then "Add to Home Screen".';
  }
  return 'Use your browser menu and choose "Install app" / "Add to Home Screen".';
}