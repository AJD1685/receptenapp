import 'importeren.dart' show OcrRegel;

/// De webapp leest zelf geen tekst uit foto's: dat doet de eigen server (zie Importeur).
bool get kanFotosLezen => false;

Future<List<OcrRegel>> regelsUitFoto(String pad) async => throw UnsupportedError('Alleen in de Android-app.');

Future<List<String>> pdfPaginas(String pad, {int max = 3}) async => throw UnsupportedError('Alleen in de Android-app.');
