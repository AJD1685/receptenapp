/// Tekst lezen uit foto's (tekstherkenning op het toestel). Alleen in de
/// Android-app; de webapp kan dit niet.
library;

export 'tekstherkenning_web.dart' if (dart.library.io) 'tekstherkenning_io.dart';
