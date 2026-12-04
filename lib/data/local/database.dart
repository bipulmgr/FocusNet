import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'db_factory.dart';

/// Local SQLite store for profiles, schedules and session history.
/// Nothing in here ever leaves the device.
class FocusDatabase {
  FocusDatabase._(this.db);
  final Database db;

  static const _version = 1;

  static Future<FocusDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? platformDatabaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), 'focusnet.db');
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(version: _version, onCreate: _create),
    );
    return FocusDatabase._(db);
  }

  static Future<void> _create(Database db, int version) async {
    final b = db.batch();
    b.execute('''
      CREATE TABLE profiles(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        icon TEXT NOT NULL,
        apps TEXT NOT NULL,
        duration_s INTEGER,
        mode TEXT NOT NULL,
        notif INTEGER NOT NULL DEFAULT 0,
        preset INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        use_count INTEGER NOT NULL DEFAULT 0,
        sort INTEGER NOT NULL DEFAULT 0
      )''');
    b.execute('''
      CREATE TABLE sessions(
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        profile_id TEXT,
        started_at INTEGER NOT NULL,
        ended_at INTEGER NOT NULL,
        focused_ms INTEGER NOT NULL,
        planned_ms INTEGER,
        packages TEXT NOT NULL,
        end_reason TEXT NOT NULL
      )''');
    b.execute('CREATE INDEX sessions_started ON sessions(started_at)');
    b.execute('''
      CREATE TABLE schedules(
        id TEXT PRIMARY KEY,
        profile_id TEXT NOT NULL,
        days TEXT NOT NULL,
        start_min INTEGER NOT NULL,
        end_min INTEGER NOT NULL,
        tz TEXT,
        enabled INTEGER NOT NULL DEFAULT 1
      )''');
    await b.commit(noResult: true);
  }

  Future<void> close() => db.close();
}
