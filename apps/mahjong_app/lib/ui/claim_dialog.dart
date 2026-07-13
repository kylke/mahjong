import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/seat.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

/// A dialog showing available claim actions (Hu / Pung / Kong / Chow / Skip)
/// after an opponent discards a claimable tile — mirrors the CLI's
/// `renderClaimMenu` in `mahjong_cli/lib/cli_view.dart`.
///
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
      title: Text('${discarder?.name ?? '?'} discarded ${tile.shortName}'),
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
                title: Text(
                    'Chow (吃) ${claims.chowMelds[i].map((t) => t.shortName).join(' ')}'),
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
