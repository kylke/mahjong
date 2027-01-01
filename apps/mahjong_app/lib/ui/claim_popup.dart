import 'dart:math' as math;

import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/tiles.dart';

import '../settings.dart';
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
  required AppSettings settings,
  required ValueChanged<Action> onAction,
}) {
  return DialogRoute<Action?>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    barrierLabel: settings.claimLabel,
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
              settings: settings,
              onAction: onAction,
            ),
          ),
        ],
      );
    },
  );
}

/// The claim panel itself: localized option rows + Skip. A stateless
/// presenter — it never dismisses itself; the owner of the route closes it
/// when an option is chosen.
class ClaimPopup extends StatelessWidget {
  final ClaimOptions claims;
  final Tile tile;
  final AppSettings settings;
  final ValueChanged<Action> onAction;

  const ClaimPopup({
    super.key,
    required this.claims,
    required this.tile,
    required this.settings,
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
            if (claims.canHu)
              _ClaimOption(
                onTap: () => onAction(const Hu()),
                child: _optionRow([
                  const Icon(Icons.emoji_events, size: 18),
                  Text(settings.huLabel),
                  _smallTile(tile),
                ]),
              ),
            if (claims.canPung)
              _ClaimOption(
                onTap: () => onAction(ClaimPung(tile)),
                child: _optionRow([
                  Text(settings.pungLabel),
                  _smallTile(tile),
                  _smallTile(tile),
                  _smallTile(tile),
                ]),
              ),
            if (claims.canKong)
              _ClaimOption(
                onTap: () => onAction(ClaimKong(tile)),
                child: _optionRow([
                  Text(settings.kongLabel),
                  _smallTile(tile),
                  _smallTile(tile),
                  _smallTile(tile),
                  _smallTile(tile),
                ]),
              ),
            if (claims.canChow)
              for (final meld in claims.chowMelds)
                _ClaimOption(
                  onTap: () => onAction(ClaimChow(tile, meld)),
                  child: _optionRow([
                    Text(settings.chowLabel),
                    for (final t in meld) _smallTile(t),
                  ]),
                ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => onAction(const Pass()),
                child: Text(settings.skipLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _smallTile(Tile t) => Padding(
        padding: const EdgeInsets.only(right: 1),
        child: TileImage(tile: t, width: 22),
      );

  static Widget _optionRow(List<Widget> children) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 2,
        children: children,
      );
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
