import 'package:flutter/material.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';

/// A scrollable event log that renders [GameEvent]s as one-line text entries
/// — mirrors the CLI's `printEvent` function in `mahjong_cli/lib/cli_io.dart`.
///
/// Auto-scrolls to the bottom when new events arrive.
class EventLogWidget extends StatefulWidget {
  final List<GameEvent> events;
  final Seat? mySeat;

  const EventLogWidget({
    super.key,
    required this.events,
    this.mySeat,
  });

  @override
  State<EventLogWidget> createState() => _EventLogWidgetState();
}

class _EventLogWidgetState extends State<EventLogWidget> {
  final _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant EventLogWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.events.length != oldWidget.events.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: widget.events.length,
      itemBuilder: (context, index) {
        final event = widget.events[index];
        return Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            _formatEvent(event, widget.mySeat),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        );
      },
    );
  }

  static String _formatEvent(GameEvent event, Seat? mySeat) {
    switch (event) {
      case HandStarted():
        return '=== Hand started | Dealer: ${_seatLabel(event.dealerSeat)}, '
            '連莊: ${event.lianZhuangTai}';
      case TurnStarted():
        if (event.seat == mySeat) return '';
        return '${_seatLabel(event.seat)} turn';
      case Drawn():
        if (event.seat == mySeat) return '';
        return '${_seatLabel(event.seat)} drew';
      case Discarded():
        if (event.seat == mySeat) return '';
        return '${_seatLabel(event.seat)} discarded ${event.tile.shortName}';
      case ClaimMade():
        return '${_seatLabel(event.seat)} claimed ${event.claim}';
      case FlowerDrawn():
        return '${_seatLabel(event.seat)} flower ${event.flower.shortName}';
      case KongDeclared():
        return '${_seatLabel(event.seat)} kong ${event.tile.shortName} '
            '(${event.variant.name})';
      case HuDeclared():
        return '${_seatLabel(event.seat)} HU! (${event.winType.name})';
      case HandEnded():
        return '=== Hand ended';
    }
  }

  static String _seatLabel(Seat seat) {
    switch (seat) {
      case Seat.east:
        return '東 (East)';
      case Seat.south:
        return '南 (South)';
      case Seat.west:
        return '西 (West)';
      case Seat.north:
        return '北 (North)';
    }
  }
}
