import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focusnet_platform/focusnet_platform.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/utils/format.dart';
import 'session_controller.dart';
import 'session_form.dart';
import 'start_flow.dart';

/// "Start focus": one-off session, optionally seeded from a mode.
class SessionSetupScreen extends ConsumerStatefulWidget {
  const SessionSetupScreen({super.key, this.profileId});
  final String? profileId;

  @override
  ConsumerState<SessionSetupScreen> createState() => _SessionSetupScreenState();
}

class _SessionSetupScreenState extends ConsumerState<SessionSetupScreen> {
  final _name = TextEditingController(text: 'Focus session');
  SessionConfig? _config;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider).value;
    final settings = ref.watch(settingsProvider);
    if (_config == null && profiles != null) {
      final p = profiles.where((p) => p.id == widget.profileId).firstOrNull;
      if (p != null) _name.text = p.name;
      _config = SessionConfig(
        name: _name.text,
        apps: [...?p?.selectedAppIds],
        mode: p?.restrictionMode ?? RestrictionMode.blocklist,
        duration: p == null ? settings.defaultFocusDuration : p.duration,
        notifications: p?.notificationManagementEnabled ?? settings.notificationManagementByDefault,
      );
    }
    final c = _config;
    if (c == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final caps = ref.watch(capabilitiesProvider).value;
    final summary = [
      if (caps?.isAndroid ?? false) c.apps.isEmpty ? 'No apps chosen yet' : plural(c.apps.length, 'app'),
      c.duration == null ? 'until you end it' : 'for ${formatDurationShort(c.duration)}',
      if (c.duration != null) 'ends about ${formatClock(DateTime.now().add(c.duration!))}',
    ].join(', ');

    return Scaffold(
      appBar: AppBar(title: const Text('Start focus')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 140),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: TextField(
              controller: _name,
              style: context.type.titleLarge,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Session name'),
            ),
          ),
          SessionConfigFields(config: c, onChanged: () => setState(() {})),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: context.fn.line))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(summary, style: context.type.bodySmall!.copyWith(color: context.fn.inkMuted), textAlign: TextAlign.center),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        await startSessionFlow(
                          context,
                          ref,
                          SessionDraft(
                            name: _name.text.trim().isEmpty ? 'Focus session' : _name.text.trim(),
                            profileId: widget.profileId,
                            packages: c.apps,
                            mode: c.mode,
                            duration: c.duration,
                            notificationManagement: c.notifications,
                          ),
                        );
                        if (mounted) setState(() => _busy = false);
                      },
                child: Text(c.duration == null ? 'Start focus' : 'Start ${formatDurationShort(c.duration)} focus'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
