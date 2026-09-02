import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_session/events.dart';

import 'event_log_widget.dart';

/// Collapsible event-log bar below the south zone.
class EventLogToggle extends StatelessWidget {
  final bool expanded;
  final VoidCallback onTap;
  final List<GameEvent> events;
  final Seat? mySeat;
  final AppSettings settings;

  const EventLogToggle({
    super.key,
    required this.expanded,
    required this.onTap,
    required this.events,
    required this.mySeat,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  expanded ? settings.tapToCollapse : settings.tapToExpand,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            if (expanded)
              SizedBox(
                height: 100,
                child: EventLogWidget(
                  events: events,
                  mySeat: mySeat,
                  settings: settings,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
