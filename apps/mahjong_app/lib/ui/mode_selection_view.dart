import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/local_game_controller.dart';
import 'package:mahjong_app/host_game_controller.dart';
import 'package:mahjong_app/client_game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_net/client_transport.dart';

import 'game_view.dart';
import 'settings_view.dart';

/// Mode selection screen — the app's home page.
///
/// Three game modes (per `blocks.md` "Mode selection screen"):
/// - **Play vs Bots**: 1 human + 3 bots, in-process. Needs a seed.
/// - **Host Game**: host a networked game with 1–4 humans + bots. Needs a
///   seed and human count.
/// - **Join Game**: connect to a remote host. Needs an IP + port.
class ModeSelectionView extends StatefulWidget {
  final AppSettings settings;

  const ModeSelectionView({super.key, required this.settings});

  @override
  State<ModeSelectionView> createState() => _ModeSelectionViewState();
}

class _ModeSelectionViewState extends State<ModeSelectionView> {
  final _seedController = TextEditingController(text: '42');
  final _humanCountController = TextEditingController(text: '2');
  final _hostController = TextEditingController(text: '127.0.0.1');
  final _portController = TextEditingController(text: '54321');

  @override
  void dispose() {
    _seedController.dispose();
    _humanCountController.dispose();
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return Scaffold(
      appBar: AppBar(
        title: Text('Taiwanese Mahjong'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SettingsView(settings: s),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionCard(
              title: s.playVsBotsLabel,
              icon: Icons.smart_toy,
              children: [
                _SeedField(controller: _seedController, settings: s),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _startLocal,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(s.startLabel),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: s.hostGameLabel,
              icon: Icons.wifi_tethering,
              children: kIsWeb
                  ? [
                      Text(
                        s.hostDisabledMsg,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ]
                  : [
                      _SeedField(controller: _seedController, settings: s),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _humanCountController,
                        decoration: InputDecoration(
                          labelText: s.humanCountLabel,
                          border: const OutlineInputBorder(),
                          helperText: s.humanCountHelper,
                        ),
                        keyboardType: TextInputType.number,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _startHost,
                        icon: const Icon(Icons.play_arrow),
                        label: Text(s.hostLabel),
                      ),
                    ],
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: s.joinGameLabel,
              icon: Icons.wifi_find,
              children: [
                TextField(
                  controller: _hostController,
                  decoration: InputDecoration(
                    labelText: s.hostIpLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _portController,
                  decoration: InputDecoration(
                    labelText: s.portLabel,
                    border: const OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _startClient,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(s.joinLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _startLocal() {
    final seed = int.tryParse(_seedController.text) ?? 42;
    final s = widget.settings;
    final controller = LocalGameController(seed: seed, settings: s);
    _navigateToGame(
      controller,
      () async => LocalGameController(seed: seed, settings: s),
    );
  }

  void _startHost() {
    final s = widget.settings;
    final seed = int.tryParse(_seedController.text) ?? 42;
    final humans = int.tryParse(_humanCountController.text) ?? 2;
    if (humans < 1 || humans > 4) {
      _showError('Human count must be 1-4.');
      return;
    }
    final controller = HostGameController(
      seed: seed,
      humanCount: humans,
      botDelay: s.botSpeed.delay,
      botMaxDelay: s.botSpeed.maxDelay,
    );
    _navigateToGame(
      controller,
      () async => HostGameController(
        seed: seed,
        humanCount: humans,
        botDelay: s.botSpeed.delay,
        botMaxDelay: s.botSpeed.maxDelay,
      ),
    );
  }

  void _startClient() async {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text) ?? 54321;
    if (host.isEmpty) {
      _showError('Host IP is required.');
      return;
    }
    if (port < 1 || port > 65535) {
      _showError('Port must be between 1 and 65535.');
      return;
    }
    final transport = ClientTransport();
    try {
      await transport.connect(host, port).timeout(const Duration(seconds: 10));
    } catch (e) {
      await transport.close();
      if (!mounted) return;
      _showError('Failed to connect to $host:$port: $e');
      return;
    }
    if (!mounted) {
      await transport.close();
      return;
    }
    final controller = ClientGameController(transport: transport);
    _navigateToGame(controller, () async {
      final t = ClientTransport();
      try {
        await t.connect(host, port).timeout(const Duration(seconds: 10));
      } catch (e) {
        await t.close();
        rethrow;
      }
      return ClientGameController(transport: t);
    });
  }

  void _navigateToGame(
    GameController controller, [
    Future<GameController> Function()? controllerFactory,
  ]) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameView(
          controller: controller,
          controllerFactory: controllerFactory,
          settings: widget.settings,
        ),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _SectionCard({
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

class _SeedField extends StatelessWidget {
  final TextEditingController controller;
  final AppSettings settings;

  const _SeedField({required this.controller, required this.settings});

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
