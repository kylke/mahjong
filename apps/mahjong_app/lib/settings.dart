import 'package:flutter/material.dart' hide Action;
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/scoring.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';

enum AppLanguage { en, zh }

enum BotSpeed { instant, fast, medium, slow }

extension BotSpeedDelay on BotSpeed {
  /// Minimum think delay per bot action.
  Duration get delay {
    switch (this) {
      case BotSpeed.instant:
        return Duration.zero;
      case BotSpeed.fast:
        return const Duration(milliseconds: 100);
      case BotSpeed.medium:
        return const Duration(seconds: 1);
      case BotSpeed.slow:
        return const Duration(seconds: 3);
    }
  }

  /// Upper bound for the per-action delay; null = fixed [delay]. The actual
  /// wait per action is uniform random in `[delay, maxDelay]`.
  Duration? get maxDelay {
    switch (this) {
      case BotSpeed.instant:
        return null;
      case BotSpeed.fast:
        return const Duration(seconds: 1);
      case BotSpeed.medium:
        return const Duration(seconds: 3);
      case BotSpeed.slow:
        return const Duration(seconds: 5);
    }
  }

  /// Human-readable delay range for UI display (e.g. `0.1–1s`).
  String get rangeLabel {
    switch (this) {
      case BotSpeed.instant:
        return '0s';
      case BotSpeed.fast:
        return '0.1–1s';
      case BotSpeed.medium:
        return '1–3s';
      case BotSpeed.slow:
        return '3–5s';
    }
  }
}

class AppSettings extends ChangeNotifier {
  AppLanguage _language = AppLanguage.en;
  ThemeMode _themeMode = ThemeMode.system;
  int _actionTimeoutSeconds = 60;
  BotSpeed _botSpeed = BotSpeed.instant;

  AppLanguage get language => _language;
  ThemeMode get themeMode => _themeMode;
  int get actionTimeoutSeconds => _actionTimeoutSeconds;
  BotSpeed get botSpeed => _botSpeed;

  bool get isChinese => _language == AppLanguage.zh;

  void setLanguage(AppLanguage lang) {
    _language = lang;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    notifyListeners();
  }

  void setActionTimeoutSeconds(int seconds) {
    _actionTimeoutSeconds = seconds;
    notifyListeners();
  }

  void setBotSpeed(BotSpeed speed) {
    _botSpeed = speed;
    notifyListeners();
  }

  String seatLabel(Seat seat) {
    if (isChinese) {
      switch (seat) {
        case Seat.east:
          return '東';
        case Seat.south:
          return '南';
        case Seat.west:
          return '西';
        case Seat.north:
          return '北';
      }
    }
    switch (seat) {
      case Seat.east:
        return 'East';
      case Seat.south:
        return 'South';
      case Seat.west:
        return 'West';
      case Seat.north:
        return 'North';
    }
  }

  String get playVsBotsLabel => isChinese ? '對機器人' : 'Play vs Bots';
  String get hostGameLabel => isChinese ? '主機遊戲' : 'Host Game';
  String get joinGameLabel => isChinese ? '加入遊戲' : 'Join Game';
  String get startLabel => isChinese ? '開始' : 'Start';
  String get hostLabel => isChinese ? '主機' : 'Host';
  String get joinLabel => isChinese ? '加入' : 'Join';
  String get seedLabel => isChinese ? '種子' : 'Seed';
  String get seedHelper => isChinese
      ? '決定牌局。相同種子 = 相同牌局。'
      : 'Determines the deal. Same seed = same hand.';
  String get humanCountLabel => isChinese ? '人數 (1-4)' : 'Human players (1-4)';
  String get humanCountHelper =>
      isChinese ? '包含你自己。其餘由機器人填充。' : 'Includes you. Rest filled by bots.';
  String get hostIpLabel => isChinese ? '主機 IP' : 'Host IP';
  String get portLabel => isChinese ? '埠' : 'Port';
  String get continueLabel => isChinese ? '繼續' : 'Continue';
  String get backToMenuLabel => isChinese ? '回主選單' : 'Back to Menu';
  String get handCompleteLabel => isChinese ? '本局完成' : 'Hand Complete';
  String get waitingLabel => isChinese ? '等待中…' : 'Waiting…';
  String get startingLabel => isChinese ? '開始中…' : 'Starting…';
  String get yourTurnLabel => isChinese ? '你的回合' : 'Your Turn';
  String get claimLabel => isChinese ? '吃碰槓胡' : 'Claim';
  String get settingsLabel => isChinese ? '設定' : 'Settings';
  String get languageLabel => isChinese ? '語言' : 'Language';
  String get themeLabel => isChinese ? '主題' : 'Theme';
  String get botSpeedLabel => isChinese ? '機器人速度' : 'Bot Speed';

  /// Subtitle under the bot-speed setting describing the selected range.
  String get botSpeedSubtitle {
    if (botSpeed == BotSpeed.instant) {
      return isChinese ? '即時行動，無延遲' : 'No delay';
    }
    final r = botSpeed.rangeLabel;
    return isChinese ? '每次行動隨機延遲 $r' : 'Random $r per action';
  }

  String get actionTimeoutLabel => isChinese ? '行動超時' : 'Action Timeout';
  String get youLabel => isChinese ? '你' : 'you';
  String get discardHint => isChinese ? '再點一次以棄牌' : 'Press again to discard';
  String get huLabel => isChinese ? '胡' : 'Hu';
  String get pungLabel => isChinese ? '碰' : 'Pung';
  String get kongLabel => isChinese ? '槓' : 'Kong';
  String get chowLabel => isChinese ? '吃' : 'Chow';
  String get skipLabel => isChinese ? '過' : 'Skip';
  String get tapToExpand =>
      isChinese ? '事件記錄 (點擊展開)' : 'Event log (tap to expand)';
  String get tapToCollapse =>
      isChinese ? '事件記錄 (點擊收合)' : 'Event log (tap to collapse)';
  String get hostDisabledMsg => isChinese
      ? '主機模式在瀏覽器中不可用。請使用手機或桌面應用程式。'
      : 'Host mode is not available in the browser. Use the mobile or desktop app to host a game.';

  String get appTitle => isChinese ? '台灣麻將' : 'Taiwanese Mahjong';
  String get thinkingLabel => isChinese ? '思考中…' : 'Thinking…';
  String get dealerBadge => isChinese ? '莊' : 'D';
  String get meldsLabel => isChinese ? '面子' : 'Melds';
  String get flowersLabel => isChinese ? '花' : 'Flowers';
  String get timeUpLabel => isChinese ? '時間到！' : "Time's up!";
  String turnLabel(Seat seat) =>
      isChinese ? '輪到${seatLabel(seat)}' : '${seatLabel(seat)} turn';
  String wallLabel(int count) => isChinese ? '牌牆：$count' : 'Wall: $count';
  String lastDiscardLabel(Seat seat) =>
      isChinese ? '上一張：${seatLabel(seat)}' : 'Last: ${seatLabel(seat)}';

  String get selectKongLabel => isChinese ? '選擇要槓的牌' : 'Select tile to kong';
  String get concealedKongLabel =>
      isChinese ? '暗槓' : 'Declare kong (concealed)';
  String get addedKongLabel =>
      isChinese ? '加槓（碰牌加一張）' : 'Add kong (to existing pung)';
  String get cancelLabel => isChinese ? '取消' : 'Cancel';

  String handLabel(int number) => isChinese ? '第 $number 局' : 'Hand $number';
  String winnerLabel(Seat seat, WinType type) => isChinese
      ? '贏家：${seatLabel(seat)}（${winTypeLabel(type)}）'
      : 'Winner: ${seatLabel(seat)} (${winTypeLabel(type)})';
  String winTypeLabel(WinType type) {
    switch (type) {
      case WinType.selfDraw:
        return isChinese ? '自摸' : 'self-draw';
      case WinType.dealIn:
        return isChinese ? '榮和' : 'on a discard';
      case WinType.draw:
        return isChinese ? '流局' : 'draw';
    }
  }

  String get drawLabel => isChinese ? '流局' : 'Draw';
  String get gameEndedLabel => isChinese ? '遊戲結束' : 'Game ended';
  String nextDealerLabel(Seat seat, int streak) => isChinese
      ? '下一局莊家：${seatLabel(seat)}，連莊：$streak'
      : 'Next dealer: ${seatLabel(seat)}, streak: $streak';
  String totalTaiLabel(int tai) => isChinese ? '台數：$tai' : 'Tai: $tai';
  String get paymentsLabel => isChinese ? '收付' : 'Payments';

  /// Localizes a `ScoreResult.taiBreakdown` key. The engine emits canonical
  /// Chinese names, with the tile in parentheses for wind/dragon pungs.
  String taiLabel(String name) {
    final match = RegExp(r'^(.+)\((.+)\)$').firstMatch(name);
    if (match != null) {
      final tile = tileLabel(Tile.byShortName(match.group(2)!));
      return '${taiLabel(match.group(1)!)} ($tile)';
    }
    return isChinese ? name : _taiNamesEn[name] ?? name;
  }

  String tileLabel(Tile tile) {
    if (isChinese) return tile.displayName;
    return _tileNamesEn[tile] ?? tile.shortName;
  }

  String handStartedLabel(Seat dealer, int streak) => isChinese
      ? '=== 開局｜莊家：${seatLabel(dealer)}，連莊：$streak'
      : '=== Hand started | Dealer: ${seatLabel(dealer)}, streak: $streak';
  String get handEndedLabel => isChinese ? '=== 本局結束' : '=== Hand ended';
  String drewLabel(Seat seat) =>
      isChinese ? '${seatLabel(seat)}摸牌' : '${seatLabel(seat)} drew';
  String discardedLabel(Seat seat, Tile tile) => isChinese
      ? '${seatLabel(seat)}打出${tileLabel(tile)}'
      : '${seatLabel(seat)} discarded ${tileLabel(tile)}';
  String flowerDrawnLabel(Seat seat, Tile tile) => isChinese
      ? '${seatLabel(seat)}補花${tileLabel(tile)}'
      : '${seatLabel(seat)} flower ${tileLabel(tile)}';
  String claimedLabel(Seat seat, Action claim) {
    final what = switch (claim) {
      ClaimChow(:final meld) =>
        '$chowLabel ${meld.map(tileLabel).join(isChinese ? '' : ' ')}',
      ClaimPung(:final tile) => '$pungLabel ${tileLabel(tile)}',
      ClaimKong(:final tile) => '$kongLabel ${tileLabel(tile)}',
      _ => huLabel,
    };
    return isChinese
        ? '${seatLabel(seat)}$what'
        : '${seatLabel(seat)} claimed $what';
  }

  String kongDeclaredLabel(Seat seat, Tile tile, KongVariant variant) {
    final kind = switch (variant) {
      KongVariant.concealed => isChinese ? '暗槓' : 'concealed',
      KongVariant.melded => isChinese ? '明槓' : 'melded',
      KongVariant.added => isChinese ? '加槓' : 'added',
    };
    return isChinese
        ? '${seatLabel(seat)}$kind${tileLabel(tile)}'
        : '${seatLabel(seat)} kong ${tileLabel(tile)} ($kind)';
  }

  String huDeclaredLabel(Seat seat, WinType type) => isChinese
      ? '${seatLabel(seat)}胡！（${winTypeLabel(type)}）'
      : '${seatLabel(seat)} HU! (${winTypeLabel(type)})';

  String hostingStatus(int tcpPort, int wsPort) => isChinese
      ? '主機已啟動 — TCP 埠 $tcpPort（桌面／手機），WS 埠 $wsPort（瀏覽器）'
          ' — 請分享你的 IP 與對應的埠'
      : 'Hosting — TCP port $tcpPort (desktop/mobile), '
          'WS port $wsPort (browser) — '
          'share your IP + the relevant port';
  String playerConnectedStatus(Seat seat, int count, int total) => isChinese
      ? '${seatLabel(seat)}已連線（$count/$total）'
      : '${seatLabel(seat)} connected ($count/$total)';
  String actionRejectedStatus(String reason) =>
      isChinese ? '動作被拒絕：$reason' : 'Action rejected: $reason';
  String connectionLostStatus(Object error) =>
      isChinese ? '與主機的連線中斷：$error' : 'Connection to host lost: $error';
  String get connectionClosedStatus =>
      isChinese ? '主機已關閉連線' : 'Connection closed by host';
  String errorLabel(Object error) => isChinese ? '錯誤：$error' : 'Error: $error';

  String get humanCountError =>
      isChinese ? '人數必須為 1-4。' : 'Human count must be 1-4.';
  String get hostRequiredError =>
      isChinese ? '請輸入主機 IP。' : 'Host IP is required.';
  String get portRangeError =>
      isChinese ? '埠必須介於 1 到 65535。' : 'Port must be between 1 and 65535.';
  String connectError(String host, int port, Object error) => isChinese
      ? '無法連線至 $host:$port：$error'
      : 'Failed to connect to $host:$port: $error';
}

const _taiNamesEn = {
  '自摸': 'Self-draw',
  '門清': 'Concealed hand',
  '花牌': 'Flowers',
  '風牌刻子': 'Seat-wind pung',
  '三元牌刻子': 'Dragon pung',
  '連莊': 'Dealer streak',
  '七對': 'Seven pairs',
  '對對胡': 'All pungs',
  '平胡': 'All chows',
  '清一色': 'Full flush',
  '混一色': 'Half flush',
  '字一色': 'All honors',
  '三暗刻': 'Three concealed pungs',
  '四暗刻': 'Four concealed pungs',
  '五門齊': 'All five types',
  '全求人': 'Fully melded',
  '半求人': 'Half melded',
  '三同刻': 'Same-number pungs',
  '三步高': 'Three consecutive pungs',
  '一色三同順': 'Three identical chows',
  '三色三同順': 'Three-suit chows',
};

final _tileNamesEn = {
  Tile.zhong: 'Red',
  Tile.fa: 'Green',
  Tile.bai: 'White',
  Tile.spring: 'Spring',
  Tile.summer: 'Summer',
  Tile.autumn: 'Autumn',
  Tile.winter: 'Winter',
  Tile.plum: 'Plum',
  Tile.orchid: 'Orchid',
  Tile.bamboo: 'Bamboo',
  Tile.chrysanthemum: 'Chrysanthemum',
};
