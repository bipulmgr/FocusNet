import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import 'session_controller.dart';
import 'start_flow.dart';

/// Focus tab: preset and custom modes, plus schedules.
class ProfilesScreen extends ConsumerWidget {
  const ProfilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider);
    final schedules = ref.watch(schedulesProvider).value ?? const [];
    return Scaffold(
      body: SafeArea(
        child: profiles.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(24),
            child: Notice(message: 'Could not load your modes. $e', tone: NoticeTone.error),
          ),
          data: (list) => ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              ScreenTitle(
                'Focus modes',
                subtitle: 'Each mode remembers its apps and timer.',
                trailing: IconButton.filledTonal(
                  tooltip: 'New mode',
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => _create(context, ref),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 156 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _ProfileTile(profile: list[i]),
                ),
              ),
              Section(
                title: 'Schedules',
                trailing: TextButton(onPressed: () => context.push('/schedules'), child: const Text('Manage')),
                children: [
                  if (schedules.isEmpty)
                    ListTile(
                      leading: const Icon(Icons.event_repeat_rounded),
                      title: const Text('Add a recurring session'),
                      subtitle: const Text('Like weekdays 9 AM to 5 PM, or every night'),
                      onTap: () => context.push('/schedules'),
                    )
                  else
                    for (final s in schedules.take(3))
                      ListTile(
                        leading: Icon(Icons.schedule_rounded, color: s.isEnabled ? context.colors.primary : context.fn.inkMuted),
                        title: Text(list.where((p) => p.id == s.profileId).firstOrNull?.name ?? 'Mode'),
                        subtitle: Text('${describeDays(s.selectedDays)}, ${formatMinuteOfDay(s.startMinute)} to ${formatMinuteOfDay(s.endMinute)}'),
                        trailing: Text(s.isEnabled ? 'On' : 'Off', style: context.type.labelMedium),
                        onTap: () => context.push('/schedules'),
                      ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final now = DateTime.now();
    final p = FocusProfile(
      id: newId('profile'),
      name: 'New mode',
      icon: ProfileIcon.custom,
      selectedAppIds: const [],
      duration: ref.read(settingsProvider).defaultFocusDuration,
      restrictionMode: RestrictionMode.blocklist,
      notificationManagementEnabled: ref.read(settingsProvider).notificationManagementByDefault,
      isPreset: false,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(profilesProvider.notifier).save(p);
    if (context.mounted) context.push('/profile/${p.id}');
  }
}

class _ProfileTile extends ConsumerWidget {
  const _ProfileTile({required this.profile});
  final FocusProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final ready = p.selectedAppIds.isNotEmpty || p.restrictionMode == RestrictionMode.allowlist;
    final active = ref.watch(restrictionStatusProvider.select((s) => s.hasSession && s.profileId == p.id));
    return Material(
      color: active ? context.colors.primaryContainer : context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: active ? context.colors.primary : context.fn.line, width: active ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/profile/${p.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProfileGlyph(p.icon, size: 42),
                  const Spacer(),
                  _ProfileMenu(profile: p),
                ],
              ),
              const Spacer(),
              Text(p.name, style: context.type.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ready ? '${formatDurationShort(p.duration)}, ${plural(p.selectedAppIds.length, 'app')}' : 'Choose apps',
                      style: context.type.bodySmall!.copyWith(color: ready ? context.fn.inkMuted : context.colors.primary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (ready && !active)
                    IconButton(
                      tooltip: 'Start ${p.name}',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.play_arrow_rounded, color: context.colors.primary),
                      onPressed: () => startSessionFlow(context, ref, SessionDraft.fromProfile(p)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileMenu extends ConsumerWidget {
  const _ProfileMenu({required this.profile});
  final FocusProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'More for ${profile.name}',
      icon: Icon(Icons.more_horiz_rounded, color: context.fn.inkMuted),
      onSelected: (v) async {
        final ctl = ref.read(profilesProvider.notifier);
        switch (v) {
          case 'edit':
            context.push('/profile/${profile.id}');
          case 'custom':
            context.push('/start?profile=${profile.id}');
          case 'duplicate':
            final copy = await ctl.duplicate(profile);
            if (context.mounted) context.push('/profile/${copy.id}');
          case 'delete':
            await ctl.delete(profile.id);
            if (context.mounted) showMessage(context, 'Deleted ${profile.name}');
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        const PopupMenuItem(value: 'custom', child: Text('Start with changes…')),
        const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }
}
