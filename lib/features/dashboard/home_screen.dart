import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/models.dart';
import '../../domain/focus_stats.dart';
import '../focus/session_controller.dart';
import '../focus/start_flow.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _profileId;
  Duration? _duration;
  bool _durationTouched = false;
  bool _busy = false;

  FocusProfile? _selected(List<FocusProfile> profiles) {
    if (profiles.isEmpty) return null;
    return profiles.where((p) => p.id == _profileId).firstOrNull ??
        ([...profiles]..sort((a, b) => b.useCount.compareTo(a.useCount))).first;
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(restrictionStatusProvider);
    final profiles = ref.watch(profilesProvider).value ?? const <FocusProfile>[];
    final stats = ref.watch(statsProvider);
    final now = DateTime.now();
    final profile = _selected(profiles);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await ref.read(restrictionStatusProvider.notifier).refresh();
            ref.invalidate(historyProvider);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                child: Text(
                  '${greeting(now)}, ${DateFormat.MMMMEEEEd().format(now)}',
                  style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
                child: Text('Protect your focus.', style: context.type.headlineLarge),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: status.hasSession
                    ? _ActiveHero(status: status)
                    : _IdleHero(
                        profiles: profiles,
                        profile: profile,
                        duration: _durationTouched ? _duration : profile?.duration,
                        busy: _busy,
                        onProfile: (p) => setState(() {
                          _profileId = p.id;
                          _durationTouched = false;
                        }),
                        onDuration: (d) => setState(() {
                          _duration = d;
                          _durationTouched = true;
                        }),
                        onStart: profile == null ? null : () => _start(profile),
                        lastEndReason: status.lastEndReason,
                      ),
              ),
              if (stats != null) _TodayStrip(stats: stats),
              _FrequentProfiles(profiles: profiles, active: status.hasSession),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: context.fn.blocked),
                  icon: const Icon(Icons.wifi_rounded, size: 20),
                  label: const Text('Restore all internet'),
                  onPressed: () async {
                    if (!await confirmEnd(context, restoreAll: true)) return;
                    final err = await ref.read(sessionActionsProvider).restoreAll();
                    if (context.mounted) showMessage(context, err ?? 'All apps are back online.');
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _start(FocusProfile profile) async {
    if (profile.selectedAppIds.isEmpty && profile.restrictionMode == RestrictionMode.blocklist) {
      context.push('/profile/${profile.id}');
      return;
    }
    setState(() => _busy = true);
    final d = _durationTouched ? _duration : profile.duration;
    await startSessionFlow(
      context,
      ref,
      SessionDraft.fromProfile(profile, overrideDuration: d, keepIndefinite: _durationTouched && d == null),
    );
    if (mounted) setState(() => _busy = false);
  }
}

class _IdleHero extends StatelessWidget {
  const _IdleHero({
    required this.profiles,
    required this.profile,
    required this.duration,
    required this.busy,
    required this.onProfile,
    required this.onDuration,
    required this.onStart,
    this.lastEndReason,
  });

  final List<FocusProfile> profiles;
  final FocusProfile? profile;
  final Duration? duration;
  final bool busy;
  final ValueChanged<FocusProfile> onProfile;
  final ValueChanged<Duration?> onDuration;
  final VoidCallback? onStart;
  final String? lastEndReason;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final needsApps = p != null && p.selectedAppIds.isEmpty && p.restrictionMode == RestrictionMode.blocklist;
    final revoked = lastEndReason == 'vpn_revoked';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: context.fn.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: context.fn.allowed, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text('All apps are online', style: context.type.titleMedium),
            ],
          ),
          if (revoked) ...[
            const SizedBox(height: 12),
            const Notice(
              message: 'Your last session ended because another VPN started or FocusNet’s VPN was turned off.',
              tone: NoticeTone.info,
            ),
          ],
          const SizedBox(height: 18),
          Text('Mode', style: context.type.labelMedium!.copyWith(color: context.fn.inkMuted)),
          const SizedBox(height: 8),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: profiles.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final item = profiles[i];
                final selected = item.id == p?.id;
                return ChoiceChip(
                  selected: selected,
                  avatar: Icon(ProfileGlyph.iconData(item.icon), size: 18),
                  label: Text(item.name),
                  onSelected: (_) => onProfile(item),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text('Duration', style: context.type.labelMedium!.copyWith(color: context.fn.inkMuted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in DurationPresets.quick)
                ChoiceChip(
                  selected: duration == d,
                  label: Text(formatDurationShort(d)),
                  onSelected: (_) => onDuration(d),
                ),
              ChoiceChip(
                selected: duration == null,
                label: const Text('Until off'),
                onSelected: (_) => onDuration(null),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (p != null && !needsApps)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  AppIconStack(packages: p.selectedAppIds, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      p.restrictionMode == RestrictionMode.allowlist
                          ? 'Only ${plural(p.selectedAppIds.length, 'app')} stay online'
                          : '${plural(p.selectedAppIds.length, 'app')} will go offline',
                      style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted),
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: busy ? null : onStart,
              child: busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Text(needsApps
                      ? 'Choose apps for ${p.name}'
                      : duration == null
                          ? 'Start focus'
                          : 'Start ${formatDurationShort(duration)} focus'),
            ),
          ),
        ],
      ),
    );
  }
}

/// When focus is on, the hero turns into a solid indigo field. This is the
/// one bold moment in the interface.
class _ActiveHero extends ConsumerWidget {
  const _ActiveHero({required this.status});
  final RestrictionStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final on = context.fn.onHeroActive;
    final paused = status.state == EngineState.paused;
    final error = status.state == EngineState.error;
    final starting = status.state == EngineState.starting;
    final count = status.enforcedPackages.isNotEmpty ? status.enforcedPackages.length : status.selectedPackages.length;

    final headline = switch (status.state) {
      EngineState.active => '${plural(count, 'app')} offline',
      EngineState.paused => 'Paused, all apps online',
      EngineState.starting => 'Starting the firewall…',
      EngineState.error => 'Apps are not restricted',
      EngineState.idle => '',
    };

    return GestureDetector(
      onTap: () => context.push('/session'),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        decoration: BoxDecoration(
          color: error ? context.fn.blocked : (paused ? const Color(0xFF475569) : context.fn.heroActive),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FocusRing(
                  progress: status.progressAt(now),
                  size: 104,
                  stroke: 9,
                  color: on,
                  trackColor: on.withValues(alpha: 0.18),
                  child: status.isIndefinite
                      ? Icon(Icons.all_inclusive_rounded, color: on, size: 28)
                      : Text(
                          formatCountdown(status.remainingAt(now)),
                          style: context.type.titleMedium!.copyWith(color: on, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(status.sessionName ?? 'Focus', style: context.type.labelLarge!.copyWith(color: on.withValues(alpha: 0.8))),
                      const SizedBox(height: 4),
                      Text(headline, style: context.type.headlineSmall!.copyWith(color: on)),
                      const SizedBox(height: 6),
                      Text(
                        error
                            ? (status.errorMessage ?? 'FocusNet could not start the firewall.')
                            : starting
                                ? 'Waiting for Android to confirm.'
                                : status.isIndefinite
                                    ? 'Until you turn it off. Everything else stays connected.'
                                    : 'Until ${formatClock(status.endsAt!)}. Everything else stays connected.',
                        style: context.type.bodySmall!.copyWith(color: on.withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (status.enforcedPackages.isNotEmpty) ...[
              const SizedBox(height: 16),
              AppIconStack(packages: status.enforcedPackages, size: 28, max: 7, ringColor: context.fn.heroActive),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: on, side: BorderSide(color: on.withValues(alpha: 0.4))),
                    onPressed: () => context.push('/session'),
                    child: const Text('Open session'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: on, foregroundColor: context.fn.heroActive),
                    onPressed: () async {
                      if (!await confirmEnd(context)) return;
                      final err = await ref.read(sessionActionsProvider).stop();
                      if (context.mounted && err != null) showMessage(context, err);
                    },
                    child: const Text('End session'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayStrip extends StatelessWidget {
  const _TodayStrip({required this.stats});
  final FocusStats stats;

  @override
  Widget build(BuildContext context) {
    Widget cell(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: context.type.headlineSmall),
              const SizedBox(height: 2),
              Text(label, style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted)),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 4),
      child: Row(
        children: [
          cell(formatTotal(stats.today), 'focused today'),
          cell('${stats.thisWeek.inHours}h', 'this week'),
          cell('${stats.streakDays}', stats.streakDays == 1 ? 'day streak' : 'day streak'),
        ],
      ),
    );
  }
}

class _FrequentProfiles extends ConsumerWidget {
  const _FrequentProfiles({required this.profiles, required this.active});
  final List<FocusProfile> profiles;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = profiles.where((p) => p.selectedAppIds.isNotEmpty || p.restrictionMode == RestrictionMode.allowlist).toList()
      ..sort((a, b) => b.useCount.compareTo(a.useCount));
    if (ready.isEmpty || active) return const SizedBox.shrink();
    return Section(
      title: 'Quick start',
      children: [
        for (final p in ready.take(3))
          ListTile(
            leading: ProfileGlyph(p.icon, size: 40),
            title: Text(p.name),
            subtitle: Text('${formatDurationShort(p.duration)}, ${plural(p.selectedAppIds.length, 'app')}'),
            trailing: Icon(Icons.play_circle_fill_rounded, color: context.colors.primary, size: 32),
            onTap: () => startSessionFlow(context, ref, SessionDraft.fromProfile(p)),
          ),
      ],
    );
  }
}
