import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/app_database.dart';
import '../../data/livestock_repository.dart';
import '../../data/repository_scope.dart';
import '../../data/tables.dart';
import '../../data/tag_numbers.dart';
import '../../shell/action_button.dart';
import '../../shell/tier_route.dart';
import '../activity/activity_page.dart';
import '../activity/paths.dart';
import '../map/paths.dart';
import '../tags/add_tags_dialog.dart';
import '../tags/paths.dart';
import '../tags/tag_page.dart';
import '../templates/class_line.dart';
import '../transfers/movement_dialog.dart';

/// The bottom tier: everything standing in one paddock, and how it got there.
class PaddockPage extends StatelessWidget {
  const PaddockPage({super.key, required this.paddockId, this.propertyId});

  final String paddockId;

  /// When given, a paddock belonging to another property counts as gone, so a
  /// hand-edited URL cannot show it under the wrong parent.
  final String? propertyId;

  @override
  Widget build(BuildContext context) {
    final repository = RepositoryScope.of(context);

    return StreamBuilder<PaddockSummary?>(
      initialData: repository.latestPaddockSummary(paddockId),
      stream: repository.watchPaddockSummary(paddockId),
      builder: (context, snapshot) {
        final summary = switch (snapshot.data) {
          final s?
              when propertyId == null || s.paddock.propertyId == propertyId =>
            s,
          _ => null,
        };

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: summary == null
              ? null
              : ActionButton(
                  icon: Icons.swap_horiz,
                  label: 'Record movement',
                  onPressed: () => showMovementDialog(
                    context,
                    repository: repository,
                    propertyId: summary.paddock.propertyId,
                    fromPaddockId: paddockId,
                  ),
                ),
          body: switch ((snapshot.connectionState, summary)) {
            (ConnectionState.waiting, null) => const Center(
              child: CircularProgressIndicator(),
            ),
            (_, null) => const Center(child: Text('This paddock is gone.')),
            (_, final s?) => _PaddockDetail(summary: s, repository: repository),
          },
        );
      },
    );
  }
}

const _recentActivity = 25;

/// How many of the stock that ended here each section shows at first, and
/// how many more each Show more adds.
const _endedPage = 10;

const _died = {EndState.died};
const _left = {
  EndState.meatworks,
  EndState.sold,
  EndState.lost,
  EndState.other,
};

Future<void> preloadPaddock(LivestockRepository repository, String id) =>
    repository.warm([
      repository.watchPaddockSummary(id),
      repository.watchActivityEntries(paddockId: id, limit: _recentActivity),
      _watchEnded(repository, id, _died, _endedPage),
      _watchEnded(repository, id, _left, _endedPage),
      repository.watchTagsIn(id),
    ]);

/// Stock that ended here, as far back as the user keeps it in view: [limit]
/// and one more, to know whether there is more to show.
Stream<List<ActivityEntry>> _watchEnded(
  LivestockRepository repository,
  String paddockId,
  Set<EndState> states,
  int limit,
) => repository.watchActivityEntries(
  paddockId: paddockId,
  endStates: states,
  since: repository.settings.retention.since(DateTime.now()),
  limit: limit + 1,
);

List<ActivityEntry>? _latestEnded(
  LivestockRepository repository,
  String paddockId,
  Set<EndState> states,
  int limit,
) => repository.latestActivityEntries(
  paddockId: paddockId,
  endStates: states,
  since: repository.settings.retention.since(DateTime.now()),
  limit: limit + 1,
);

class _PaddockDetail extends StatelessWidget {
  const _PaddockDetail({required this.summary, required this.repository});

  final PaddockSummary summary;
  final LivestockRepository repository;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paddock = summary.paddock;

    return StreamBuilder<List<TagStatus>>(
      initialData: repository.latestTagsIn(paddock.id),
      stream: repository.watchTagsIn(paddock.id),
      builder: (context, snapshot) {
        final tags = snapshot.data ?? const <TagStatus>[];
        int taggedIn(MobLine mob) =>
            tags.where((t) => t.stockClass?.id == mob.stockClass.id).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Card(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${summary.head} head',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ListenableBuilder(
                            listenable: repository.settings,
                            builder: (context, _) => Text(
                              [
                                repository.settings.areaUnit.format(
                                  paddock.hectares,
                                ),
                                if (!summary.isEmpty)
                                  '${summary.mobs.length} '
                                      '${summary.mobs.length == 1 ? 'mob' : 'mobs'}',
                              ].join(' · '),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          _MapLink(
                            paddockId: paddock.id,
                            drawn: paddock.boundary != null,
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.grass,
                      size: 40,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Livestock', style: theme.textTheme.titleMedium),
            const Divider(),
            if (summary.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'This paddock is empty.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final mob in summary.mobs)
                _MobTile(
                  mob: mob,
                  paddock: paddock,
                  tagged: taggedIn(mob),
                  repository: repository,
                ),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Tags', style: theme.textTheme.titleMedium),
              const Divider(),
              _TagChips(tags: tags),
            ],
            _Deaths(summary: summary, repository: repository),
            _RecentlyLeft(paddock: paddock, repository: repository),
            StreamBuilder<List<ActivityEntry>>(
              initialData: repository.latestActivityEntries(
                paddockId: paddock.id,
                limit: _recentActivity,
              ),
              stream: repository.watchActivityEntries(
                paddockId: paddock.id,
                limit: _recentActivity,
              ),
              builder: (context, snapshot) {
                final entries = snapshot.data;
                return _HeadedSection(
                  title: 'Recent activity',
                  action: entries == null || entries.isEmpty
                      ? null
                      : TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              context.go(paddockActivityPath(paddock.id)),
                          child: const Text('View all'),
                        ),
                  children: [
                    if (entries == null)
                      const SizedBox(height: 48)
                    else if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Nothing has moved in or out of here yet.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      for (final entry in entries)
                        ActivityTile(
                          entry: entry,
                          currentPaddockId: paddock.id,
                        ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

enum _MobAction { readyToSell, death, addTags }

class _MobTile extends StatelessWidget {
  const _MobTile({
    required this.mob,
    required this.paddock,
    required this.tagged,
    required this.repository,
  });

  final MobLine mob;
  final Paddock paddock;
  final int tagged;
  final LivestockRepository repository;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stockClass = mob.stockClass;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.secondaryContainer,
        child: Text(
          '${mob.head}',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSecondaryContainer,
          ),
        ),
      ),
      title: ClassLine(stockClass),
      subtitle: tagged > 0 ? Text('$tagged tagged') : null,
      trailing: PopupMenuButton<_MobAction>(
        tooltip: 'Actions for ${mob.label}',
        onSelected: (action) => switch (action) {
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
      ),
    );
  }
}

/// The deaths recorded here as far back as ended stock is kept in view, with a
/// way to record another while anything is standing. Hidden for a paddock
/// with neither.
class _Deaths extends StatelessWidget {
  const _Deaths({required this.summary, required this.repository});

  final PaddockSummary summary;
  final LivestockRepository repository;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paddock = summary.paddock;

    return _Ended(
      repository: repository,
      paddock: paddock,
      states: _died,
      builder: (context, deaths, within, showMore) {
        if (summary.isEmpty && deaths.isEmpty) return const SizedBox.shrink();

        return _HeadedSection(
          title: 'Deaths',
          action: summary.isEmpty
              ? null
              : TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => showDeathDialog(
                    context,
                    repository: repository,
                    paddock: paddock,
                  ),
                  icon: const Icon(Icons.heart_broken_outlined),
                  label: const Text('Record death'),
                ),
          children: [
            if (deaths.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No deaths recorded here${within == null ? '' : ' $within'}.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final entry in deaths)
                ActivityTile(entry: entry, currentPaddockId: paddock.id),
            ?showMore,
          ],
        );
      },
    );
  }
}

/// Stock sold, sent to the meatworks or otherwise ended from here, as far back
/// as ended stock is kept in view. Hidden when there is none.
class _RecentlyLeft extends StatelessWidget {
  const _RecentlyLeft({required this.paddock, required this.repository});

  final Paddock paddock;
  final LivestockRepository repository;

  @override
  Widget build(BuildContext context) {
    return _Ended(
      repository: repository,
      paddock: paddock,
      states: _left,
      builder: (context, left, _, showMore) => left.isEmpty
          ? const SizedBox.shrink()
          : _HeadedSection(
              title: 'Recently left',
              children: [
                for (final entry in left)
                  ActivityTile(entry: entry, currentPaddockId: paddock.id),
                ?showMore,
              ],
            ),
    );
  }
}

/// Watches the stock that ended here in [states], afresh whenever the
/// duration it is kept in view changes, a page at a time.
class _Ended extends StatefulWidget {
  const _Ended({
    required this.repository,
    required this.paddock,
    required this.states,
    required this.builder,
  });

  final LivestockRepository repository;
  final Paddock paddock;
  final Set<EndState> states;

  /// [within] ends a sentence saying how far back, or is null for always.
  /// [showMore] goes after the entries, and is null when they are all shown.
  final Widget Function(
    BuildContext context,
    List<ActivityEntry> entries,
    String? within,
    Widget? showMore,
  )
  builder;

  @override
  State<_Ended> createState() => _EndedState();
}

class _EndedState extends State<_Ended> {
  var _limit = _endedPage;

  @override
  Widget build(BuildContext context) {
    final _Ended(:repository, :paddock, :states) = widget;

    return ListenableBuilder(
      listenable: repository.settings,
      builder: (context, _) => StreamBuilder<List<ActivityEntry>>(
        initialData: _latestEnded(repository, paddock.id, states, _limit),
        stream: _watchEnded(repository, paddock.id, states, _limit),
        builder: (context, snapshot) {
          final all = snapshot.data ?? const <ActivityEntry>[];
          final more = all.length > _limit;
          return widget.builder(
            context,
            more ? all.sublist(0, _limit) : all,
            repository.settings.retention.within,
            more
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => setState(() => _limit += _endedPage),
                      child: const Text('Show more'),
                    ),
                  )
                : null,
          );
        },
      ),
    );
  }
}

/// A section's title, with an action beside it, over a rule.
class _HeadedSection extends StatelessWidget {
  const _HeadedSection({
    required this.title,
    this.action,
    required this.children,
  });

  final String title;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            ?action,
          ],
        ),
        const Divider(),
        ...children,
      ],
    );
  }
}

/// Each tag standing here, linking to its own page. A big mob's are cut
/// short until asked for.
class _TagChips extends StatefulWidget {
  const _TagChips({required this.tags});

  final List<TagStatus> tags;

  @override
  State<_TagChips> createState() => _TagChipsState();
}

class _TagChipsState extends State<_TagChips> {
  static const _shown = 24;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final tags = widget.tags;

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final status in _all ? tags : tags.take(_shown))
          ActionChip(
            avatar: const Icon(Icons.sell_outlined, size: 18),
            label: Text(status.tag.tagNumber.display),
            tooltip: status.stockClass?.label,
            onPressed: () => openTier(
              context,
              tagPath(status.tag.id),
              preload: preloadTag(RepositoryScope.of(context), status.tag.id),
            ),
          ),
        if (!_all && tags.length > _shown)
          TextButton(
            onPressed: () => setState(() => _all = true),
            child: Text('Show all ${tags.length}'),
          ),
      ],
    );
  }
}

/// A link from a header card to the paddock on the map, or to drawing it
/// there, in the card's own colours.
class _MapLink extends StatelessWidget {
  const _MapLink({required this.paddockId, required this.drawn});

  final String paddockId;
  final bool drawn;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        visualDensity: VisualDensity.compact,
      ),
      onPressed: () =>
          context.go(mapLocation(paddockId: paddockId, draw: !drawn)),
      icon: Icon(drawn ? Icons.map_outlined : Icons.draw_outlined),
      label: Text(drawn ? 'Show on map' : 'Draw on map'),
    ),
  );
}
