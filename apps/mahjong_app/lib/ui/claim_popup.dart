import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/tiles.dart';

import 'tile_image.dart';

/// Builds the transparent-barrier dialog route for [view]'s claim window: a
/// compact [ClaimPopup] positioned just below the big discarded tile — whose
/// upright on-screen rect is measured from [tileKey] when the route builds.
/// Nothing is greyed out; the (invisible) barrier makes the rest of the
/// screen visible-but-inactive while the claim window is open. The route
/// completes with the chosen action, or null when dismissed without a
/// choice; Skip reports `Pass` through [onAction].
DialogRoute<Action?> buildClaimPopupRoute({
  required BuildContext context,
  required ClaimOptions claims,
  required Tile tile,
  required GlobalKey tileKey,
  required String discarderLabel,
  required ValueChanged<Action> onAction,
}) {
  return DialogRoute<Action?>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    barrierLabel: 'Claim actions',
    settings: const RouteSettings(name: 'claim-popup'),
    builder: (routeContext) {
      final tileBox = tileKey.currentContext?.findRenderObject();
      final tileRect = tileBox is RenderBox && tileBox.hasSize
          ? tileBox.localToGlobal(Offset.zero) & tileBox.size
          : null;
      const popupWidth = 240.0;
      final screen = MediaQuery.sizeOf(routeContext);
      final double left = tileRect == null
          ? (screen.width - popupWidth) / 2
          : (tileRect.center.dx - popupWidth / 2)
              .clamp(8.0, math.max(8.0, screen.width - popupWidth - 8.0))
              .toDouble();
      final top = tileRect == null ? screen.height / 2 : tileRect.bottom + 6;
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: popupWidth,
            child: ClaimPopup(
              claims: claims,
              tile: tile,
              discarderLabel: discarderLabel,
              onAction: onAction,
            ),
          ),
        ],
      );
    },
  );
}

/// The claim panel itself: localized caption + option rows + Skip. A
/// stateless presenter — it never dismisses itself; the owner of the route
/// closes it when an option is chosen.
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