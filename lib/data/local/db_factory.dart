// Picks the SQLite backend for the current platform: the native sqflite
// plugin on Android/iOS, and sqlite3 compiled to WebAssembly in a browser
// (used only for the web UI preview).
export 'db_factory_native.dart' if (dart.library.js_interop) 'db_factory_web.dart';
