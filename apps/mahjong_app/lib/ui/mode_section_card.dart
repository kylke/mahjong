import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';

/// Card scaffold shared by the three mode cards on the home page.
class SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 28),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The numeric seed input shared by the local and host mode cards.
class SeedField extends StatelessWidget {
  final TextEditingController controller;
  final AppSettings settings;

  const SeedField({
    super.key,
    required this.controller,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: settings.seedLabel,
        border: const OutlineInputBorder(),
        helperText: settings.seedHelper,
      ),
      keyboardType: TextInputType.number,
    );
  }
}
