import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

import 'tile_image.dart';

/// A dialog showing available claim actions (Hu / Pung / Kong / Chow / Skip)
/// after an opponent discards a claimable tile — mirrors the CLI's
/// `renderClaimMenu` in `mahjong_cli/lib/cli_view.dart`.
///
/// The discarded tile and each chow meld are rendered as tile images.
/// Chow options are indexed (`c0`, `c1`, etc.) matching CLI behavior.
/// Returns the chosen [Action] via [showClaimDialog], or `Pass` if the user
/// dismisses the dialog.
Future<Action> showClaimDialog(
  BuildContext context, {
  required View view,
}) async {
  final claims = view.claims;
  final tile = view.lastDiscard;
  final discarder = view.discarder;

  if (tile == null || claims == null) {
    return const Pass();
  }

  final result = await showDialog<Action>(
    context: context,
    barrierDismissible: false,
    builder: (context) => ClaimDialog(
      claims: claims,
      tile: tile,
      discarder: discarder,
    ),
  );

  return result ?? const Pass();
}

class ClaimDialog extends StatelessWidget {
  final ClaimOptions claims;
  final Tile tile;
  final Seat? discarder;

  const ClaimDialog({
    super.key,
    required this.claims,
    required this.tile,
    required this.discarder,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TileImage(
            key: ValueKey('claim-discard-${tile.shortName}'),
            tile: tile,
            width: 34,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${discarder?.name ?? '?'} discarded',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (claims.canHu)
            ListTile(
              leading: const Icon(Icons.emoji_events),
              title: const Text('Hu (胡)'),
              onTap: () => Navigator.of(context).pop(const Hu()),
            ),
          if (claims.canPung)
            ListTile(
              leading: const Text('P'),
              title: const Text('Pung (碰)'),
              onTap: () => Navigator.of(context).pop(ClaimPung(tile)),
            ),
          if (claims.canKong)
            ListTile(
              leading: const Text('K'),
              title: const Text('Kong (槓)'),
              onTap: () => Navigator.of(context).pop(ClaimKong(tile)),
            ),
          if (claims.canChow)
            for (var i = 0; i < claims.chowMelds.length; i++)
              ListTile(
                leading: Text('C$i'),
                title: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    const Text('Chow (吃)'),
                    for (final t in claims.chowMelds[i])
                      Padding(
                        padding: const EdgeInsets.only(right: 1),
                        child: TileImage(tile: t, width: 22),
                      ),
                  ],
                ),
                onTap: () => Navigator.of(context)
                    .pop(ClaimChow(tile, claims.chowMelds[i])),
              ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(const Pass()),
          child: const Text('Skip'),
        ),
      ],
    );
  }
}
