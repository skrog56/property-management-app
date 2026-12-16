import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_settings.dart';
import '../../data/livestock_repository.dart';
import '../../data/repository_scope.dart';
import '../../shell/figure.dart';
import '../../shell/focus_ring.dart';
import '../../shell/form_dialog.dart';
import '../../shell/tier_route.dart';
import '../properties/paddock_page.dart';
import '../properties/mob_menu.dart';
import '../properties/paths.dart';
import '../properties/property_page.dart';
import '../templates/class_line.dart';
import '../transfers/movement_dialog.dart';
import 'farm_map.dart';

/// A mob dragged from a paddock's details onto the map.
typedef MobDrag = ({MappedPaddock from, MobLine mob});

/// What is chosen on the map, beside it or below it, or with nothing chosen an
/// index of everything, drawn or not, which is how an undrawn one is reached.
class MapDetails extends StatelessWidget {
  const MapDetails({
    super.key,
    required this.map,
    required this.chosen,
    required this.onChoose,
    required this.onDraw,
    this.dropOn,
    this.onDragStarted,
    this.onDragEnd,
    this.dense = false,
  });

  final FarmMap map;
  final MapItem? chosen;
  final ValueChanged<MapItem?> onChoose;

  /// Starts drawing the boundary of a property or paddock.
  final ValueChanged<MapItem> onDraw;

  /// Where a mob dragged from the details would go, as the map finds it.
  final ValueListenable<MappedPaddock?>? dropOn;

  /// Called as a mob starts to be dragged, and as it is let go.
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnd;

  /// Docked under the map on a narrow window, where it has to stay short.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final settings = RepositoryScope.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => switch (chosen) {
        PaddockItem(:final id) => switch (map.paddock(id)) {
          final paddock? => _PaddockDetails(
            paddock: paddock,
            unit: settings.areaUnit,
            dense: dense,
            onChoose: onChoose,
            onDraw: () => onDraw(paddock.item),
            dropOn: dropOn,
            onDragStarted: onDragStarted,
            onDragEnd: onDragEnd,
          ),
          null => _Gone(onChoose: onChoose),
        },
        PropertyItem(:final id) => switch (map.property(id)) {
          final property? => _PropertyDetails(
            property: property,
            unit: settings.areaUnit,
            dense: dense,
            onChoose: onChoose,
            onDraw: () => onDraw(property.item),
          ),
          null => _Gone(onChoose: onChoose),
        },
        null => _Index(map: map, onChoose: onChoose),
      },
    );
  }
}

/// A head count, its unit included.
String _head(int head) => '${figure(head)} head';

String _paddocks(int count) =>
    '${figure(count)} ${count == 1 ? 'paddock' : 'paddocks'}';

class _PaddockDetails extends StatelessWidget {
  const _PaddockDetails({
    required this.paddock,
    required this.unit,
    required this.dense,
    required this.onChoose,
    required this.onDraw,
    required this.dropOn,
    required this.onDragStarted,
    required this.onDragEnd,
  });

  final ValueListenable<MappedPaddock?>? dropOn;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnd;

  final MappedPaddock paddock;
  final AreaUnit unit;
  final bool dense;
  final ValueChanged<MapItem?> onChoose;
  final VoidCallback onDraw;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mobs = paddock.summary.mobs;
    final repository = RepositoryScope.of(context);

    return _Details(
      icon: Icons.grass,
      title: paddock.name,
      subtitle: paddock.property.name,
      onSubtitle: () => onChoose(paddock.property.item),
      facts: [_head(paddock.head), unit.format(paddock.row.hectares)],
      dense: dense,
      onClose: () => onChoose(null),
      notDrawn: paddock.shape == null,
      onDraw: onDraw,
      onRemoveBoundary: paddock.shape == null
          ? null
          : () => _removeBoundary(
              context,
              name: paddock.name,
              remove: () => repository.setPaddockBoundary(paddock.id, null),
            ),
      open: FilledButton.tonalIcon(
        onPressed: () => openTier(
          context,
          paddockPath(paddock.property.id, paddock.id),
          preload: preloadPaddock(repository, paddock.id),
        ),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open paddock'),
      ),
      record: OutlinedButton.icon(
        onPressed: () => showMovementDialog(
          context,
          repository: repository,
          propertyId: paddock.property.id,
          fromPaddockId: paddock.id,
        ),
        icon: const Icon(Icons.swap_horiz),
        label: const Text('Record movement'),
      ),
      children: [
        if (mobs.isEmpty)
          Text(
            'This paddock is empty.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          StreamBuilder<List<TagStatus>>(
            initialData: repository.latestTagsIn(paddock.id),
            stream: repository.watchTagsIn(paddock.id),
            builder: (context, snapshot) {
              final tags = snapshot.data ?? const <TagStatus>[];
              return Column(
                children: [
                  for (final mob in mobs)
                    _MobRow(
                      drag: (from: paddock, mob: mob),
                      dropOn: dropOn,
                      onDragStarted: onDragStarted,
                      onDragEnd: onDragEnd,
                      child: Row(
                        children: [
                          if (dropOn != null) ...[
                            Icon(
                              Icons.drag_indicator,
                              size: 20,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: ClassLine(mob.stockClass, maxLines: 1),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            figure(mob.head),
                            style: theme.textTheme.titleSmall,
                          ),
                          MobMenu(
                            mob: mob,
                            paddock: paddock.row,
                            tagged: tags
                                .where(
                                  (t) => t.stockClass?.id == mob.stockClass.id,
                                )
                                .length,
                            repository: repository,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _PropertyDetails extends StatelessWidget {
  const _PropertyDetails({
    required this.property,
    required this.unit,
    required this.dense,
    required this.onChoose,
    required this.onDraw,
  });

  final MappedProperty property;
  final AreaUnit unit;
  final bool dense;
  final ValueChanged<MapItem?> onChoose;
  final VoidCallback onDraw;

  @override
  Widget build(BuildContext context) {
    final repository = RepositoryScope.of(context);

    return _Details(
      icon: Icons.home_work_outlined,
      title: property.name,
      subtitle: property.row.pic == null ? null : 'PIC ${property.row.pic}',
      facts: [
        _head(property.head),
        _paddocks(property.paddocks.length),
        if (property.shape case final shape?) unit.format(shape.hectares),
      ],
      dense: dense,
      onClose: () => onChoose(null),
      notDrawn: property.shape == null,
      onDraw: onDraw,
      onRemoveBoundary: property.shape == null
          ? null
          : () => _removeBoundary(
              context,
              name: property.name,
              remove: () => repository.setPropertyBoundary(property.id, null),
            ),
      open: FilledButton.tonalIcon(
        onPressed: () => openTier(
          context,
          propertyPath(property.id),
          preload: preloadProperty(repository, property.id),
        ),
        icon: const Icon(Icons.open_in_new),
        label: const Text('Open property'),
      ),
      children: [
        for (final paddock in property.paddocks)
          _ItemTile(
            icon: Icons.grass,
            name: paddock.name,
            head: paddock.head,
            drawn: paddock.shape != null,
            onTap: () => onChoose(paddock.item),
          ),
      ],
    );
  }
}

/// The frame both kinds of details share: a heading, its facts, the way to
/// its page, and what it holds.
class _Details extends StatelessWidget {
  const _Details({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.facts,
    required this.dense,
    required this.onClose,
    required this.notDrawn,
    required this.onDraw,
    required this.onRemoveBoundary,
    required this.open,
    required this.children,
    this.onSubtitle,
    this.record,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onSubtitle;
  final List<String> facts;
  final bool dense;
  final VoidCallback onClose;
  final bool notDrawn;
  final VoidCallback onDraw;
  final VoidCallback? onRemoveBoundary;
  final Widget open;

  /// Opens the movement form on what is chosen.
  final Widget? record;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
      children: [
        Row(
          children: [
            Icon(icon, color: colors.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle case final subtitle?)
                    Ringed(
                      shape: Ringed.link,
                      child: InkWell(
                        onTap: onSubtitle,
                        child: Text(
                          subtitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: onSubtitle == null
                                ? colors.onSurfaceVariant
                                : colors.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (onRemoveBoundary != null)
              PopupMenuButton<VoidCallback>(
                tooltip: 'More',
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: onRemoveBoundary,
                    child: const Text('Remove boundary'),
                  ),
                ],
              ),
            if (dense)
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: onClose,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 8, 0),
          child: Text(facts.join(' · '), style: theme.textTheme.titleMedium),
        ),
        if (notDrawn)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 8, 0),
            child: Text(
              'Not on the map yet: its boundary hasn’t been drawn.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 8, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              open,
              ?record,
              OutlinedButton.icon(
                onPressed: onDraw,
                icon: const Icon(Icons.draw_outlined),
                label: Text(notDrawn ? 'Draw boundary' : 'Redraw boundary'),
              ),
            ],
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Every property and its paddocks, each choosing itself on the map.
class _Index extends StatelessWidget {
  const _Index({required this.map, required this.onChoose});

  final FarmMap map;
  final ValueChanged<MapItem?> onChoose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (map.properties.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No properties yet.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final property in map.properties) ...[
          _ItemTile(
            icon: Icons.home_work_outlined,
            name: property.name,
            head: property.head,
            drawn: property.shape != null,
            onTap: () => onChoose(property.item),
            bold: true,
          ),
          for (final paddock in property.paddocks)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 24),
              child: _ItemTile(
                icon: Icons.grass,
                name: paddock.name,
                head: paddock.head,
                drawn: paddock.shape != null,
                onTap: () => onChoose(paddock.item),
              ),
            ),
        ],
      ],
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.icon,
    required this.name,
    required this.head,
    required this.drawn,
    required this.onTap,
    this.bold = false,
  });

  final IconData icon;
  final String name;
  final int head;
  final bool drawn;
  final VoidCallback onTap;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Ringed(
      shape: Ringed.tile,
      child: ListTile(
        dense: true,
        leading: Icon(icon),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: bold ? const TextStyle(fontWeight: FontWeight.w600) : null,
        ),
        subtitle: drawn ? null : const Text('Not drawn'),
        trailing: Text(_head(head), style: theme.textTheme.labelLarge),
        onTap: onTap,
      ),
    );
  }
}

/// A link to something since removed.
class _Gone extends StatelessWidget {
  const _Gone({required this.onChoose});

  final ValueChanged<MapItem?> onChoose;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text('This is no longer here.'),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: () => onChoose(null),
          child: const Text('Show everything'),
        ),
      ),
    ],
  );
}

Future<void> _removeBoundary(
  BuildContext context, {
  required String name,
  required Future<void> Function() remove,
}) => showFormDialog<void>(
  context,
  builder: (context) => FormDialog(
    title: 'Remove the boundary of $name?',
    actionLabel: 'Remove',
    onAction: () async {
      await remove();
      if (context.mounted) Navigator.of(context).pop();
    },
    children: const [
      Text('It leaves the map. Its area and its livestock stay as they are.'),
    ],
  ),
);

/// What a shape holds, for the pin over it while the pointer is on it.
class HoverCard extends StatelessWidget {
  const HoverCard({
    super.key,
    required this.map,
    required this.item,
    this.hint,
  });

  final FarmMap map;
  final MapItem item;

  /// How to choose it, for a keyboard.
  final String? hint;

  static const _mobsShown = 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unit = RepositoryScope.of(context).settings.areaUnit;

    final (title, subtitle, facts, mobs) =
        switch (item) {
          PaddockItem(:final id) => switch (map.paddock(id)) {
            final p? => (
              p.name,
              p.property.name,
              [_head(p.head), unit.format(p.row.hectares)],
              p.summary.mobs,
            ),
            null => null,
          },
          PropertyItem(:final id) => switch (map.property(id)) {
            final p? => (
              p.name,
              p.row.pic == null ? null : 'PIC ${p.row.pic}',
              [
                _head(p.head),
                _paddocks(p.paddocks.length),
                if (p.shape case final shape?) unit.format(shape.hectares),
              ],
              const <Never>[],
            ),
            null => null,
          },
        } ??
        (null, null, const <String>[], const <Never>[]);
    if (title == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          if (subtitle != null)
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 4),
          Text(facts.join(' · '), style: theme.textTheme.bodyMedium),
          for (final mob in mobs.take(_mobsShown))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: ClassLine(
                mob.stockClass,
                text: '${figure(mob.head)} ${mob.label}',
                iconSize: 16,
                style: theme.textTheme.bodySmall,
                maxLines: 1,
              ),
            ),
          if (mobs.length > _mobsShown)
            Text(
              'and ${mobs.length - _mobsShown} more',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          if (hint case final hint?) ...[
            const SizedBox(height: 8),
            Text(
              hint,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A mob in a paddock's details, dragged onto another paddock on the map to
/// move it there. A mouse drags it at once; a finger after a long press, so
/// a swipe still scrolls the details.
class _MobRow extends StatelessWidget {
  const _MobRow({
    required this.drag,
    required this.dropOn,
    required this.onDragStarted,
    required this.onDragEnd,
    required this.child,
  });

  final MobDrag drag;
  final ValueListenable<MappedPaddock?>? dropOn;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dropOn = this.dropOn;
    if (dropOn == null) return child;
    final feedback = _MobCard(drag: drag, dropOn: dropOn);
    final faded = Opacity(opacity: 0.4, child: child);
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: _ByMouse<MobDrag>(
        data: drag,
        onDragStarted: onDragStarted,
        onDragEnd: (_) => onDragEnd?.call(),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: feedback,
        childWhenDragging: faded,
        child: _ByTouch<MobDrag>(
          data: drag,
          onDragStarted: onDragStarted,
          onDragEnd: (_) => onDragEnd?.call(),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: feedback,
          childWhenDragging: faded,
          child: child,
        ),
      ),
    );
  }
}

const _mouse = {PointerDeviceKind.mouse, PointerDeviceKind.trackpad};

class _ByMouse<T extends Object> extends Draggable<T> {
  const _ByMouse({
    required super.child,
    required super.feedback,
    super.data,
    super.onDragStarted,
    super.onDragEnd,
    super.childWhenDragging,
    super.dragAnchorStrategy,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) =>
      ImmediateMultiDragGestureRecognizer(supportedDevices: _mouse)
        ..onStart = onStart;
}

class _ByTouch<T extends Object> extends LongPressDraggable<T> {
  const _ByTouch({
    required super.child,
    required super.feedback,
    super.data,
    super.onDragStarted,
    super.onDragEnd,
    super.childWhenDragging,
    super.dragAnchorStrategy,
  });

  @override
  DelayedMultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) =>
      DelayedMultiDragGestureRecognizer(
          delay: delay,
          supportedDevices: {
            for (final kind in PointerDeviceKind.values)
              if (!_mouse.contains(kind)) kind,
          },
        )
        ..onStart = (position) {
          final drag = onStart(position);
          if (drag != null && hapticFeedbackOnStart) {
            HapticFeedback.selectionClick();
          }
          return drag;
        };
}

/// What follows the pointer while a mob is dragged: the mob, and where it
/// would go if dropped there.
class _MobCard extends StatelessWidget {
  const _MobCard({required this.drag, required this.dropOn});

  final MobDrag drag;
  final ValueListenable<MappedPaddock?> dropOn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Transform.translate(
      // Beside the pointer, which would otherwise hide what it is over.
      offset: const Offset(16, 16),
      child: Material(
        elevation: 6,
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: ClassLine(drag.mob.stockClass, maxLines: 1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      figure(drag.mob.head),
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
                ValueListenableBuilder(
                  valueListenable: dropOn,
                  builder: (context, to, _) => Text(
                    to == null
                        ? 'Drop on another paddock in ${drag.from.property.name}'
                        : 'Move to ${to.name}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: to == null
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
