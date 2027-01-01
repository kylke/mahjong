import 'package:flutter/material.dart' hide Action, View;
import 'package:mahjong_app/settings.dart';
import 'package:mahjong_engine/action.dart';
import 'package:mahjong_engine/claims.dart';
import 'package:mahjong_engine/tiles.dart';
import 'package:mahjong_session/view.dart';

import 'tile_image.dart';

/// A dialog for selecting which tile to kong — mirrors the CLI's
/// `_readKongAction` in `mahjong_cli/lib/cli_prompt.dart`.
///
/// Lists all tiles eligible for a concealed kong (`canDeclareKong`) and
/// added kong (`canAddKong`). Returns the chosen [Action] via
/// [showKongDialog], or discards the first concealed tile if the user
/// dismisses the dialog (matching the CLI fallback).
Future<Action> showKongDialog(
  BuildContext context, {
  required View view,
  required AppSettings settings,
}) async {
  final hand = view.hand;
  final declareKongable = <Tile>[];
  for (final t in view.concealed) {
    if (declareKongable.contains(t)) continue;
    if (canDeclareKong(hand, t)) declareKongable.add(t);
  }
  final addKongable = <Tile>[];
  for (final t in view.concealed) {
    if (addKongable.contains(t)) continue;
    if (canAddKong(hand, t)) addKongable.add(t);
  }

  if (declareKongable.isEmpty && addKongable.isEmpty) {
    return Discard(view.concealed.first);
  }

  final result = await showDialog<Action>(
    context: context,
    barrierDismissible: false,
    builder: (context) => KongDialog(
      declareKongable: declareKongable,
      addKongable: addKongable,
      settings: settings,
    ),
  );

  return result ?? Discard(view.concealed.first);
}

class KongDialog extends StatelessWidget {
  final List<Tile> declareKongable;
  final List<Tile> addKongable;
  final AppSettings settings;

  const KongDialog({
    super.key,
    required this.declareKongable,
    required this.addKongable,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(settings.selectKongLabel),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < declareKongable.length; i++)
              ListTile(
                leading: TileImage(tile: declareKongable[i], width: 24),
                title: Text(settings.concealedKongLabel),
                onTap: () =>
                    Navigator.of(context).pop(DeclareKong(declareKongable[i])),
              ),
            for (var i = 0; i < addKongable.length; i++)
              ListTile(
                leading: TileImage(tile: addKongable[i], width: 24),
                title: Text(settings.addedKongLabel),
                onTap: () => Navigator.of(context).pop(AddKong(addKongable[i])),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(settings.cancelLabel),
        ),
      ],
    );
  }
}
