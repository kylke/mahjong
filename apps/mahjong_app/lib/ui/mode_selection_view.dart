import 'package:flutter/material.dart';
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/local_game_controller.dart';
import 'package:mahjong_app/host_game_controller.dart';
import 'package:mahjong_app/client_game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_net/client_transport.dart';

import 'game_view.dart';
import 'host_mode_card.dart';
import 'join_mode_card.dart';
import 'local_mode_card.dart';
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
        title: Text(s.appTitle),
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
            LocalModeCard(
              seedController: _seedController,
              settings: s,
              onStart: _startLocal,
            ),
            const SizedBox(height: 16),
            HostModeCard(
              seedController: _seedController,
              humanCountController: _humanCountController,
              settings: s,
              onStart: _startHost,
            ),
            const SizedBox(height: 16),
            JoinModeCard(
              hostController: _hostController,
              portController: _portController,
              settings: s,
              onStart: _startClient,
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
      _showError(s.humanCountError);
      return;
    }
    final controller = HostGameController(
      seed: seed,
      humanCount: humans,
      settings: s,
      botDelay: s.botSpeed.delay,
      botMaxDelay: s.botSpeed.maxDelay,
    );
    _navigateToGame(
      controller,
      () async => HostGameController(
        seed: seed,
        humanCount: humans,
        settings: s,
        botDelay: s.botSpeed.delay,
        botMaxDelay: s.botSpeed.maxDelay,
      ),
    );
  }

  void _startClient() async {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text) ?? 54321;
    if (host.isEmpty) {
      _showError(widget.settings.hostRequiredError);
      return;
    }
    if (port < 1 || port > 65535) {
      _showError(widget.settings.portRangeError);
      return;
    }
    final transport = ClientTransport();
    try {
      await transport.connect(host, port).timeout(const Duration(seconds: 10));
    } catch (e) {
      await transport.close();
      if (!mounted) return;
      _showError(widget.settings.connectError(host, port, e));
      return;
    }
    if (!mounted) {
      await transport.close();
      return;
    }
    final controller = ClientGameController(
      transport: transport,
      settings: widget.settings,
    );
    _navigateToGame(controller, () async {
      final t = ClientTransport();
      try {
        await t.connect(host, port).timeout(const Duration(seconds: 10));
      } catch (e) {
        await t.close();
        rethrow;
      }
      return ClientGameController(transport: t, settings: widget.settings);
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
