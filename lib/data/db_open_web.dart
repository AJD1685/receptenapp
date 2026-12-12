import 'package:sembast_web/sembast_web.dart';

/// Webversie: de database staat in de opslag van de browser (IndexedDB).
Future<Database> openAppDatabase() => databaseFactoryWeb.openDatabase('recepten');
