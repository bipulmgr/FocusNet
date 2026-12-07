import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../local/database.dart';
import '../models/models.dart';

String newId(String prefix) =>
    '$prefix-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

class ProfileRepository {
  ProfileRepository(this._db);
  final FocusDatabase _db;

  Future<List<FocusProfile>> all() async {
    final rows = await _db.db.query('profiles', orderBy: 'preset DESC, sort ASC, created_at ASC');
    return rows.map(FocusProfile.fromRow).toList();
  }

  Future<void> upsert(FocusProfile p) =>
      _db.db.insert('profiles', p.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> delete(String id) async {
    await _db.db.delete('profiles', where: 'id = ?', whereArgs: [id]);
    await _db.db.delete('schedules', where: 'profile_id = ?', whereArgs: [id]);
  }

  Future<void> markUsed(String id) => _db.db.rawUpdate('UPDATE profiles SET use_count = use_count + 1 WHERE id = ?', [id]);

  /// Seeds the preset profiles once. Apps are left empty on purpose: the
  /// user picks them (FocusNet only suggests apps that are actually installed).
  Future<void> seedPresetsIfEmpty() async {
    final count = Sqflite.firstIntValue(await _db.db.rawQuery('SELECT COUNT(*) FROM profiles')) ?? 0;
    if (count > 0) return;
    final now = DateTime.now();
    final presets = <(String, String, ProfileIcon, Duration?)>[
      ('preset-meeting', 'Meeting', ProfileIcon.meeting, const Duration(minutes: 30)),
      ('preset-work', 'Work', ProfileIcon.work, const Duration(hours: 2)),
      ('preset-study', 'Study', ProfileIcon.study, const Duration(hours: 1)),
      ('preset-deep', 'Deep focus', ProfileIcon.deep, const Duration(minutes: 45)),
      ('preset-sleep', 'Sleep', ProfileIcon.sleep, const Duration(hours: 8)),
      ('preset-personal', 'Personal time', ProfileIcon.personal, const Duration(hours: 1)),
    ];
    final batch = _db.db.batch();
    var i = 0;
    for (final (id, name, icon, d) in presets) {
      batch.insert('profiles', {
        ...FocusProfile(
          id: id,
          name: name,
          icon: icon,
          selectedAppIds: const [],
          duration: d,
          restrictionMode: RestrictionMode.blocklist,
          notificationManagementEnabled: false,
          isPreset: true,
          createdAt: now,
          updatedAt: now,
        ).toRow(),
        'sort': i++,
      });
    }
    await batch.commit(noResult: true);
  }
}

class HistoryRepository {
  HistoryRepository(this._db);
  final FocusDatabase _db;

  Future<void> insertAll(Iterable<SessionRecord> records) async {
    final batch = _db.db.batch();
    for (final r in records) {
      batch.insert('sessions', r.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<SessionRecord>> since(DateTime from) async {
    final rows = await _db.db.query(
      'sessions',
      where: 'ended_at >= ?',
      whereArgs: [from.millisecondsSinceEpoch],
      orderBy: 'started_at DESC',
    );
    return rows.map(SessionRecord.fromRow).toList();
  }

  Future<int> clear() => _db.db.delete('sessions');
}

class ScheduleRepository {
  ScheduleRepository(this._db);
  final FocusDatabase _db;

  Future<List<FocusSchedule>> all() async =>
      (await _db.db.query('schedules', orderBy: 'start_min ASC')).map(FocusSchedule.fromRow).toList();

  Future<void> upsert(FocusSchedule s) =>
      _db.db.insert('schedules', s.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> delete(String id) => _db.db.delete('schedules', where: 'id = ?', whereArgs: [id]);
}

class SettingsRepository {
  SettingsRepository(this._prefs);
  final SharedPreferences _prefs;

  /// Whether FocusNet already offered Notification access after a session start.
  bool get notificationAccessAsked => _prefs.getBool('notif_access_asked') ?? false;
  Future<void> setNotificationAccessAsked() => _prefs.setBool('notif_access_asked', true);

  AppSettings load() => AppSettings(
        themeMode: ThemeMode.values.firstWhere(
          (m) => m.name == _prefs.getString('theme'),
          orElse: () => ThemeMode.system,
        ),
        defaultFocusDuration: Duration(minutes: _prefs.getInt('default_minutes') ?? 30),
        // 'hide_notifs' replaces 'notif_default': older builds stored false there as
        // soon as any setting changed, which silently turned hiding off.
        notificationManagementByDefault: _prefs.getBool('hide_notifs') ?? true,
        onboardingCompleted: _prefs.getBool('onboarded') ?? false,
        hapticsEnabled: _prefs.getBool('haptics') ?? true,
        silenceDuringSessions: _prefs.getBool('silence_sessions') ?? true,
      );

  List<String> manualSelection() => _prefs.getStringList('manual_apps') ?? const [];
  Future<void> saveManualSelection(List<String> apps) => _prefs.setStringList('manual_apps', apps);

  Future<void> save(AppSettings s) async {
    await _prefs.setString('theme', s.themeMode.name);
    await _prefs.setInt('default_minutes', s.defaultFocusDuration.inMinutes);
    await _prefs.setBool('hide_notifs', s.notificationManagementByDefault);
    await _prefs.setBool('onboarded', s.onboardingCompleted);
    await _prefs.setBool('haptics', s.hapticsEnabled);
    await _prefs.setBool('silence_sessions', s.silenceDuringSessions);
  }
}
