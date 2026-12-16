import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/app_database.dart';
import '../../data/livestock_repository.dart';
import '../../data/repository_scope.dart';
import '../../data/tables.dart';
import '../../data/tag_numbers.dart';
import '../../shell/action_button.dart';
import '../../shell/focus_ring.dart';
import '../../shell/tier_route.dart';
import '../properties/paddock_page.dart';
import '../properties/paths.dart';
import '../tags/paths.dart';
import '../tags/tag_labels.dart';
import '../tags/tag_page.dart';
import '../transfers/movement_dialog.dart';
import 'paths.dart';

/// Every movement, newest first, a page at a time, or only those in or out of
/// one paddock.
class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, this.paddockId});

  final String? paddockId;

  /// How many more each Show older adds.
  static const page = 200;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  var _limit = ActivityPage.page;

  @override
  void didUpdateWidget(ActivityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.paddockId != oldWidget.paddockId) _limit = ActivityPage.page;
  }

  @override
  Widget build(BuildContext context) {
    final repository = RepositoryScope.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: StreamBuilder<List<PropertySummary>>(
        stream: repository.watchPropertySummaries(),
        builder: (context, snapshot) {
          final paddocks = snapshot.data?.any((s) => s.paddockCount > 0);
          if (paddocks != true) return const SizedBox.shrink();
          return ActionButton(
            icon: Icons.swap_horiz,
            label: 'Record movement',
            onPressed: () =>
                showMovementDialog(context, repository: repository),
          );
        },
      ),
      body: StreamBuilder<List<ActivityEntry>>(
        // One past the page, to know whether there is more to show.
        stream: repository.watchActivityEntries(
          paddockId: widget.paddockId,
          limit: _limit + 1,
        ),
        builder: (context, snapshot) {
          final paddockId = widget.paddockId;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (paddockId != null) _PaddockFilter(paddockId),
              Expanded(child: _list(snapshot)),
            ],
          );
        },
      ),
    );
  }

  Widget _list(AsyncSnapshot<List<ActivityEntry>> snapshot) {
    final theme = Theme.of(context);
    final paddockId = widget.paddockId;
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }

    final all = snapshot.data!;
    final more = all.length > _limit;
    final entries = more ? all.sublist(0, _limit) : all;
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            paddockId == null
                ? 'Nothing recorded yet. Every movement you record '
                      'appears here.'
                : 'Nothing has moved in or out of this paddock yet.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, paddockId == null ? 16 : 8, 16, 96),
      itemCount: entries.length + (more ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) => index < entries.length
          ? ActivityTile(entry: entries[index], currentPaddockId: paddockId)
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.expand_more),
                  label: const Text('Show older movements'),
                  onPressed: () => setState(() => _limit += ActivityPage.page),
                ),
              ),
            ),
    );
  }
}

/// Names the paddock Activity is narrowed to, and widens it again.
class _PaddockFilter extends StatelessWidget {
  const _PaddockFilter(this.paddockId);

  final String paddockId;

  @override
  Widget build(BuildContext context) {
    final repository = RepositoryScope.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: StreamBuilder<PaddockSummary?>(
          initialData: repository.latestPaddockSummary(paddockId),
          stream: repository.watchPaddockSummary(paddockId),
          builder: (context, snapshot) {
            final paddock = snapshot.data?.paddock;
            // Two properties may each have a North Paddock.
            return StreamBuilder<Property?>(
              stream: paddock == null
                  ? null
                  : repository.watchProperty(paddock.propertyId),
              builder: (context, property) => InputChip(
                avatar: const Icon(Icons.grass),
                label: Text(
                  paddock == null
                      ? 'One paddock'
                      : [paddock.name, ?property.data?.name].join(' · '),
                  overflow: TextOverflow.ellipsis,
                ),
                deleteButtonTooltipMessage: 'Show all activity',
                onDeleted: () => context.go(activityPath),
              ),
            );
          },
        ),
      ),
    );
  }
}

class ActivityTile extends StatelessWidget {
  const ActivityTile({
    super.key,
    required this.entry,
    this.currentPaddockId,
    this.currentTagId,
  });

  final ActivityEntry entry;

  /// The paddock this tile is shown on, which it names without linking.
  final String? currentPaddockId;

  /// Likewise for the tag whose history this is.
  final String? currentTagId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final movement = entry.movement;

    final when = Text(
      [
        _timestamp(movement.occurredAt),
        if (movement.note != null) movement.note!,
      ].join(' · '),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.secondaryContainer,
        child: Icon(
          switch (movement.kind) {
            MovementKind.intake => Icons.add_circle_outline,
            MovementKind.move => Icons.swap_horiz,
            MovementKind.age => Icons.update,
            MovementKind.endState => Icons.local_shipping_outlined,
            MovementKind.tag => Icons.sell_outlined,
            MovementKind.readyToSell => Icons.paid_outlined,
          },
          size: 20,
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '${movement.head} head · '),
            ..._summary(movement),
          ],
        ),
      ),
      subtitle: entry.tags.isEmpty
          ? when
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TagLine(tags: entry.tags, currentTagId: currentTagId),
                when,
              ],
            ),
    );
  }

  /// A class goes after a dot rather than in brackets, since its label
  /// already brackets its template.
  List<InlineSpan> _summary(Movement movement) => switch (movement.kind) {
    MovementKind.intake => [
      const TextSpan(text: 'intake to '),
      _paddock(entry.toPaddock),
      TextSpan(text: ' as ${_label(entry.toClass)}'),
    ],
    MovementKind.move => [
      _paddock(entry.fromPaddock),
      const TextSpan(text: ' → '),
      _paddock(entry.toPaddock),
      TextSpan(text: ' · ${_label(entry.fromClass)}'),
    ],
    MovementKind.age => [
      TextSpan(
        text: '${_label(entry.fromClass)} → ${_label(entry.toClass)} in ',
      ),
      _paddock(entry.fromPaddock),
    ],
    MovementKind.endState => [
      _paddock(entry.fromPaddock),
      TextSpan(
        text:
            ' → ${movement.endState?.name ?? 'removed'} · '
            '${_label(entry.fromClass)}',
      ),
    ],
    MovementKind.tag => [
      TextSpan(text: '${_tagEvent(movement)} in '),
      _paddock(entry.toPaddock),
      TextSpan(text: ' · ${_label(entry.toClass)}'),
    ],
    MovementKind.readyToSell => [
      TextSpan(text: '${_readiness()} in '),
      _paddock(entry.toPaddock),
    ],
  };

  String _label(StockClass? c) => c?.label ?? 'an unknown class';

  /// Named by the class that is not the twin, whichever way it went.
  String _readiness() {
    final marked = entry.toClass?.isReadyToSell ?? false;
    final base = marked ? entry.fromClass : entry.toClass;
    return '${_label(base)} '
        '${marked ? 'marked ready to sell' : 'no longer ready to sell'}';
  }

  String _tagEvent(Movement movement) {
    final removed = entry.tags.where((t) => t.role == TagRole.removed).length;
    if (removed == 0) return 'tagged';
    if (removed < entry.tags.length) return 'tag replaced';
    return movement.head == 1 ? 'tag cancelled' : 'tags cancelled';
  }

  InlineSpan _paddock(Paddock? paddock) {
    if (paddock == null ||
        paddock.deletedAt != null ||
        paddock.id == currentPaddockId) {
      return TextSpan(text: paddock?.name ?? 'a removed paddock');
    }
    return paddockLink(paddock);
  }

  String _timestamp(DateTime at) {
    final local = at.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$d/$m/${local.year} $h:$min';
  }
}

/// The tags a movement touched. A replacement reads old → new.
class _TagLine extends StatefulWidget {
  const _TagLine({required this.tags, this.currentTagId});

  final List<TagRef> tags;
  final String? currentTagId;

  @override
  State<_TagLine> createState() => _TagLineState();
}

class _TagLineState extends State<_TagLine> {
  static const _shown = 6;
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tags = widget.tags;
    final replacement =
        tags.length == 2 &&
        tags.first.role == TagRole.removed &&
        tags.last.role == TagRole.added;
    final visible = _expanded ? tags : tags.take(_shown).toList();
    final hidden = tags.length - visible.length;

    return Text.rich(
      TextSpan(
        children: [
          if (replacement) ...[
            _tag(tags.first.tag),
            const TextSpan(text: ' → '),
            _tag(tags.last.tag),
            if (tags.first.reason case final reason?)
              TextSpan(text: ' · ${reason.label}'),
          ] else
            for (final (i, ref) in visible.indexed) ...[
              if (i > 0) const TextSpan(text: ', '),
              _tag(ref.tag),
              if (ref.reason case final reason?)
                TextSpan(text: ' · ${reason.label}'),
            ],
          if (!replacement && hidden > 0) ...[
            const TextSpan(text: ' '),
            inlineLink(
              '+$hidden more',
              onTap: () => setState(() => _expanded = true),
            ),
          ],
        ],
      ),
    );
  }

  InlineSpan _tag(LivestockTag tag) => tag.id == widget.currentTagId
      ? TextSpan(text: tag.tagNumber.display)
      : tagLink(tag);
}

InlineSpan paddockLink(Paddock paddock) => WidgetSpan(
  alignment: PlaceholderAlignment.baseline,
  baseline: TextBaseline.alphabetic,
  child: Builder(
    builder: (context) => _InlineLink(
      paddock.name,
      onTap: () => openTier(
        context,
        paddockPath(paddock.propertyId, paddock.id),
        preload: preloadPaddock(RepositoryScope.of(context), paddock.id),
      ),
    ),
  ),
);

InlineSpan tagLink(LivestockTag tag) => WidgetSpan(
  alignment: PlaceholderAlignment.baseline,
  baseline: TextBaseline.alphabetic,
  child: Builder(
    builder: (context) => _InlineLink(
      tag.tagNumber.display,
      onTap: () => openTier(
        context,
        tagPath(tag.id),
        preload: preloadTag(RepositoryScope.of(context), tag.id),
      ),
    ),
  ),
);

InlineSpan inlineLink(String text, {required VoidCallback onTap}) => WidgetSpan(
  alignment: PlaceholderAlignment.baseline,
  baseline: TextBaseline.alphabetic,
  child: _InlineLink(text, onTap: onTap),
);

class _InlineLink extends StatelessWidget {
  const _InlineLink(this.text, {required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      link: true,
      child: Ringed(
        shape: Ringed.link,
        child: InkWell(
          onTap: onTap,
          child: Text(
            text,
            style: TextStyle(
              color: colors.primary,
              decoration: TextDecoration.underline,
              decorationColor: colors.primary,
            ),
          ),
        ),
      ),
    );
  }
}
