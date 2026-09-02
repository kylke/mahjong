import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';

import 'mode_section_card.dart';

/// "Join Game" card — host IP + port fields + join button.
class JoinModeCard extends StatelessWidget {
  final TextEditingController hostController;
  final TextEditingController portController;
  final AppSettings settings;
  final VoidCallback onStart;

  const JoinModeCard({
    super.key,
    required this.hostController,
    required this.portController,
    required this.settings,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: settings.joinGameLabel,
      icon: Icons.wifi_find,
      children: [
        TextField(
          controller: hostController,
          decoration: InputDecoration(
            labelText: settings.hostIpLabel,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: portController,
          decoration: InputDecoration(
            labelText: settings.portLabel,
            border: const OutlineInputBorder(),
          ),
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow),
          label: Text(settings.joinLabel),
        ),
      ],
    );
  }
}
