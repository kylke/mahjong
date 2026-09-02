import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';

import 'mode_section_card.dart';

/// "Host Game" card — seed + human count + host button, or a disabled
/// message in a browser.
class HostModeCard extends StatelessWidget {
  final TextEditingController seedController;
  final TextEditingController humanCountController;
  final AppSettings settings;
  final VoidCallback onStart;

  const HostModeCard({
    super.key,
    required this.seedController,
    required this.humanCountController,
    required this.settings,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: settings.hostGameLabel,
      icon: Icons.wifi_tethering,
      children: kIsWeb
          ? [
              Text(
                settings.hostDisabledMsg,
                style: const TextStyle(color: Colors.grey),
              ),
            ]
          : [
              SeedField(controller: seedController, settings: settings),
              const SizedBox(height: 12),
              TextField(
                controller: humanCountController,
                decoration: InputDecoration(
                  labelText: settings.humanCountLabel,
                  border: const OutlineInputBorder(),
                  helperText: settings.humanCountHelper,
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onStart,
                icon: const Icon(Icons.play_arrow),
                label: Text(settings.hostLabel),
              ),
            ],
    );
  }
}
