import 'package:flutter/material.dart';

import 'settings.dart';
import 'ui/mode_selection_view.dart';

void main() {
  runApp(MahjongApp(settings: AppSettings()));
}

class MahjongApp extends StatelessWidget {
  final AppSettings settings;

  const MahjongApp({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'Taiwanese Mahjong',
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
            brightness: Brightness.light,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.deepPurple,
              brightness: Brightness.dark,
            ),
            brightness: Brightness.dark,
          ),
          themeMode: settings.themeMode,
          home: ModeSelectionView(settings: settings),
        );
      },
    );
  }
}
