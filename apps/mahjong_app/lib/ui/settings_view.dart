import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';

class SettingsView extends StatelessWidget {
  final AppSettings settings;
  const SettingsView({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(settings.settingsLabel)),
      body: ListView(
        children: [
          _LanguageTile(settings: settings),
          _ThemeTile(settings: settings),
          _BotSpeedTile(settings: settings),
          _ActionTimeoutTile(settings: settings),
        ],
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  final AppSettings settings;
  const _LanguageTile({required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.language),
      title: Text(settings.languageLabel),
      trailing: SegmentedButton<AppLanguage>(
        segments: const [
          ButtonSegment(value: AppLanguage.en, label: Text('EN')),
          ButtonSegment(value: AppLanguage.zh, label: Text('繁中')),
        ],
        selected: {settings.language},
        onSelectionChanged: (s) => settings.setLanguage(s.first),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  final AppSettings settings;
  const _ThemeTile({required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.palette),
      title: Text(settings.themeLabel),
      trailing: SegmentedButton<ThemeMode>(
        segments: const [
          ButtonSegment(value: ThemeMode.light, label: Icon(Icons.light_mode)),
          ButtonSegment(value: ThemeMode.dark, label: Icon(Icons.dark_mode)),
          ButtonSegment(
              value: ThemeMode.system, label: Icon(Icons.settings_brightness)),
        ],
        selected: {settings.themeMode},
        onSelectionChanged: (s) => settings.setThemeMode(s.first),
      ),
    );
  }
}

class _BotSpeedTile extends StatelessWidget {
  final AppSettings settings;
  const _BotSpeedTile({required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.speed),
      title: Text(settings.botSpeedLabel),
      subtitle: Text(settings.botSpeedSubtitle),
      trailing: SegmentedButton<BotSpeed>(
        segments: [
          ButtonSegment(
            value: BotSpeed.instant,
            label: Text(settings.isChinese ? '即時' : 'Instant'),
          ),
          ButtonSegment(
            value: BotSpeed.fast,
            label: Text(settings.isChinese ? '快' : 'Fast'),
          ),
          ButtonSegment(
            value: BotSpeed.medium,
            label: Text(settings.isChinese ? '中' : 'Medium'),
          ),
          ButtonSegment(
            value: BotSpeed.slow,
            label: Text(settings.isChinese ? '慢' : 'Slow'),
          ),
        ],
        selected: {settings.botSpeed},
        onSelectionChanged: (s) => settings.setBotSpeed(s.first),
      ),
    );
  }
}

class _ActionTimeoutTile extends StatelessWidget {
  final AppSettings settings;
  const _ActionTimeoutTile({required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.timer),
      title: Text(settings.actionTimeoutLabel),
      trailing: DropdownButton<int>(
        value: settings.actionTimeoutSeconds,
        items: const [
          DropdownMenuItem(value: 30, child: Text('30s')),
          DropdownMenuItem(value: 60, child: Text('60s')),
          DropdownMenuItem(value: 90, child: Text('90s')),
          DropdownMenuItem(value: 0, child: Text('∞')),
        ],
        onChanged: (v) {
          if (v != null) settings.setActionTimeoutSeconds(v);
        },
      ),
    );
  }
}
