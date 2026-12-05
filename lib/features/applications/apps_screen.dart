import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../domain/focus_stats.dart';
import '../focus/session_controller.dart';
import '../focus/start_flow.dart';

enum AppFilter { all, offline, online }

/// Manual selection on the Apps tab, persisted between launches.
class ManualSelection extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref.watch(settingsRepoProvider).manualSelection().toSet();

  void toggle(String pkg) => _set(state.contains(pkg) ? ({...state}..remove(pkg)) : {...state, pkg});
  void setAll(Iterable<String> pkgs) => _set(pkgs.toSet());
  void clear() => _set({});

  void _set(Set<String> next) {
    state = next;
    ref.read(settingsRepoProvider).saveManualSelection(next.toList());
  }
}

final manualSelectionProvider = NotifierProvider<ManualSelection, Set<String>>(ManualSelection.new);

class AppsScreen extends ConsumerWidget {
  const AppsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(capabilitiesProvider);
    return Scaffold(
      body: SafeArea(
        child: caps.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not read device capabilities.\n$e')),
          data: (c) {
            if (c.isIOS) return const _IosShieldPanel();
            if (!c.supportsAppDiscovery) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Notice(message: 'App control runs on Android 10 and newer, and on iPhone with iOS 16 and newer.', tone: NoticeTone.info),
              );
            }
            return const _AndroidApps();
          },
        ),
      ),
    );
  }
}

class _AndroidApps extends ConsumerStatefulWidget {
  const _AndroidApps();

  @override
  ConsumerState<_AndroidApps> createState() => _AndroidAppsState();
}

class _AndroidAppsState extends ConsumerState<_AndroidApps> {
  final _search = TextEditingController();
  String _query = '';
  AppFilter _filter = AppFilter.all;
  Duration? _duration = const Duration(minutes: 30);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    final status = ref.watch(restrictionStatusProvider);
    final selection = ref.watch(manualSelectionProvider);
    final includeSystem = ref.watch(includeSystemAppsProvider);
    final live = status.state == EngineState.active && status.mode == RestrictionMode.blocklist;
    final enforced = status.enforcedPackages.toSet();

    bool isOffline(InstalledApp a) => status.state == EngineState.active && enforced.contains(a.packageName);

    return Column(
      children: [
        ScreenTitle(
          'Apps',
          subtitle: live ? 'Switches show what is offline right now.' : 'Pick apps to take offline.',
          trailing: PopupMenuButton<String>(
            tooltip: 'Selection',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) {
              final list = apps.value ?? const <InstalledApp>[];
              final eligible = list.where((a) => !a.isProtected).map((a) => a.packageName);
              switch (v) {
                case 'all':
                  ref.read(manualSelectionProvider.notifier).setAll(eligible);
                case 'none':
                  ref.read(manualSelectionProvider.notifier).clear();
                case 'suggest':
                  ref.read(manualSelectionProvider.notifier).setAll(eligible.where(suggestedDistractions.contains));
                case 'system':
                  ref.read(includeSystemAppsProvider.notifier).set(!includeSystem);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'suggest', child: Text('Select common distractions')),
              const PopupMenuItem(value: 'all', child: Text('Select all')),
              const PopupMenuItem(value: 'none', child: Text('Deselect all')),
              CheckedPopupMenuItem(value: 'system', checked: includeSystem, child: const Text('Show system apps')),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search apps',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() {
                        _search.clear();
                        _query = '';
                      }),
                    ),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              for (final f in AppFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    selected: _filter == f,
                    label: Text(switch (f) {
                      AppFilter.all => 'All',
                      AppFilter.offline => live ? 'Offline' : 'Selected',
                      AppFilter.online => live ? 'Online' : 'Not selected',
                    }),
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: apps.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(24),
              child: Notice(
                message: 'Could not load your apps. $e',
                tone: NoticeTone.error,
                action: 'Retry',
                onAction: () => ref.invalidate(installedAppsProvider),
              ),
            ),
            data: (list) {
              final visible = list.where((a) {
                if (_query.isNotEmpty &&
                    !a.displayName.toLowerCase().contains(_query) &&
                    !a.packageName.toLowerCase().contains(_query)) {
                  return false;
                }
                final marked = live ? isOffline(a) : selection.contains(a.packageName);
                return switch (_filter) {
                  AppFilter.all => true,
                  AppFilter.offline => marked,
                  AppFilter.online => !marked,
                };
              }).toList();
              if (visible.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      _query.isNotEmpty ? 'No apps match “$_query”.' : 'Nothing here yet.',
                      style: context.type.bodyMedium!.copyWith(color: context.fn.inkMuted),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final a = visible[i];
                  return _AppRow(
                    app: a,
                    live: live,
                    offline: isOffline(a),
                    selected: selection.contains(a.packageName),
                    sessionActive: status.hasSession,
                    onToggle: () => _toggle(a, live, enforced),
                  );
                },
              );
            },
          ),
        ),
        if (!status.hasSession && selection.isNotEmpty) _StartBar(
          count: selection.length,
          duration: _duration,
          onDuration: (d) => setState(() => _duration = d),
          onStart: () => startSessionFlow(
            context,
            ref,
            SessionDraft(
              name: 'Manual focus',
              packages: selection.toList(),
              mode: RestrictionMode.blocklist,
              duration: _duration,
              notificationManagement: ref.read(settingsProvider).notificationManagementByDefault,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _toggle(InstalledApp a, bool live, Set<String> enforced) async {
    if (a.isProtected) return;
    ref.tap(HapticKind.selection);
    if (live) {
      final next = enforced.contains(a.packageName)
          ? (enforced.toList()..remove(a.packageName))
          : [...enforced, a.packageName];
      final err = await ref.read(sessionActionsProvider).updateApps(next);
      if (err != null && mounted) showMessage(context, err);
    } else {
      ref.read(manualSelectionProvider.notifier).toggle(a.packageName);
    }
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({
    required this.app,
    required this.live,
    required this.offline,
    required this.selected,
    required this.sessionActive,
    required this.onToggle,
  });

  final InstalledApp app;
  final bool live;
  final bool offline;
  final bool selected;
  final bool sessionActive;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final protected = app.isProtected;
    final net = protected ? NetState.unavailable : (offline ? NetState.blocked : NetState.allowed);
    final Widget control;
    if (protected) {
      control = Tooltip(message: app.protectionReason ?? 'Always online', child: Icon(Icons.lock_outline_rounded, color: context.fn.unavailable));
    } else if (live) {
      control = Switch(
        value: !offline,
        activeTrackColor: context.fn.allowed,
        inactiveTrackColor: context.fn.blocked.withValues(alpha: 0.85),
        onChanged: (_) => onToggle(),
      );
    } else {
      control = Switch(value: selected, onChanged: sessionActive ? null : (_) => onToggle());
    }
    return MergeSemantics(
      child: ListTile(
        onTap: protected || (sessionActive && !live) ? null : onToggle,
        leading: AppIcon(packageName: app.packageName, label: app.displayName, size: 42, dimmed: offline),
        title: Text(app.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            children: [
              NetStatusLabel(net),
              if (protected && app.protectionReason != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    app.protectionReason!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.labelSmall!.copyWith(color: context.fn.inkMuted),
                  ),
                ),
              ],
            ],
          ),
        ),
        trailing: control,
      ),
    );
  }
}

class _StartBar extends StatelessWidget {
  const _StartBar({required this.count, required this.duration, required this.onDuration, required this.onStart});
  final int count;
  final Duration? duration;
  final ValueChanged<Duration?> onDuration;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.fn.line)),
      ),
      child: Row(
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<Duration?>(
              value: duration,
              borderRadius: BorderRadius.circular(16),
              items: [
                for (final d in DurationPresets.all) DropdownMenuItem(value: d, child: Text(formatDurationShort(d))),
                const DropdownMenuItem(value: null, child: Text('Until off')),
              ],
              onChanged: onDuration,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: onStart,
              child: Text('Take ${plural(count, 'app')} offline', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}

/// iOS: Apple does not expose installed apps or per-app internet control.
/// The honest equivalent is Screen Time shielding via the system picker.
class _IosShieldPanel extends ConsumerStatefulWidget {
  const _IosShieldPanel();

  @override
  ConsumerState<_IosShieldPanel> createState() => _IosShieldPanelState();
}

class _IosShieldPanelState extends ConsumerState<_IosShieldPanel> {
  NativePickerResult? _picked;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(restrictionStatusProvider);
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        const ScreenTitle('Shield apps', subtitle: 'Uses Apple Screen Time. Apps you pick open to a FocusNet screen while you focus.'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Notice(
            tone: NoticeTone.info,
            message: 'iPhone does not let apps turn off another app’s internet. Shielded apps can’t be opened during a session, '
                'but they may still receive notifications. Use iOS Focus to silence those.',
          ),
        ),
        Section(
          children: [
            ListTile(
              leading: const Icon(Icons.apps_rounded),
              title: const Text('Choose apps and categories'),
              subtitle: Text(
                _picked == null
                    ? 'Opens Apple’s app picker'
                    : '${plural(_picked!.applicationCount, 'app')}, ${plural(_picked!.categoryCount, 'category', 'categories')}, '
                        '${plural(_picked!.webDomainCount, 'website')}',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                try {
                  final r = await ref.read(platformProvider).openNativeApplicationPicker();
                  if (mounted) setState(() => _picked = r);
                } on FocusPlatformException catch (e) {
                  if (context.mounted) showMessage(context, e.message);
                }
              },
            ),
          ],
        ),
        if (!status.hasSession)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: FilledButton(
              onPressed: _picked == null || _picked!.total == 0
                  ? null
                  : () => startSessionFlow(
                        context,
                        ref,
                        SessionDraft(
                          name: 'Shield',
                          packages: const [],
                          mode: RestrictionMode.blocklist,
                          duration: ref.read(settingsProvider).defaultFocusDuration,
                          notificationManagement: false,
                        ),
                      ),
              child: Text('Shield for ${formatDurationShort(ref.watch(settingsProvider).defaultFocusDuration)}'),
            ),
          ),
      ],
    );
  }
}
