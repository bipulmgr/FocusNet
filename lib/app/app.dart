import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import 'router.dart';
import 'theme.dart';

class FocusNetApp extends ConsumerStatefulWidget {
  const FocusNetApp({super.key});

  @override
  ConsumerState<FocusNetApp> createState() => _FocusNetAppState();
}

class _FocusNetAppState extends ConsumerState<FocusNetApp> with WidgetsBindingObserver {
  static final _light = buildTheme(Brightness.light);
  static final _dark = buildTheme(Brightness.dark);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // The user may have changed permissions in system settings, or a
      // session may have ended while we were in the background.
      ref.invalidate(permissionsProvider);
      ref.read(restrictionStatusProvider.notifier).refresh();
      ref.read(historySyncProvider).sync();
      ref.invalidate(installedAppsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp.router(
      title: 'FocusNet',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _dark,
      themeMode: themeMode,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
