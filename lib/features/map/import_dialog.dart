import 'package:flutter/material.dart';

import '../../data/boundary.dart';
import '../../data/boundary_fit.dart';
import '../../data/repository_scope.dart';
import '../../shell/form_dialog.dart';
import '../../shell/search_picker.dart';
import 'boundary_editor.dart';
import 'boundary_import.dart';
import 'farm_map.dart';
import 'map_services.dart';

/// Where an imported shape goes: the property's own boundary, a paddock new
/// from it under its name, or a paddock already there.
sealed class _Target {
  const _Target();
}

final class _ToProperty extends _Target {
  const _ToProperty();

  @override
  bool operator ==(Object other) => other is _ToProperty;

  @override
  int get hashCode => (_ToProperty).hashCode;
}

final class _ToNew extends _Target {
  const _ToNew();

  @override
  bool operator ==(Object other) => other is _ToNew;

  @override
  int get hashCode => (_ToNew).hashCode;
}

final class _ToPaddock extends _Target {
  const _ToPaddock(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is _ToPaddock && other.id == id;

  @override
  int get hashCode => Object.hash(_ToPaddock, id);
}

/// Names compared as a person would: case and spacing aside.
String _plain(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Reads boundaries from a file and puts each where it is chosen to go, and
/// gives the property they went to.
class ImportDialog extends StatefulWidget {
  const ImportDialog({
    super.key,
    required this.map,
    required this.chooseFile,
    this.propertyId,
  });

  final FarmMap map;
  final FileChooser chooseFile;

  /// The property chosen on the map, if one is.
  final String? propertyId;

  @override
  State<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<ImportDialog> {
  String? _fileName;
  ImportedFile? _file;
  String? _failure;
  String? _propertyId;
  List<_Target?> _targets = const [];
  bool _saving = false;

  MappedProperty? get _property => widget.map.property(_propertyId);

  @override
  void initState() {
    super.initState();
    _propertyId = widget.propertyId;
  }

  Future<void> _choose() async {
    final chosen = await widget.chooseFile();
    if (chosen == null || !mounted) return;
    setState(() {
      _fileName = chosen.name;
      try {
        _file = readBoundaries(chosen.bytes);
        _failure = null;
      } on ImportFailed catch (failed) {
        _file = null;
        _failure = failed.reason;
      }
      _guessTargets();
    });
  }

  void _chooseProperty(String? id) => setState(() {
    _propertyId = id;
    _guessTargets();
  });

  /// A shape named as a paddock goes to it, and one named as the property to
  /// its boundary; any other is a new paddock, to be unchosen if not wanted.
  void _guessTargets() {
    final shapes = _file?.shapes ?? const [];
    final property = _property;
    if (property == null) {
      _targets = List.filled(shapes.length, null);
      return;
    }
    final paddocks = {for (final p in property.paddocks) _plain(p.name): p.id};
    final targets = <_Target?>[];
    var propertyTaken = false;
    for (final shape in shapes) {
      final name = _plain(shape.name);
      if (paddocks[name] case final id?) {
        targets.add(_ToPaddock(id));
      } else if (!propertyTaken && name == _plain(property.name)) {
        propertyTaken = true;
        targets.add(const _ToProperty());
      } else {
        targets.add(const _ToNew());
      }
    }
    _targets = targets;
  }

  /// The targets two shapes are both aimed at.
  Set<_Target> get _clashes {
    final seen = <_Target>{};
    return {
      for (final target in _targets)
        if (target != null && target is! _ToNew && !seen.add(target)) target,
    };
  }

  String _describe(_Target target) => switch (target) {
    _ToProperty() => 'the property’s boundary',
    _ToNew() => 'a new paddock',
    _ToPaddock(:final id) => widget.map.paddock(id)?.name ?? 'a paddock',
  };

  String? get _blocker {
    final file = _file;
    if (_failure case final failure?) return failure;
    if (file == null) return 'Choose a GeoJSON, KML or KMZ file';
    if (file.shapes.isEmpty) return 'No boundaries found in it';
    if (_property == null) return 'Choose the property they belong to';
    if (_targets.every((t) => t == null)) {
      return 'Choose where at least one goes';
    }
    if (_clashes.firstOrNull case final clash?) {
      return 'Two shapes go to ${_describe(clash)}';
    }
    return null;
  }

  Future<void> _import() async {
    final file = _file!;
    final property = _property!;
    // Each shape as it will be saved, once trimmed to fit.
    final shapes = [for (final shape in file.shapes) shape.boundary];
    final otherProperties = [
      for (final other in widget.map.properties)
        if (other.id != property.id)
          if (other.shape case final shape?) (other.name, shape),
    ];

    // A paddock keeps clear of those drawn already that stay, and of those
    // before it in the file.
    final replaced = {
      for (final t in _targets)
        if (t case _ToPaddock(:final id)) id,
    };
    final kept = [
      for (final paddock in property.paddocks)
        if (!replaced.contains(paddock.id))
          if (paddock.shape case final shape?) (paddock.name, shape),
    ];
    final trims = <(int, String, List<String>, Boundary?)>[];
    for (final (i, t) in _targets.indexed) {
      if (t is! _ToPaddock && t is! _ToNew) continue;
      final name = switch (t) {
        _ToPaddock(:final id) => widget.map.paddock(id)!.name,
        _ => file.shapes[i].name,
      };
      final over = [
        for (final (other, shape) in kept)
          if (shapes[i].partsInside(shape).isNotEmpty) (other, shape),
      ];
      if (over.isNotEmpty) {
        final trimmed = shapes[i].trimmedBy([for (final (_, s) in over) s]);
        trims.add((i, name, [for (final (n, _) in over) n], trimmed));
        if (trimmed != null) shapes[i] = trimmed;
      }
      kept.add((name, shapes[i]));
    }
    if (trims.isNotEmpty) {
      final one = trims.length == 1;
      final names = listed([for (final (_, name, _, _) in trims) name]);
      final trim = await showFormDialog<bool>(
        context,
        builder: (_) => WidenDialog(
          title: one
              ? 'Part of $names overlaps ${listed(trims.single.$3)}'
              : 'Some of the paddocks overlap',
          message: one
              ? 'Paddocks don’t overlap. Trim it back to the edge of '
                    '${listed(trims.single.$3)}, or go back and choose '
                    'differently.'
              : 'Paddocks don’t overlap. Trim $names back to the edges of '
                    'what each overlaps, or go back and choose differently.',
          widenLabel: 'Trim to fit',
          backLabel: 'Go back',
          cannot: switch (trims.where((t) => t.$4 == null).firstOrNull) {
            (_, final name, _, _) => 'Trimming would leave $name in pieces',
            null => null,
          },
        ),
      );
      if (trim != true || !mounted) return;
    }

    var boundary = [
      for (final (i, t) in _targets.indexed)
        if (t is _ToProperty) shapes[i],
    ].firstOrNull;

    // A property keeps clear of the others.
    if (boundary != null) {
      final over = [
        for (final other in otherProperties)
          if (boundary.partsInside(other.$2).isNotEmpty) other,
      ];
      if (over.isNotEmpty) {
        final names = listed([for (final (name, _) in over) name]);
        final trimmed = boundary.trimmedBy([for (final (_, s) in over) s]);
        final trim = await showFormDialog<bool>(
          context,
          builder: (_) => WidenDialog(
            title: 'Part of ${property.name} overlaps $names',
            message:
                'Properties don’t overlap. Trim its boundary back to the '
                'edge of $names, or go back and choose differently.',
            widenLabel: 'Trim to fit',
            backLabel: 'Go back',
            cannot: trimmed == null
                ? 'Trimming would leave it in pieces'
                : null,
          ),
        );
        if (trim != true || trimmed == null || !mounted) return;
        boundary = trimmed;
      }
    }

    // Every paddock as it will be drawn, which must lie within the property.
    final drawn = <String, (String, Boundary)>{
      for (final paddock in property.paddocks)
        if (paddock.shape case final shape?) paddock.id: (paddock.name, shape),
      for (final (i, t) in _targets.indexed)
        if (t case _ToPaddock(:final id))
          id: (widget.map.paddock(id)!.name, shapes[i]),
    };
    final outlines = [
      ...drawn.values,
      for (final (i, t) in _targets.indexed)
        if (t is _ToNew) (file.shapes[i].name, shapes[i]),
    ];
    if (boundary ?? property.shape case final around?) {
      final out = [
        for (final outline in outlines)
          if (!outline.$2.liesWithin(around)) outline,
      ];
      if (out.isNotEmpty) {
        final widened = around.takingIn([for (final (_, shape) in out) shape]);
        final over = widened == null
            ? const <String>[]
            : overlapped(widened, otherProperties);
        final names = listed([for (final (name, _) in out) name]);
        final widen = await showFormDialog<bool>(
          context,
          builder: (_) => WidenDialog(
            title: 'Part of $names is outside ${property.name}',
            message:
                'A paddock lies within its property. Widen the property’s '
                'boundary to take ${out.length == 1 ? 'it' : 'them'} in, or '
                'go back and choose differently.',
            widenLabel: 'Widen and import',
            backLabel: 'Go back',
            cannot: widened == null
                ? out.length == 1
                      ? '$names doesn’t meet ${property.name}’s boundary'
                      : 'Not all of them meet ${property.name}’s boundary'
                : over.isNotEmpty
                ? 'Widening it would overlap ${listed(over)}'
                : null,
          ),
        );
        if (widen != true || widened == null || over.isNotEmpty || !mounted) {
          return;
        }
        boundary = widened;
      }
    }

    setState(() => _saving = true);
    await RepositoryScope.of(context).setBoundaries(
      property.id,
      property: boundary,
      paddocks: {
        for (final (i, t) in _targets.indexed)
          if (t case _ToPaddock(:final id)) id: shapes[i],
      },
      newPaddocks: [
        for (final (i, t) in _targets.indexed)
          if (t is _ToNew) (file.shapes[i].name, shapes[i]),
      ],
    );
    if (mounted) Navigator.of(context).pop(property.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final unit = RepositoryScope.of(context).settings.areaUnit;
    final file = _file;
    final property = _property;
    final clashes = _clashes;
    final blocker = _blocker;

    return FormDialog(
      title: 'Import boundaries',
      subtitle:
          'From a GeoJSON, KML or KMZ file, such as Google Earth or a '
          'farm mapping service saves.',
      actionLabel: 'Import',
      onAction: _saving ? null : _import,
      blocker: blocker,
      children: [
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _choose,
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(_fileName == null ? 'Choose file' : 'Choose another'),
            ),
            const SizedBox(width: 12),
            if (_fileName case final name?)
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted,
                ),
              ),
          ],
        ),
        if (file != null && file.shapes.isNotEmpty) ...[
          const SizedBox(height: 16),
          SearchPicker<String>(
            label: 'Property',
            emptyHint: 'No properties yet',
            value: _propertyId,
            onChanged: _chooseProperty,
            entries: [
              for (final p in widget.map.properties)
                SearchEntry(
                  p.id,
                  p.name,
                  icon: const Icon(Icons.home_work_outlined),
                  alsoFoundBy: p.row.pic,
                ),
            ],
          ),
          if (file.leftOut > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${file.leftOut} more '
              '${file.leftOut == 1 ? 'shape is' : 'shapes are'} left out: '
              'they cross themselves or have too few corners.',
              style: muted,
            ),
          ],
          if (property != null)
            for (final (i, shape) in file.shapes.indexed) ...[
              const SizedBox(height: 16),
              Text(
                '${shape.name} · ${unit.format(shape.boundary.hectares)}',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SearchPicker<_Target>(
                label: 'Goes to',
                emptyHint: 'Nowhere to put it',
                hint: 'Left out',
                optional: true,
                wrong: clashes.contains(_targets[i]),
                value: _targets[i],
                onChanged: (target) => setState(() => _targets[i] = target),
                entries: [
                  SearchEntry(
                    const _ToProperty(),
                    'The boundary of ${property.name}',
                    icon: const Icon(Icons.home_work_outlined),
                  ),
                  SearchEntry(
                    const _ToNew(),
                    'A new paddock, ${shape.name}',
                    icon: const Icon(Icons.add),
                  ),
                  for (final paddock in property.paddocks)
                    SearchEntry(
                      _ToPaddock(paddock.id),
                      paddock.shape == null
                          ? paddock.name
                          : '${paddock.name}, replacing its boundary',
                      icon: const Icon(Icons.grass),
                    ),
                ],
              ),
            ],
        ],
      ],
    );
  }
}
