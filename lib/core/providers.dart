import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../data/local/database.dart';
import '../data/models/models.dart';
import '../data/repositories/repositories.dart';
import '../domain/focus_stats.dart';

// ------------------------------------------------------------ infrastructure

/// Overridden in `main()` (and with a fake in tests).
final platformProvider = Provider<FocusNetPlatform>((ref) => MethodChannelFocusNetPlatform());
final databaseProvider = Provider<FocusDatabase>((ref) => throw UnimplementedError('override in main'));
final settingsRepoProvider = Provider<SettingsRepository>((ref) => throw UnimplementedError('override in main'));

final profileRepoProvider = Provider((ref) => ProfileRepository(ref.watch(databaseProvider)));
final historyRepoProvider = Provider((ref) => HistoryRepository(ref.watch(databaseProvider)));
final scheduleRepoProvider = Provider((ref) => ScheduleRepository(ref.watch(databaseProvider)));

// ------------------------------------------------------------------ settings

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(settingsRepoProvider).load();

  Future<void> update(AppSettings Function(AppSettings) change) async {
    final before = state;
    state = change(state);
    await ref.read(settingsRepoProvider).save(state);
    if (before.silenceDuringSessions != state.silenceDuringSessions) {
      await ref.read(platformProvider).setSilenceDuringSessions(state.silenceDuringSessions).catchError((Object _) {});
    }
  }

  Future<void> setTheme(ThemeMode m) => update((s) => s.copyWith(themeMode: m));
  Future<void> completeOnboarding() => update((s) => s.copyWith(onboardingCompleted: true));
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

enum HapticKind { light, medium, selection }

extension WidgetRefHaptics on WidgetRef {
  /// Subtle haptic feedback, respecting the user's setting.
  void tap([HapticKind kind = HapticKind.light]) {
    if (!read(settingsProvider).hapticsEnabled) return;
    switch (kind) {
      case HapticKind.light:
        HapticFeedback.lightImpact();
      case HapticKind.medium:
        HapticFeedback.mediumImpact();
      case HapticKind.selection:
        HapticFeedback.selectionClick();
    }
  }
}

// ------------------------------------------------------------ native status

final capabilitiesProvider = FutureProvider<PlatformCapabilities>(
  (ref) => ref.watch(platformProvider).getPlatformCapabilities(),
);

/// Re-read on demand (e.g. when the app resumes after a settings screen).
final permissionsProvider = FutureProvider<PermissionSnapshot>(
  (ref) => ref.watch(platformProvider).getPermissionStatus(),
);

/// The native engine's actual state. Seeded with a direct read, then kept
/// current by native events.
class RestrictionStatusController extends Notifier<RestrictionStatus> {
  StreamSubscription<RestrictionStatus>? _sub;

  @override
  RestrictionStatus build() {
    final platform = ref.watch(platformProvider);
    _sub?.cancel();
    _sub = platform.statusUpdates.listen(_apply, onError: (_) {});
    ref.onDispose(() => _sub?.cancel());
    unawaited(refresh());
    return RestrictionStatus.idle;
  }

  void _apply(RestrictionStatus s) {
    final previous = state;
    state = s;
    if (previous.hasSession && !s.hasSession) {
      // A session just ended (expired, stopped, revoked): import its record.
      unawaited(ref.read(historySyncProvider).sync());
    }
  }

  Future<void> refresh() async {
    try {
      _apply(await ref.read(platformProvider).getRestrictionStatus());
    } catch (_) {
      // Keep the last confirmed status; never invent one.
    }
  }

  void set(RestrictionStatus s) => _apply(s);
}

final restrictionStatusProvider =
    NotifierProvider<RestrictionStatusController, RestrictionStatus>(RestrictionStatusController.new);

/// Ticks once a second while something on screen needs a live countdown.
final clockProvider = StreamProvider.autoDispose<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});

// ---------------------------------------------------------------------- apps

final includeSystemAppsProvider = NotifierProvider<_BoolFlag, bool>(_BoolFlag.new);

class _BoolFlag extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final installedAppsProvider = FutureProvider<List<InstalledApp>>((ref) async {
  final caps = await ref.watch(capabilitiesProvider.future);
  if (!caps.supportsAppDiscovery) return const [];
  return ref.watch(platformProvider).getInstalledApplications(includeSystem: ref.watch(includeSystemAppsProvider));
});

/// Package → display name for every app we have seen (for history labels).
final appNamesProvider = Provider<Map<String, String>>((ref) {
  final apps = ref.watch(installedAppsProvider).value ?? const [];
  return {for (final a in apps) a.packageName: a.displayName};
});

/// Small LRU cache so icons are decoded lazily and only once.
class IconCache {
  IconCache(this._platform);
  final FocusNetPlatform _platform;
  final _cache = <String, Future<Uint8List?>>{};
  static const _max = 200;

  Future<Uint8List?> get(String pkg) {
    final hit = _cache.remove(pkg);
    if (hit != null) {
      _cache[pkg] = hit;
      return hit;
    }
    final f = _platform.getAppIcon(pkg).catchError((Object _) => null);
    _cache[pkg] = f;
    if (_cache.length > _max) _cache.remove(_cache.keys.first);
    return f;
  }
}

final iconCacheProvider = Provider((ref) => IconCache(ref.watch(platformProvider)));

// ------------------------------------------------------------------ profiles

class ProfilesController extends AsyncNotifier<List<FocusProfile>> {
  @override
  Future<List<FocusProfile>> build() async {
    final repo = ref.watch(profileRepoProvider);
    await repo.seedPresetsIfEmpty();
    return repo.all();
  }

  Future<void> save(FocusProfile p) async {
    await ref.read(profileRepoProvider).upsert(p.copyWith(updatedAt: DateTime.now()));
    ref.invalidateSelf();
    await future;
  }

  Future<FocusProfile> duplicate(FocusProfile p) async {
    final now = DateTime.now();
    final copy = p.copyWith(id: newId('profile'), name: '${p.name} copy', isPreset: false, createdAt: now, updatedAt: now, useCount: 0);
    await save(copy);
    return copy;
  }

  Future<void> delete(String id) async {
    await ref.read(profileRepoProvider).delete(id);
    ref.invalidateSelf();
    await future;
    await ref.read(schedulesProvider.notifier).pushToNative();
  }
}

final profilesProvider = AsyncNotifierProvider<ProfilesController, List<FocusProfile>>(ProfilesController.new);

// ------------------------------------------------------------------- history

class HistorySync {
  HistorySync(this.ref);
  final Ref ref;
  Future<void>? _inFlight;

  /// Moves finished sessions from the native queue into SQLite.
  Future<void> sync() => _inFlight ??= _run().whenComplete(() => _inFlight = null);

  Future<void> _run() async {
    try {
      final entries = await ref.read(platformProvider).drainHistory();
      if (entries.isNotEmpty) {
        await ref.read(historyRepoProvider).insertAll(entries.map(SessionRecord.fromNative));
        ref.invalidate(historyProvider);
      }
    } catch (_) {
      // Entries stay queued natively and are retried next time.
    }
  }
}

final historySyncProvider = Provider((ref) => HistorySync(ref));

final historyProvider = FutureProvider<List<SessionRecord>>((ref) async {
  await ref.read(historySyncProvider).sync();
  final now = DateTime.now();
  return ref.watch(historyRepoProvider).since(DateTime(now.year, now.month, now.day - 60));
});

final statsProvider = Provider<FocusStats?>((ref) {
  final records = ref.watch(historyProvider).value;
  if (records == null) return null;
  return FocusStats.compute(records, DateTime.now());
});

// ----------------------------------------------------------------- schedules

class SchedulesController extends AsyncNotifier<List<FocusSchedule>> {
  @override
  Future<List<FocusSchedule>> build() => ref.watch(scheduleRepoProvider).all();

  Future<void> save(FocusSchedule s) async {
    await ref.read(scheduleRepoProvider).upsert(s);
    ref.invalidateSelf();
    await future;
    await pushToNative();
  }

  Future<void> delete(String id) async {
    await ref.read(scheduleRepoProvider).delete(id);
    await ref.read(platformProvider).cancelScheduledSession(id).catchError((Object _) {});
    ref.invalidateSelf();
    await future;
    await pushToNative();
  }

  /// Hands every schedule (with its profile's current apps) to the native
  /// layer, which owns the alarms.
  Future<void> pushToNative() async {
    final schedules = await ref.read(scheduleRepoProvider).all();
    final profiles = {for (final p in await ref.read(profileRepoProvider).all()) p.id: p};
    final native = <NativeSchedule>[];
    for (final s in schedules) {
      final p = profiles[s.profileId];
      if (p == null) continue;
      native.add(NativeSchedule(
        id: s.id,
        name: p.name,
        profileId: p.id,
        weekdays: s.selectedDays,
        startMinute: s.startMinute,
        endMinute: s.endMinute,
        packages: p.selectedAppIds,
        mode: p.restrictionMode,
        enabled: s.isEnabled && (p.selectedAppIds.isNotEmpty || p.restrictionMode == RestrictionMode.allowlist),
        // Same app-wide setting as manual sessions (see SessionController).
        notificationManagement: ref.read(settingsProvider).notificationManagementByDefault,
      ));
    }
    try {
      await ref.read(platformProvider).scheduleFocusSessions(native);
    } on FocusPlatformException {
      // Unsupported platform: schedules stay stored but inactive.
    }
  }
}

final schedulesProvider = AsyncNotifierProvider<SchedulesController, List<FocusSchedule>>(SchedulesController.new);
