import 'package:flutter/material.dart';

import '../../data/app_database.dart';
import '../../data/livestock_repository.dart';
import '../tags/add_tags_dialog.dart';
import '../transfers/movement_dialog.dart';

enum _MobAction { move, readyToSell, death, addTags }

/// What can be done to one mob, wherever it is listed: on its paddock's
/// page and in the paddock's details on the map, where *Move…* is also the
/// keyboard's way to do what dragging the mob does.
class MobMenu extends StatelessWidget {
  const MobMenu({
    super.key,
    required this.mob,
    required this.paddock,
    required this.tagged,
    required this.repository,
    this.compact = false,
  });

  final MobLine mob;
  final Paddock paddock;
  final int tagged;
  final LivestockRepository repository;

  /// Sized to a dense list, as the map's details are.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final stockClass = mob.stockClass;

    return PopupMenuButton<_MobAction>(
      tooltip: 'Actions for ${mob.label}',
      style: compact
          ? const ButtonStyle(visualDensity: VisualDensity.compact)
          : null,
      onSelected: (action) => switch (action) {
        _MobAction.move => showMoveMobDialog(
          context,
          repository: repository,
          from: paddock,
          mob: mob,
        ),
        _MobAction.readyToSell => showReadyToSellDialog(
          context,
          repository: repository,
          paddock: paddock,
          mob: mob,
        ),
        _MobAction.death => showDeathDialog(
          context,
          repository: repository,
          paddock: paddock,
          mob: mob,
        ),
        _MobAction.addTags => showAddTagsDialog(
          context,
          repository: repository,
          paddock: paddock,
          mob: mob,
          tagged: tagged,
        ),
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: _MobAction.move, child: Text('Move…')),
        if (stockClass.isReadyToSell)
          const PopupMenuItem(
            value: _MobAction.readyToSell,
            child: Text('No longer ready to sell'),
          )
        else if (stockClass.readyToSellClassId != null)
          const PopupMenuItem(
            value: _MobAction.readyToSell,
            child: Text('Mark ready to sell'),
          ),
        const PopupMenuItem(
          value: _MobAction.death,
          child: Text('Record death'),
        ),
        if (repository.settings.usesTags)
          PopupMenuItem(
            value: _MobAction.addTags,
            enabled: tagged < mob.head,
            child: const Text('Add tags'),
          ),
      ],
    );
  }
}
