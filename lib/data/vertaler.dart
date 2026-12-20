/// Engels naar Nederlands vertalen op het toestel zelf: in de Android-app met ML Kit,
/// in de webapp met de vertaler die in Chrome op de computer zit. (Ingelogd vertaalt de webapp
/// eerst via de eigen server, met DeepL: zie Importeur.vertaalViaServer.)
library;

export 'vertaler_web.dart' if (dart.library.io) 'vertaler_io.dart';
