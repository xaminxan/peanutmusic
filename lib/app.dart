import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'providers/app_providers.dart';
import 'ui/screens/home_shell.dart';

class FnMusicApp extends ConsumerWidget {
  const FnMusicApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: '花生音乐',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildTheme(themeMode),
      home: const HomeShell(),
    );
  }
}
