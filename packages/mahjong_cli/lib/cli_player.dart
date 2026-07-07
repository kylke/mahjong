import 'dart:io';

import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/player.dart';
import 'package:mahjong_session/view.dart';
import 'package:mahjong_cli/cli_io.dart';

/// A [Player] implementation that interacts via stdin/stdout.
///
/// The human player's seat is shown their hand and asked to choose actions
/// by typing into the console. Bot actions and events from other seats are
/// printed as one-line log entries.
///
/// Rendering and prompting logic is delegated to [promptAction] and
/// [printEvent] in [cli_io.dart], shared with [CliClientSession] and
/// [CliHostSession].
class CliPlayer implements Player {
  @override
  final Seat seat;

  final LineReader _reader;
  final IOSink _stdout;

  CliPlayer(this.seat, {Stdin? stdin, IOSink? stdout, LineReader? reader})
      : _reader =
            reader ?? LineReader.fromStdin(stdin ?? CliPlayer.stdinFallback),
        _stdout = stdout ?? CliPlayer.stdoutFallback;

  static Stdin get stdinFallback => stdin;
  static IOSink get stdoutFallback => stdout;

  @override
  Future<Action> requestAction(View view) =>
      promptAction(view, seat, _reader, _stdout);

  @override
  void notify(GameEvent event) => printEvent(event, seat, _stdout);
}
