import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mahjong_app/settings.dart';

/// A countdown timer that displays remaining seconds for the current action.
///
/// Starts from [totalSeconds] and ticks down every second. When ≤ 5 seconds
/// remain, the text turns red. When time runs out, shows "Time's up!".
///
/// Reset by calling [reset] with a new [totalSeconds] (or null to hide).
class ActionTimerWidget extends StatefulWidget {
  final int? totalSeconds;
  final AppSettings settings;

  const ActionTimerWidget({
    super.key,
    this.totalSeconds,
    required this.settings,
  });

  @override
  State<ActionTimerWidget> createState() => _ActionTimerWidgetState();
}

class _ActionTimerWidgetState extends State<ActionTimerWidget> {
  int? _remaining;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer(widget.totalSeconds);
  }

  @override
  void didUpdateWidget(covariant ActionTimerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.totalSeconds != oldWidget.totalSeconds) {
      _startTimer(widget.totalSeconds);
    }
  }

  void _startTimer(int? total) {
    _timer?.cancel();
    _timer = null;
    if (total == null || total <= 0) {
      _remaining = null;
      return;
    }
    _remaining = total;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining == null) return;
      if (_remaining! <= 0) {
        _timer?.cancel();
        _timer = null;
        return;
      }
      setState(() => _remaining = _remaining! - 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _remaining;
    if (remaining == null) return const SizedBox.shrink();

    final isUrgent = remaining <= 5;
    final isExpired = remaining <= 0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isExpired ? Icons.timer_off : Icons.timer,
          size: 16,
          color: isUrgent ? Colors.red : null,
        ),
        const SizedBox(width: 4),
        Text(
          isExpired ? widget.settings.timeUpLabel : '${remaining}s',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: isUrgent ? Colors.red : null,
                fontWeight: isUrgent ? FontWeight.bold : null,
              ),
        ),
      ],
    );
  }
}
