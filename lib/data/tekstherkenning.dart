/// Tekst lezen uit foto's (tekstherkenning op het toestel). Alleen in de
/// Android-app; de webapp laat dat de eigen server doen.
library;

export 'tekstherkenning_web.dart' if (dart.library.io) 'tekstherkenning_io.dart';
