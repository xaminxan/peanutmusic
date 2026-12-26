import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app.dart';
import 'core/storage/prefs_service.dart';
import 'core/theme/app_theme.dart';
import 'providers/app_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.midnightSurface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Initialize Android/iOS background audio service & notification media controls
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.fnmusic.fn_music.channel.audio',
      androidNotificationChannelName: '花生音乐播放控制',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    );
  } catch (_) {}

  // Preload all persisted user settings before rendering the first frame
  final prefs = PrefsService();
  final initialThemeMode = await prefs.loadThemeMode();
  AppTheme.applySystemUi(initialThemeMode);
  final initialWebDav = await prefs.loadWebDavConfig();
  final initialAi = await prefs.loadAiConfig();
  final initialLyricStyle = await prefs.loadLyricStyle();
  final initialSources = await prefs.loadOnlineSources();
  final initialUpdate = await prefs.loadUpdateConfig();
  final initialSubsonic = await prefs.loadSubsonicConfig();

  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(initialThemeMode),
        initialWebDavConfigProvider.overrideWithValue(initialWebDav),
        initialAiConfigProvider.overrideWithValue(initialAi),
        initialLyricStyleProvider.overrideWithValue(initialLyricStyle),
        initialOnlineSourcesProvider.overrideWithValue(initialSources),
        initialUpdateConfigProvider.overrideWithValue(initialUpdate),
        initialSubsonicConfigProvider.overrideWithValue(initialSubsonic),
      ],
      child: const FnMusicApp(),
    ),
  );
}
