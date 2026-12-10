import 'dart:async';
import 'dart:html' as html;

dynamic get _win => html.window as dynamic;

bool get isStandalonePwa {
  final mq = html.window.matchMedia('(display-mode: standalone)').matches;
  final iosStandalone = _win.navigator.standalone == true;
  return mq || iosStandalone;
}

bool get canInstallPwa => _win.deferredPwaPrompt != null;

Future<bool> triggerPwaInstall() async {
  final prompt = _win.deferredPwaPrompt;
  if (prompt == null) return false;
  prompt.prompt();
  final choice = await promiseToFuture<dynamic>(prompt.userChoice);
  _win.deferredPwaPrompt = null;
  final outcome = choice?.outcome?.toString();
  return outcome == 'accepted';
}

StreamSubscription<void>? listenPwaInstallAvailable(void Function() onAvailable) {
  return html.window.on['pwa-install-available'].listen((_) => onAvailable());
}

String get pwaPlatformHint {
  final ua = html.window.navigator.userAgent.toLowerCase();
  if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod')) {
    return 'On iPhone/iPad: tap Share, then "Add to Home Screen".';
  }
  return 'Use your browser menu and choose "Install app" / "Add to Home Screen".';
}

Future<T> promiseToFuture<T>(Object? jsPromise) {
  final completer = Completer<T>();
  final promise = jsPromise as dynamic;
  promise.then(
    (value) => completer.complete(value as T),
    (error) => completer.completeError(error ?? 'Unknown JS error'),
  );
  return completer.future;
}
