import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite/sqflite.dart' show DatabaseFactory;

/// Stores data in the browser's IndexedDB via sqlite3.wasm
/// (`web/sqlite3.wasm` and `web/sqflite_sw.js`).
DatabaseFactory get platformDatabaseFactory => databaseFactoryFfiWeb;
