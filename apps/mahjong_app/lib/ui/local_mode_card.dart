import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';

import 'mode_section_card.dart';

/// "Play vs Bots" card: seed input + start button.
class LocalModeCard extends StatelessWidget {
  final TextEditingController seedController;
  final AppSettings settings;
  final VoidCallback onStart;

  const LocalModeCard({
    super.key,
    required this.seedController,
    required this.settings,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: settings.playVsBotsLabel,
      icon: Icons.smart_toy,
      children: [
        SeedField(controller: seedController, settings: settings),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow),
          label: Text(settings.startLabel),
        ),
      ],
    );
  }
}
