import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSObject get _global => globalContext;

JSObject? get _prompt =>
    _global.getProperty<JSObject?>('deferredPwaPrompt'.toJS);

bool get isStandalonePwa {
  final mq = html.window.matchMedia('(display-mode: standalone)').matches;
  final nav = _global.getProperty<JSObject?>('navigator'.toJS);
  final standalone = nav?.getProperty<JSAny?>('standalone'.toJS)?.dartify();
  return mq || standalone == true;
}

bool get canInstallPwa => _prompt != null;

Future<bool> triggerPwaInstall() async {
  final prompt = _prompt;
  if (prompt == null) return false;
  try {
    prompt.callMethod<JSAny?>('prompt'.toJS);
    final choice = prompt.callMethod<JSAny?>('userChoice'.toJS);
    if (choice == null) return false;
    final resolved = await (choice as JSPromise<JSAny?>).toDart;
    _global.setProperty('deferredPwaPrompt'.toJS, null);
    final outcome = (resolved as JSObject?)
        ?.getProperty<JSAny?>('outcome'.toJS)
        ?.dartify()
        ?.toString();
    return outcome == 'accepted';
  } catch (_) {
    return false;
  }
}

StreamSubscription<void>? listenPwaInstallAvailable(
    void Function() onAvailable) {
  return html.window.on['pwa-install-available'].listen((_) => onAvailable());
}

String get pwaPlatformHint {
  final ua = html.window.navigator.userAgent.toLowerCase();
  if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod')) {
    return 'On iPhone/iPad: tap Share, then "Add to Home Screen".';
  }
  return 'Use your browser menu and choose "Install app" / "Add to Home Screen".';
}
