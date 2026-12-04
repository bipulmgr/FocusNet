import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/core/providers.dart';
import 'package:focusnet/data/models/models.dart';
import 'package:focusnet_platform/focusnet_platform.dart';

import '../support/harness.dart';

void main() {
  test('presets are seeded once and profiles round-trip', () async {
    final c = await makeContainer();
    final profiles = await c.read(profilesProvider.future);
    expect(profiles.map((p) => p.name), containsAll(['Meeting', 'Work', 'Study', 'Deep focus', 'Sleep', 'Personal time']));
    expect(profiles.every((p) => p.selectedAppIds.isEmpty), isTrue, reason: 'no hardcoded apps in presets');

    final meeting = profiles.firstWhere((p) => p.name == 'Meeting');
    await c.read(profilesProvider.notifier).save(meeting.copyWith(selectedAppIds: ['com.whatsapp'], restrictionMode: RestrictionMode.allowlist));
    final again = await c.read(profileRepoProvider).all();
    final saved = again.firstWhere((p) => p.id == meeting.id);
    expect(saved.selectedAppIds, ['com.whatsapp']);
    expect(saved.restrictionMode, RestrictionMode.allowlist);

    await c.read(profileRepoProvider).seedPresetsIfEmpty();
    expect((await c.read(profileRepoProvider).all()).length, profiles.length);
  });

  test('duplicate and delete', () async {
    final c = await makeContainer();
    final profiles = await c.read(profilesProvider.future);
    final copy = await c.read(profilesProvider.notifier).duplicate(profiles.first);
    expect(copy.isPreset, isFalse);
    expect(copy.name, endsWith('copy'));
    await c.read(profilesProvider.notifier).delete(copy.id);
    expect((await c.read(profilesProvider.future)).any((p) => p.id == copy.id), isFalse);
  });

  test('schedules are pushed to native with their profile apps', () async {
    final c = await makeContainer();
    final profiles = await c.read(profilesProvider.future);
    final work = profiles.firstWhere((p) => p.name == 'Work');
    await c.read(profilesProvider.notifier).save(work.copyWith(selectedAppIds: ['com.instagram.android']));
    await c.read(schedulesProvider.future);
    await c.read(schedulesProvider.notifier).save(const FocusSchedule(
          id: 's1',
          profileId: 'preset-work',
          selectedDays: [1, 2, 3, 4, 5],
          startMinute: 540,
          endMinute: 1020,
          timeZone: 'UTC',
          isEnabled: true,
        ));
    final fake = c.read(platformProvider) as dynamic;
    final List<NativeSchedule> pushed = fake.schedules as List<NativeSchedule>;
    expect(pushed.single.packages, ['com.instagram.android']);
    expect(pushed.single.enabled, isTrue);
  });
}
