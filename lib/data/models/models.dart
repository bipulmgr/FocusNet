import 'dart:convert';

import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

/// Icons for profiles are stored as stable keys, resolved to glyphs in the UI.
enum ProfileIcon { meeting, work, study, sleep, personal, deep, custom, reading, workout, commute }

class FocusProfile {
  const FocusProfile({
    required this.id,
    required this.name,
    required this.icon,
    required this.selectedAppIds,
    required this.duration,
    required this.restrictionMode,
    required this.notificationManagementEnabled,
    required this.isPreset,
    required this.createdAt,
    required this.updatedAt,
    this.useCount = 0,
  });

  final String id;
  final String name;
  final ProfileIcon icon;
  final List<String> selectedAppIds;

  /// Null = until turned off.
  final Duration? duration;
  final RestrictionMode restrictionMode;
  final bool notificationManagementEnabled;
  final bool isPreset;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int useCount;

  int? get durationInSeconds => duration?.inSeconds;

  FocusProfile copyWith({
    String? id,
    String? name,
    ProfileIcon? icon,
    List<String>? selectedAppIds,
    Duration? duration,
    bool clearDuration = false,
    RestrictionMode? restrictionMode,
    bool? notificationManagementEnabled,
    bool? isPreset,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? useCount,
  }) =>
      FocusProfile(
        id: id ?? this.id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        selectedAppIds: selectedAppIds ?? this.selectedAppIds,
        duration: clearDuration ? null : (duration ?? this.duration),
        restrictionMode: restrictionMode ?? this.restrictionMode,
        notificationManagementEnabled: notificationManagementEnabled ?? this.notificationManagementEnabled,
        isPreset: isPreset ?? this.isPreset,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        useCount: useCount ?? this.useCount,
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'name': name,
        'icon': icon.name,
        'apps': jsonEncode(selectedAppIds),
        'duration_s': duration?.inSeconds,
        'mode': restrictionMode.name,
        'notif': notificationManagementEnabled ? 1 : 0,
        'preset': isPreset ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'use_count': useCount,
      };

  factory FocusProfile.fromRow(Map<String, Object?> r) => FocusProfile(
        id: r['id'] as String,
        name: r['name'] as String,
        icon: ProfileIcon.values.firstWhere((i) => i.name == r['icon'], orElse: () => ProfileIcon.custom),
        selectedAppIds: (jsonDecode(r['apps'] as String? ?? '[]') as List).cast<String>(),
        duration: r['duration_s'] == null ? null : Duration(seconds: r['duration_s'] as int),
        restrictionMode: RestrictionMode.parse(r['mode']),
        notificationManagementEnabled: r['notif'] == 1,
        isPreset: r['preset'] == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
        useCount: (r['use_count'] as int?) ?? 0,
      );
}

/// A recorded, finished focus session (local history).
class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.endedAt,
    required this.focused,
    required this.packages,
    required this.endReason,
    this.profileId,
    this.planned,
  });

  final String id;
  final String name;
  final String? profileId;
  final DateTime startedAt;
  final DateTime endedAt;
  final Duration focused;
  final Duration? planned;
  final List<String> packages;
  final String endReason;

  bool get completed => endReason == 'expired' || endReason == 'schedule_end';

  factory SessionRecord.fromNative(NativeHistoryEntry e) => SessionRecord(
        id: e.sessionId,
        name: e.name,
        profileId: e.profileId,
        startedAt: e.startedAt,
        endedAt: e.endedAt,
        focused: e.focused,
        planned: e.plannedDuration,
        packages: e.packages,
        endReason: e.endReason,
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'name': name,
        'profile_id': profileId,
        'started_at': startedAt.millisecondsSinceEpoch,
        'ended_at': endedAt.millisecondsSinceEpoch,
        'focused_ms': focused.inMilliseconds,
        'planned_ms': planned?.inMilliseconds,
        'packages': jsonEncode(packages),
        'end_reason': endReason,
      };

  factory SessionRecord.fromRow(Map<String, Object?> r) => SessionRecord(
        id: r['id'] as String,
        name: r['name'] as String,
        profileId: r['profile_id'] as String?,
        startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
        endedAt: DateTime.fromMillisecondsSinceEpoch(r['ended_at'] as int),
        focused: Duration(milliseconds: r['focused_ms'] as int),
        planned: r['planned_ms'] == null ? null : Duration(milliseconds: r['planned_ms'] as int),
        packages: (jsonDecode(r['packages'] as String? ?? '[]') as List).cast<String>(),
        endReason: r['end_reason'] as String,
      );
}

class FocusSchedule {
  const FocusSchedule({
    required this.id,
    required this.profileId,
    required this.selectedDays,
    required this.startMinute,
    required this.endMinute,
    required this.timeZone,
    required this.isEnabled,
  });

  final String id;
  final String profileId;

  /// ISO weekdays 1 (Mon) … 7 (Sun).
  final List<int> selectedDays;
  final int startMinute;
  final int endMinute;

  /// IANA-ish name of the zone the schedule was created in (informational:
  /// schedules follow the device's current wall clock, like an alarm clock).
  final String timeZone;
  final bool isEnabled;

  bool get isOvernight => endMinute <= startMinute;

  FocusSchedule copyWith({List<int>? selectedDays, int? startMinute, int? endMinute, bool? isEnabled, String? profileId}) =>
      FocusSchedule(
        id: id,
        profileId: profileId ?? this.profileId,
        selectedDays: selectedDays ?? this.selectedDays,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
        timeZone: timeZone,
        isEnabled: isEnabled ?? this.isEnabled,
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'profile_id': profileId,
        'days': jsonEncode(selectedDays),
        'start_min': startMinute,
        'end_min': endMinute,
        'tz': timeZone,
        'enabled': isEnabled ? 1 : 0,
      };

  factory FocusSchedule.fromRow(Map<String, Object?> r) => FocusSchedule(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        selectedDays: (jsonDecode(r['days'] as String) as List).cast<int>(),
        startMinute: r['start_min'] as int,
        endMinute: r['end_min'] as int,
        timeZone: r['tz'] as String? ?? '',
        isEnabled: r['enabled'] == 1,
      );
}

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.defaultFocusDuration = const Duration(minutes: 30),
    this.notificationManagementByDefault = true,
    this.onboardingCompleted = false,
    this.hapticsEnabled = true,
    this.silenceDuringSessions = true,
  });

  final ThemeMode themeMode;
  final Duration defaultFocusDuration;
  final bool notificationManagementByDefault;
  final bool onboardingCompleted;
  final bool hapticsEnabled;

  /// Android: put the phone in Silent while apps are offline, so offline
  /// apps' own call ringtones (delivered through Google's push) stay quiet.
  final bool silenceDuringSessions;

  AppSettings copyWith({
    ThemeMode? themeMode,
    Duration? defaultFocusDuration,
    bool? notificationManagementByDefault,
    bool? onboardingCompleted,
    bool? hapticsEnabled,
    bool? silenceDuringSessions,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        defaultFocusDuration: defaultFocusDuration ?? this.defaultFocusDuration,
        notificationManagementByDefault: notificationManagementByDefault ?? this.notificationManagementByDefault,
        onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
        hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
        silenceDuringSessions: silenceDuringSessions ?? this.silenceDuringSessions,
      );
}
