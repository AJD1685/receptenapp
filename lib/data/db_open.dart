/// Opent de database: een bestand op de telefoon, of browseropslag op het web.
library;

export 'db_open_io.dart' if (dart.library.js_interop) 'db_open_web.dart';
