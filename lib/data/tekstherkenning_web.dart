import 'importeren.dart' show OcrRegel;

/// In de webapp kan de app geen tekst uit foto's lezen.
bool get kanFotosLezen => false;

Future<List<OcrRegel>> regelsUitFoto(String pad) async => throw UnsupportedError('Alleen in de Android-app.');

Future<List<String>> pdfPaginas(String pad, {int max = 3}) async => throw UnsupportedError('Alleen in de Android-app.');
