import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/storage/prefs_service.dart';
import 'core/theme/app_theme.dart';
import 'providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppTheme.xuanPaperSurface,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // Preload all persisted user settings before rendering the first frame
  // so WebDAV / AI / Lyric configs are immediately populated and never overwritten by defaults.
  final prefs = PrefsService();
  final initialWebDav = await prefs.loadWebDavConfig();
  final initialAi = await prefs.loadAiConfig();
  final initialLyricStyle = await prefs.loadLyricStyle();
  final initialSources = await prefs.loadOnlineSources();
  final initialUpdate = await prefs.loadUpdateConfig();

  runApp(
    ProviderScope(
      overrides: [
        initialWebDavConfigProvider.overrideWithValue(initialWebDav),
        initialAiConfigProvider.overrideWithValue(initialAi),
        initialLyricStyleProvider.overrideWithValue(initialLyricStyle),
        initialOnlineSourcesProvider.overrideWithValue(initialSources),
        initialUpdateConfigProvider.overrideWithValue(initialUpdate),
      ],
      child: const FnMusicApp(),
    ),
  );
}
