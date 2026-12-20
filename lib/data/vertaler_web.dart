import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// De ingebouwde vertaler van Chrome op de computer. Andere browsers hebben die niet.
@JS('Translator')
extension type _Translator._(JSObject _) implements JSObject {
  external static JSPromise<JSString> availability(JSObject talen);
  external static JSPromise<_Translator> create(JSObject talen);
  external JSPromise<JSString> translate(String tekst);
  external void destroy();
}

JSObject _talen() => {'sourceLanguage': 'en', 'targetLanguage': 'nl'}.jsify()! as JSObject;

Future<bool> kanVertalen() async {
  if (!globalContext.has('Translator')) return false;
  try {
    return (await _Translator.availability(_talen()).toDart).toDart != 'unavailable';
  } catch (_) {
    return false;
  }
}

Future<List<String>> vertaalNaarNederlands(List<String> zinnen, {void Function(String)? voortgang}) async {
  voortgang?.call('Vertalen naar het Nederlands… De eerste keer haalt Chrome een taalpakket op.');
  final vertaler = await _Translator.create(_talen()).toDart.timeout(const Duration(minutes: 5));
  try {
    return [for (final z in zinnen) (await vertaler.translate(z).toDart).toDart];
  } finally {
    vertaler.destroy();
  }
}
