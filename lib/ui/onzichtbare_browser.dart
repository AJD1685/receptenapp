import 'dart:async';
import 'dart:convert';

import 'package:webview_flutter/webview_flutter.dart';

/// Opent een pagina in een onzichtbare ingebouwde browser en geeft de HTML terug.
///
/// Sommige receptensites (zoals AH Allerhande) weigeren gewone verzoeken van apps;
/// een echte browser mogen ze wel. Geeft null als het niet lukt.
Future<String?> paginaViaOnzichtbareBrowser(Uri url) async {
  final geladen = Completer<void>();
  final browser = WebViewController();
  try {
    await browser.setJavaScriptMode(JavaScriptMode.unrestricted);
    await browser.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) {
          if (!geladen.isCompleted) geladen.complete();
        },
      ),
    );
    await browser.loadRequest(url);
    await geladen.future.timeout(const Duration(seconds: 30));
    // Een beveiligingspagina kan eerst even controleren en dan doorsturen:
    // wacht tot er een recept in de pagina staat (hoogstens 10 seconden).
    String? html;
    for (var i = 0; i < 10; i++) {
      html = await _html(browser);
      if (html != null && html.contains('"Recipe"')) return html;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return html;
  } catch (_) {
    return null;
  } finally {
    unawaited(browser.loadRequest(Uri.parse('about:blank')).catchError((_) {}));
  }
}

Future<String?> _html(WebViewController browser) async {
  Object? uit = await browser.runJavaScriptReturningResult('document.documentElement.outerHTML');
  // Android geeft tekst terug als JSON ("<html…"): uitpakken.
  while (uit is String && uit.startsWith('"')) {
    try {
      uit = jsonDecode(uit);
    } catch (_) {
      break;
    }
  }
  return uit is String ? uit : null;
}
