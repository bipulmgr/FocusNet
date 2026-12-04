import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/models.dart';
import 'session_controller.dart';
import 'session_form.dart';
import 'start_flow.dart';

class ProfileEditorScreen extends ConsumerStatefulWidget {
  const ProfileEditorScreen({super.key, required this.profileId});
  final String profileId;

  @override
  ConsumerState<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends ConsumerState<ProfileEditorScreen> {
  FocusProfile? _original;
  SessionConfig? _config;
  ProfileIcon _icon = ProfileIcon.custom;
  final _name = TextEditingController();
  bool _dirty = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _load(FocusProfile p) {
    _original = p;
    _icon = p.icon;
    _name.text = p.name;
    _config = SessionConfig(
      name: p.name,
      apps: [...p.selectedAppIds],
      mode: p.restrictionMode,
      duration: p.duration,
      notifications: p.notificationManagementEnabled,
    );
  }

  FocusProfile _build() {
    final c = _config!;
    return _original!.copyWith(
      name: _name.text.trim().isEmpty ? _original!.name : _name.text.trim(),
      icon: _icon,
      selectedAppIds: c.apps,
      restrictionMode: c.mode,
      duration: c.duration,
      clearDuration: c.duration == null,
      notificationManagementEnabled: c.notifications,
    );
  }

  Future<void> _save() async {
    await ref.read(profilesProvider.notifier).save(_build());
    await ref.read(schedulesProvider.notifier).pushToNative();
    setState(() => _dirty = false);
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider).value;
    if (_config == null && profiles != null) {
      final p = profiles.where((p) => p.id == widget.profileId).firstOrNull;
      if (p != null) _load(p);
    }
    final c = _config;
    if (c == null) {
      return Scaffold(
        appBar: AppBar(),
        body: profiles == null ? const Center(child: CircularProgressIndicator()) : const Center(child: Text('This mode no longer exists.')),
      );
    }
    void changed() => setState(() => _dirty = true);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _save();
        if (context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Edit mode'),
          actions: [
            TextButton(
              onPressed: _dirty
                  ? () async {
                      await _save();
                      if (context.mounted) showMessage(context, 'Saved');
                    }
                  : null,
              child: const Text('Save'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  ProfileGlyph(_icon, size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: TextField(
                      controller: _name,
                      style: context.type.titleLarge,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Mode name'),
                      onChanged: (_) => changed(),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 64,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                children: [
                  for (final i in ProfileIcon.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        button: true,
                        selected: i == _icon,
                        label: i.name,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _icon = i;
                            _dirty = true;
                          }),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: i == _icon ? context.colors.primary : Colors.transparent, width: 2),
                            ),
                            child: ProfileGlyph(i, size: 40),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SessionConfigFields(config: c, onChanged: changed),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton.icon(
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('Start ${_name.text.trim().isEmpty ? 'mode' : _name.text.trim()}'),
              onPressed: () async {
                if (_dirty) await _save();
                if (!context.mounted) return;
                await startSessionFlow(context, ref, SessionDraft.fromProfile(_build()));
              },
            ),
          ),
        ),
      ),
    );
  }
}
