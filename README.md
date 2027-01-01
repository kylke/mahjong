<div align="center">

# 🀄 Taiwanese Mahjong · 台灣麻將

**16-tile Taiwanese mahjong for Android, desktop and the browser.**
Play solo against bots, or with friends over your local network.

<img src="docs/screenshots/table.png" alt="A game in progress: your hand and melds at the bottom, opponents' melds around the table, discards in the middle" width="850">

</div>

## Features

- 🤖 **Play vs bots:** start a hand instantly, with bot speed from instant to slow
- 📡 **Play over LAN:** 1–4 humans, with bots filling the empty seats and replacing anyone who disconnects
- 🌐 **Play in the browser:** play solo, or join a game hosted on a phone or computer
- 🀄 **Real Taiwanese rules:** 16-tile hands, flower tiles, chow / pung / kong / hu claims
- 🧮 **Automatic scoring:** 15 special hand patterns, 台 breakdown, payments and 連莊 (dealer streaks)
- 🎲 **Replayable deals:** the same seed always gives the same deal
- 🎨 **Your way:** English or 繁體中文, light or dark theme, adjustable turn timer
- ⌨️ **Terminal version:** play, host or join from the command line

## Screenshots

| Claim a discard | See what you won |
|:---:|:---:|
| <img src="docs/screenshots/claim.png" alt="Popup offering to win (Hu) on a discarded tile" width="420"> | <img src="docs/screenshots/result.png" alt="Result screen with winner, tai breakdown and payments" width="420"> |
| **Dark theme, 繁體中文** | **Pick a mode** |
| <img src="docs/screenshots/table-dark-zh.png" alt="The same table in the dark theme with Chinese labels" width="420"> | <img src="docs/screenshots/menu.png" alt="Menu with Play vs Bots, Host Game and Join Game" width="420"> |

## Play

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install).

```bash
cd apps/mahjong_app
flutter pub get

flutter run -d chrome   # browser
flutter run -d linux    # Linux desktop
flutter run             # connected Android device
```

Click a tile to select it, then click it again to discard.

### With friends

1. One player picks **Host Game** in the Android or desktop app, or hosts from the terminal (below).
2. Everyone else, on the same network, picks **Join Game** and enters the host's IP and port.

Browsers can join games but not host them, and they use a separate port. The host sees both ports when the game opens.

### In the terminal

```bash
cd packages/mahjong_cli
dart pub get

dart run bin/mahjong_cli.dart                                     # vs 3 bots
dart run bin/mahjong_cli.dart host --humans 2                     # host a game
dart run bin/mahjong_cli.dart join --host 192.168.1.50 --port 54321
```

## Learn more

- [Game rules](./context/mahjong_rules.md) (English + 繁中)
- [Developer docs](./context/README.md): architecture, conventions and testing. Run `./tool/check.sh` to check everything.

## License

[MIT](./LICENSE). Tile artwork by [samoheen/mahjong-tiles](https://github.com/samoheen/mahjong-tiles) (public domain, CC0).
