import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/game_controller.dart';
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';
import 'package:mahjong_session/view.dart';

import 'opponent_zone_widget.dart';

/// The dealer seat of the current hand, extracted from the event stream.
Seat extractDealer(GameState state) {
  for (final event in state.events.reversed) {
    if (event is HandStarted) return event.dealerSeat;
  }
  return Seat.east;
}

/// North zone (full width, horizontal layout) — the seat across from the
/// player.
class NorthZoneWidget extends StatelessWidget {
  final View view;
  final Seat? mySeat;
  final Seat? currentTurn;
  final Seat dealerSeat;
  final AppSettings settings;

  const NorthZoneWidget({
    super.key,
    required this.view,
    required this.mySeat,
    required this.currentTurn,
    required this.dealerSeat,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final acrossSeat = mySeat == null ? Seat.north : mySeat!.next.next;
    final isActive = currentTurn == acrossSeat;
    return SizedBox(
      height: 80,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: OpponentZoneWidget(
          seat: acrossSeat,
          isDealer: dealerSeat == acrossSeat,
          isActive: isActive,
          isThinking: isActive && mySeat != acrossSeat,
          melds: view.allMelds[acrossSeat] ?? [],
          isHorizontal: true,
          settings: settings,
        ),
      ),
    );
  }
}

/// West / East side zones (vertical, compact).
class SideZoneWidget extends StatelessWidget {
  final View view;
  final Seat seat;
  final Seat? mySeat;
  final Seat? currentTurn;
  final Seat dealerSeat;
  final AppSettings settings;

  const SideZoneWidget({
    super.key,
    required this.view,
    required this.seat,
    required this.mySeat,
    required this.currentTurn,
    required this.dealerSeat,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = currentTurn == seat;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: OpponentZoneWidget(
        seat: seat,
        isDealer: dealerSeat == seat,
        isActive: isActive,
        isThinking: isActive && mySeat != seat,
        melds: view.allMelds[seat] ?? [],
        settings: settings,
      ),
    );
  }
}
