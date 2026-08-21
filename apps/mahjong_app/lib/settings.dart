import 'package:flutter/material.dart';
import 'package:mahjong_engine/seat.dart';

enum AppLanguage { en, zh }

enum BotSpeed { instant, fast, medium, slow }

extension BotSpeedDelay on BotSpeed {
  Duration get delay {
    switch (this) {
      case BotSpeed.instant:
        return Duration.zero;
      case BotSpeed.fast:
        return const Duration(milliseconds: 100);
      case BotSpeed.medium:
        return const Duration(milliseconds: 500);
      case BotSpeed.slow:
        return const Duration(seconds: 1);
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
  String get seedHelper => isChinese ? '決定牌局。相同種子 = 相同牌局。' : 'Determines the deal. Same seed = same hand.';
  String get humanCountLabel => isChinese ? '人數 (1-4)' : 'Human players (1-4)';
  String get humanCountHelper => isChinese ? '包含你自己。其餘由機器人填充。' : 'Includes you. Rest filled by bots.';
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
  String get actionTimeoutLabel => isChinese ? '行動超時' : 'Action Timeout';
  String get youLabel => isChinese ? '你' : 'you';
  String get discardHint => isChinese ? '再點一次以棄牌' : 'Tap again to discard';
  String get tapToExpand => isChinese ? '事件記錄 (點擊展開)' : 'Event log (tap to expand)';
  String get tapToCollapse => isChinese ? '事件記錄 (點擊收合)' : 'Event log (tap to collapse)';
  String get hostDisabledMsg => isChinese ? '主機模式在瀏覽器中不可用。請使用手機或桌面應用程式。' : 'Host mode is not available in the browser. Use the mobile or desktop app to host a game.';
}