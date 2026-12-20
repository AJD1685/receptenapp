/// De webapp als app op het beginscherm zetten. Alleen in de webapp; de Android-app
/// staat al op de telefoon.
library;

export 'beginscherm_web.dart' if (dart.library.io) 'beginscherm_io.dart';
