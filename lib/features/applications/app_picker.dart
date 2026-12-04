import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/widgets.dart';
import '../../domain/focus_stats.dart';

/// Full-height sheet to choose apps for a profile or session (Android).
Future<List<String>?> pickApps(BuildContext context, {required List<String> initial, required RestrictionMode mode}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AppPickerSheet(initial: initial, mode: mode),
  );
}

class _AppPickerSheet extends ConsumerStatefulWidget {
  const _AppPickerSheet({required this.initial, required this.mode});
  final List<String> initial;
  final RestrictionMode mode;

  @override
  ConsumerState<_AppPickerSheet> createState() => _AppPickerSheetState();
}

class _AppPickerSheetState extends ConsumerState<_AppPickerSheet> {
  late final Set<String> _selected = widget.initial.toSet();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    final allow = widget.mode == RestrictionMode.allowlist;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(allow ? 'Apps that stay online' : 'Apps to take offline', style: context.type.headlineSmall),
                ),
                TextButton(
                  onPressed: () {
                    final list = apps.value ?? const <InstalledApp>[];
                    setState(() {
                      _selected
                        ..clear()
                        ..addAll(list.where((a) => !a.isProtected && suggestedDistractions.contains(a.packageName)).map((a) => a.packageName));
                    });
                  },
                  child: const Text('Suggest'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: const InputDecoration(hintText: 'Search apps', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          Expanded(
            child: apps.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Could not load apps: $e')),
              data: (list) {
                final visible = list
                    .where((a) => _query.isEmpty || a.displayName.toLowerCase().contains(_query) || a.packageName.contains(_query))
                    .toList();
                return ListView.builder(
                  controller: scroll,
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final a = visible[i];
                    final on = _selected.contains(a.packageName);
                    return CheckboxListTile(
                      value: a.isProtected ? (allow ? true : false) : on,
                      onChanged: a.isProtected
                          ? null
                          : (_) {
                              ref.tap(HapticKind.selection);
                              setState(() => on ? _selected.remove(a.packageName) : _selected.add(a.packageName));
                            },
                      secondary: AppIcon(packageName: a.packageName, label: a.displayName, size: 38),
                      title: Text(a.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: a.isProtected ? Text('Always online: ${a.protectionReason ?? 'protected'}') : null,
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _selected.toList()..sort()),
                  child: Text(_selected.isEmpty ? 'Done' : 'Use ${plural(_selected.length, 'app')}'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
