import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/tiles.dart';

import 'tile_image.dart';

/// Non-modal claim panel shown while the claim window is open, anchored
/// just below the big discarded tile (via a [LayerLink] owned by
/// `GameView`). The rest of the screen stays interactive — no barrier, no
/// dimming. The chosen [Action] is reported through [onAction]; Skip
/// reports `Pass`.
class ClaimPopup extends StatelessWidget {
  final ClaimOptions claims;
  final Tile tile;

  /// Pre-formatted, localized discarder label (empty → "?").
  final String discarderLabel;
  final ValueChanged<Action> onAction;

  const ClaimPopup({
    super.key,
    required this.claims,
    required this.tile,
    required this.discarderLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${discarderLabel.isEmpty ? '?' : discarderLabel} discarded',
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: theme.colorScheme.secondary),
            ),
            if (claims.canHu)
              _ClaimOption(
                onTap: () => onAction(const Hu()),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.emoji_events, size: 18),
                    SizedBox(width: 6),
                    Text('Hu (胡)'),
                  ],
                ),
              ),
            if (claims.canPung)
              _ClaimOption(
                onTap: () => onAction(ClaimPung(tile)),
                child: const Text('Pung (碰)'),
              ),
            if (claims.canKong)
              _ClaimOption(
                onTap: () => onAction(ClaimKong(tile)),
                child: const Text('Kong (槓)'),
              ),
            if (claims.canChow)
              for (final meld in claims.chowMelds)
                _ClaimOption(
                  onTap: () => onAction(ClaimChow(tile, meld)),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      const Text('Chow (吃)'),
                      for (final t in meld)
                        Padding(
                          padding: const EdgeInsets.only(right: 1),
                          child: TileImage(tile: t, width: 22),
                        ),
                    ],
                  ),
                ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => onAction(const Pass()),
                child: const Text('Skip'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClaimOption extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;

  const _ClaimOption({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        child: child,
      ),
    );
  }
}