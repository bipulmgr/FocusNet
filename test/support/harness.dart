import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusnet/core/providers.dart';
import 'package:focusnet/data/local/database.dart';
import 'package:focusnet/data/repositories/repositories.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_platform.dart';

bool _fontsLoaded = false;

/// Loads the bundled fonts so screenshots render real type, not boxes.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  for (final (family, file) in [('Bricolage', 'BricolageGrotesque.ttf'), ('Figtree', 'Figtree.ttf')]) {
    final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(File('assets/fonts/$file').readAsBytesSync())));
    await loader.load();
  }
  final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? '/opt/sdk/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
  _fontsLoaded = true;
}

Future<ProviderContainer> makeContainer({
  FakeFocusNetPlatform? platform,
  Map<String, Object> prefs = const {'onboarded': true},
}) async {
  sqfliteFfiInit();
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final db = await FocusDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  final c = ProviderContainer(overrides: [
    platformProvider.overrideWithValue(platform ?? FakeFocusNetPlatform()),
    databaseProvider.overrideWithValue(db),
    settingsRepoProvider.overrideWithValue(SettingsRepository(sp)),
  ]);
  addTearDown(c.dispose);
  return c;
}
