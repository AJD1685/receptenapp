import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Geopend vanaf het beginscherm (als app, zonder adresbalk)?
bool get alsAppGeopend {
  try {
    final media = globalContext.callMethod<JSObject>('matchMedia'.toJS, '(display-mode: standalone)'.toJS);
    if ((media['matches'] as JSBoolean?)?.toDart ?? false) return true;
    // Safari op de iPhone heeft daarnaast een eigen vlag.
    final navigator = globalContext['navigator'] as JSObject;
    return (navigator['standalone'] as JSBoolean?)?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

/// iPhone of iPad (ook een iPad die zich als Mac voordoet). Daar kan een website zichzelf
/// niet installeren; de gebruiker doet het via de Deel-knop.
bool get isApple {
  final navigator = globalContext['navigator'] as JSObject;
  final ua = (navigator['userAgent'] as JSString?)?.toDart ?? '';
  final aanraken = (navigator['maxTouchPoints'] as JSNumber?)?.toDartInt ?? 0;
  return RegExp('iPhone|iPad|iPod').hasMatch(ua) || (ua.contains('Macintosh') && aanraken > 1);
}

/// Chrome, Edge en Android bieden installeren aan; web/index.html bewaart die vraag.
bool get kanDirectInstalleren => globalContext['__installatie'] != null;

/// Laat de installatievraag van de browser zien. True als de gebruiker ja zegt.
Future<bool> installeer() async {
  final vraag = globalContext['__installatie'] as JSObject?;
  if (vraag == null) return false;
  globalContext['__installatie'] = null; // De vraag mag maar één keer gesteld worden.
  try {
    await vraag.callMethod<JSPromise<JSAny?>>('prompt'.toJS).toDart;
    final keuze = await (vraag['userChoice'] as JSPromise<JSObject>).toDart;
    return (keuze['outcome'] as JSString?)?.toDart == 'accepted';
  } catch (_) {
    return false;
  }
}
