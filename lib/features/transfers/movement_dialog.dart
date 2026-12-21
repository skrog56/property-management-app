import 'package:flutter/material.dart';

import '../../data/app_database.dart';
import '../../data/livestock_repository.dart';
import '../../data/tables.dart';
import '../../data/tag_numbers.dart';
import '../../shell/focus_ring.dart';
import '../../shell/form_dialog.dart';
import '../tags/tag_field.dart';
import '../tags/tag_labels.dart';
import '../templates/class_line.dart';
import '../../shell/search_picker.dart';

Future<void> showMovementDialog(
  BuildContext context, {
  required LivestockRepository repository,
  String? propertyId,
  String? fromPaddockId,
}) {
  return showFormDialog<void>(
    context,
    builder: (context) => _MovementDialog(
      repository: repository,
      propertyId: propertyId,
      fromPaddockId: fromPaddockId,
    ),
  );
}

/// Records a death in [paddock]: an end state, fixed to died. Given [mob], it
/// starts chosen.
Future<void> showDeathDialog(
  BuildContext context, {
  required LivestockRepository repository,
  required Paddock paddock,
  MobLine? mob,
}) {
  return showFormDialog<void>(
    context,
    builder: (context) => _MovementDialog(
      repository: repository,
      propertyId: paddock.propertyId,
      fromPaddockId: paddock.id,
      fromClassId: mob?.stockClass.id,
      shortcut: _Shortcut.death,
      title: 'Record death',
      subtitle: paddock.name,
    ),
  );
}

/// Marks head of [mob] ready to sell, or takes them off it when [mob] is
/// already ready to sell.
Future<void> showReadyToSellDialog(
  BuildContext context, {
  required LivestockRepository repository,
  required Paddock paddock,
  required MobLine mob,
}) {
  return showFormDialog<void>(
    context,
    builder: (context) => _MovementDialog(
      repository: repository,
      propertyId: paddock.propertyId,
      fromPaddockId: paddock.id,
      fromClassId: mob.stockClass.id,
      shortcut: _Shortcut.readyToSell,
      title: mob.stockClass.isReadyToSell
          ? 'No longer ready to sell'
          : 'Mark ready to sell',
      subtitle: '${mob.label} in ${paddock.name}',
    ),
  );
}

/// A move of [mob], the whole of it, from [from] to [to], as a mob dragged
/// onto another paddock asks for, or to wherever is chosen, as its *Move…*
/// does. Nothing is fixed: the head, the destination and even the kind can
/// still change.
Future<void> showMoveMobDialog(
  BuildContext context, {
  required LivestockRepository repository,
  required Paddock from,
  required MobLine mob,
  Paddock? to,
}) {
  return showFormDialog<void>(
    context,
    builder: (context) => _MovementDialog(
      repository: repository,
      propertyId: from.propertyId,
      fromPaddockId: from.id,
      fromClassId: mob.stockClass.id,
      kind: MovementKind.move,
      toPaddockId: to?.id,
      head: mob.head,
    ),
  );
}

/// A form opened from a mob for one job. Its kind is fixed, and so are the
/// paddock and whatever else the kind implies.
enum _Shortcut {
  death(MovementKind.endState),
  readyToSell(MovementKind.readyToSell);

  const _Shortcut(this.kind);

  final MovementKind kind;
}

/// The kinds the movement form records. Tag events and ready to sell start
/// from a mob or a tag instead.
const recordableKinds = [
  MovementKind.intake,
  MovementKind.move,
  MovementKind.age,
  MovementKind.endState,
];

extension MovementKindLabel on MovementKind {
  String get label => switch (this) {
    MovementKind.intake => 'Intake',
    MovementKind.move => 'Move',
    MovementKind.age => 'Age',
    MovementKind.endState => 'End',
    MovementKind.tag => 'Tag',
    MovementKind.readyToSell => 'Ready to sell',
  };

  IconData get icon => switch (this) {
    MovementKind.intake => Icons.add_circle_outline,
    MovementKind.move => Icons.swap_horiz,
    MovementKind.age => Icons.update,
    MovementKind.endState => Icons.local_shipping_outlined,
    MovementKind.tag => Icons.sell_outlined,
    MovementKind.readyToSell => Icons.paid_outlined,
  };
}

extension on MovementKind {
  String get tagsLabel => switch (this) {
    MovementKind.move => 'Tags to move',
    MovementKind.age => 'Tags to age',
    MovementKind.readyToSell => 'Tags ready to sell',
    _ => 'Tags to remove',
  };

  bool get takesFrom => this != MovementKind.intake;
  bool get takesTo => this != MovementKind.endState;
}

/// The fields a blocker can find wrong. One that is only empty is not wrong,
/// or the form would open in red.
enum _Field { head, toPaddock, toClass, tags, date }

typedef _Blocker = ({String reason, Set<_Field> wrong});

_Blocker _blocked(String reason, [Set<_Field> wrong = const {}]) =>
    (reason: reason, wrong: wrong);

class _MovementDialog extends StatefulWidget {
  const _MovementDialog({
    required this.repository,
    this.propertyId,
    this.fromPaddockId,
    this.fromClassId,
    this.kind,
    this.toPaddockId,
    this.head,
    this.shortcut,
    this.title = 'Record movement',
    this.subtitle,
  });

  final LivestockRepository repository;

  /// Left out, as from Activity, the form asks which property first.
  final String? propertyId;

  /// Opened from a paddock, the origin is already known.
  final String? fromPaddockId;

  /// Opened from a mob, so is that.
  final String? fromClassId;

  /// The kind to open on, in place of the default, still open to change.
  final MovementKind? kind;

  /// Where a move goes, when that is known too.
  final String? toPaddockId;

  /// The head to begin with.
  final int? head;

  final _Shortcut? shortcut;
  final String title;
  final String? subtitle;

  @override
  State<_MovementDialog> createState() => _MovementDialogState();
}

class _MovementDialogState extends State<_MovementDialog> {
  late final _head = TextEditingController(
    text: _death ? '1' : widget.head?.toString() ?? '',
  );
  final _note = TextEditingController();
  late final _date = TextEditingController(text: shortDate(_day));
  late final _tags = TagSelection(widget.repository)..addListener(_onTags);

  late MovementKind _kind =
      widget.shortcut?.kind ??
      widget.kind ??
      switch (widget.repository.settings.movementKind) {
        final kind when recordableKinds.contains(kind) => kind,
        _ => MovementKind.move,
      };
  List<Property> _properties = const [];
  String? _propertyId;
  List<Paddock> _paddocks = const [];
  List<StockClass> _classes = const [];
  List<MobLine> _mobs = const [];
  List<TagStatus> _paddockTags = const [];

  String? _fromPaddockId;
  String? _toPaddockId;
  String? _fromClassId;
  String? _toClassId;
  late EndState _endState = _death
      ? EndState.died
      : widget.repository.settings.endState;
  DateTime _day = DateUtils.dateOnly(DateTime.now());

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _head.dispose();
    _note.dispose();
    _date.dispose();
    _tags.dispose();
    super.dispose();
  }

  void _onTags() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final classes = await widget.repository.allClasses();
    // A property without paddocks has nothing to record against.
    final properties = widget.propertyId == null
        ? [
            for (final s
                in await widget.repository.watchPropertySummaries().first)
              if (s.paddockCount > 0) s.property,
          ]
        : const <Property>[];
    // The default only while it still has paddocks to record against.
    final preferred = widget.repository.settings.defaultPropertyId;
    final propertyId =
        widget.propertyId ??
        (properties.any((p) => p.id == preferred) ? preferred : null) ??
        (properties.length == 1 ? properties.single.id : null);
    final paddocks = propertyId == null
        ? const <Paddock>[]
        : await widget.repository.paddocksIn(propertyId);
    if (!mounted) return;
    setState(() {
      _properties = properties;
      _propertyId = propertyId;
      _paddocks = paddocks;
      _classes = classes;
      _loading = false;
    });
    if (widget.fromPaddockId != null) {
      await _selectFromPaddock(widget.fromPaddockId);
      if (!mounted) return;
      // A death from the paddock rather than a mob needs no choice when only
      // one mob is there.
      final start =
          widget.fromClassId ??
          (_death && _mobs.length == 1 ? _mobs.single.stockClass.id : null);
      if (_mobs.any((m) => m.stockClass.id == start)) _selectFromClass(start);
      if (_kind == MovementKind.intake) {
        setState(() => _toPaddockId = _impliedTo(_kind));
      }
      if (widget.toPaddockId case final to?
          when _kind == MovementKind.move &&
              to != _fromPaddockId &&
              _paddocks.any((p) => p.id == to)) {
        setState(() => _toPaddockId = to);
      }
    }
  }

  bool get _death => widget.shortcut == _Shortcut.death;

  /// Where [kind] goes before anything is chosen: ageing stays in its
  /// paddock, and an intake goes into the paddock the form is about.
  String? _impliedTo(MovementKind kind) => switch (kind) {
    MovementKind.age || MovementKind.intake => _fromPaddockId,
    _ => null,
  };

  Future<void> _selectProperty(String? id) async {
    if (id == _propertyId) return;
    setState(() {
      _propertyId = id;
      _paddocks = const [];
      _toPaddockId = null;
    });
    await _selectFromPaddock(null);
    if (id == null) return;
    final paddocks = await widget.repository.paddocksIn(id);
    if (!mounted || _propertyId != id) return;
    setState(() => _paddocks = paddocks);
  }

  Future<void> _selectFromPaddock(String? id) async {
    setState(() {
      _fromPaddockId = id;
      _fromClassId = null;
      _mobs = const [];
      _paddockTags = const [];
    });
    _tags.mob = const [];
    if (id == null) return;
    final mobs = await widget.repository.mobsIn(id);
    final tags = await widget.repository.tagsIn(id);
    if (!mounted) return;
    setState(() {
      _mobs = mobs;
      _paddockTags = tags;
    });
  }

  /// Aging keeps the mob where it is and follows the template's chain, so the
  /// destination is implied rather than asked for. Ready to sell keeps it
  /// there too, and its class has only one way to go.
  void _selectFromClass(String? id) {
    setState(() {
      _fromClassId = id;
      if (_kind == MovementKind.age) {
        _toPaddockId = _fromPaddockId;
        final next = _classes
            .where((c) => c.id == id)
            .map((c) => c.row.agesIntoClassId)
            .firstOrNull;
        // The dropdown asserts on a value it does not list.
        _toClassId = _ageTargets.any((c) => c.id == next) ? next : null;
      } else if (_kind == MovementKind.move) {
        _toClassId = id;
      } else if (_kind == MovementKind.readyToSell) {
        _toPaddockId = _fromPaddockId;
        final c = _mob?.stockClass;
        _toClassId = c == null
            ? null
            : c.isReadyToSell
            ? c.row.readyToSellOfClassId
            : c.readyToSellClassId;
      }
    });
    _tags.mob = _mobTags;
    _chooseWholeMobIfNeeded();
  }

  void _selectKind(MovementKind kind) {
    // Intake's tags are new and the others' come from the mob, so neither
    // carries over to the other.
    if (kind.takesFrom != _kind.takesFrom) {
      _tags
        ..clear()
        ..draft = '';
    }
    setState(() {
      _kind = kind;
      _toClassId = kind == MovementKind.move ? _fromClassId : null;
      _toPaddockId = _impliedTo(kind);
    });
    _tags.mob = kind.takesFrom ? _mobTags : const [];
    _chooseWholeMobIfNeeded();
  }

  List<TagStatus> get _mobTags => [
    for (final status in _paddockTags)
      if (status.stockClass?.id == _fromClassId) status,
  ];

  MobLine? get _mob =>
      _mobs.where((m) => m.stockClass.id == _fromClassId).firstOrNull;

  /// Marking ready to sell goes through a mob's shortcut, so it is always
  /// recorded as that kind.
  List<StockClass> get _ageTargets => [
    for (final c in _classes)
      if (!c.isReadyToSell) c,
  ];

  /// Today records now. A past day records at its end, after anything else
  /// recorded for it, since nobody is asked for the time.
  DateTime? get _occurredAt {
    if (!_death || DateUtils.isSameDay(_day, DateTime.now())) return null;
    return DateTime(_day.year, _day.month, _day.day, 23, 59, 59);
  }

  /// When the last of the chosen tags last moved, which a death cannot be
  /// dated before.
  DateTime? get _lastTagMove {
    DateTime? last;
    for (final status in _tags.mob) {
      if (!_tags.isChosen(status.tag.tagNumber)) continue;
      if (last == null || status.occurredAt.isAfter(last)) {
        last = status.occurredAt;
      }
    }
    return last;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = picked;
      _date.text = shortDate(picked);
    });
  }

  /// Moving more head than the mob has untagged takes some of its tags along.
  /// When that is all of them, there is nothing to choose.
  void _chooseWholeMobIfNeeded() {
    final head = int.tryParse(_head.text.trim());
    if (!_kind.takesFrom || head == null || _tags.mob.isEmpty) return;
    if (head - _untagged >= _tags.mob.length) _tags.chooseWholeMob();
  }

  int get _available => _mob?.head ?? 0;

  int get _untagged => _available - _tags.mob.length;

  /// Left blank, the head is one per tag.
  int? get _headValue =>
      int.tryParse(_head.text.trim()) ??
      (_tags.count == 0 ? null : _tags.count);

  String? get _headHelper {
    final parts = [
      if (_kind.takesFrom && _fromClassId != null) '$_available available',
      if (_kind.takesFrom && _tags.mob.isNotEmpty) '${_tags.mob.length} tagged',
      if (_head.text.trim().isEmpty && _tags.count > 0)
        'blank means ${_tags.count}, one per tag',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  _Blocker? get _blocker {
    if (_propertyId == null) return _blocked('Choose a property');
    final head = _headValue;
    if (head == null || head <= 0) return _blocked('Enter a head count');
    if (_kind.takesFrom && _fromPaddockId == null) {
      return _blocked('Choose a paddock');
    }
    if (_kind.takesFrom && _fromClassId == null) {
      return _blocked('Choose a mob');
    }
    if (_kind.takesFrom && head > _available) {
      return _blocked('Only $_available head available', {_Field.head});
    }
    if (_kind.takesTo && _toPaddockId == null) {
      return _blocked('Choose a destination');
    }
    if (_kind.takesTo && _toClassId == null) return _blocked('Choose a class');
    if (_kind == MovementKind.move && _fromPaddockId == _toPaddockId) {
      return _blocked('Pick a different destination paddock', {
        _Field.toPaddock,
      });
    }
    if (_kind == MovementKind.age && _fromClassId == _toClassId) {
      return _blocked('Pick a different class to age into', {_Field.toClass});
    }
    if (_tags.draftUnfinished) return _blocked('Finish the typed tag');
    if (_tags.pending) return _blocked('Checking tags…');
    if (_tags.hasElsewhere) {
      return _blocked('Remove tags recorded elsewhere', {_Field.tags});
    }
    if (_tags.count > head) {
      return _blocked('More tags than head', {_Field.head, _Field.tags});
    }
    if (_kind.takesFrom) {
      final short = head - _tags.carried - _untagged;
      if (short > 0) {
        return _blocked('Select $short more ${short == 1 ? 'tag' : 'tags'}');
      }
    }
    if (_lastTagMove case final last?
        when last.isAfter(_occurredAt ?? DateTime.now())) {
      return _blocked(
        'A chosen tag moved on ${shortDate(last)}, after that date',
        {_Field.date},
      );
    }
    return null;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    // What is typed is recorded too, once it is checked as Enter checks it.
    await _tags.commitDraft();
    if (!mounted) return;
    if (_blocker != null) {
      setState(() => _saving = false);
      return;
    }
    try {
      await widget.repository.record(
        kind: _kind,
        head: _headValue!,
        fromPaddockId: _kind.takesFrom ? _fromPaddockId : null,
        fromClassId: _kind.takesFrom ? _fromClassId : null,
        toPaddockId: _kind.takesTo ? _toPaddockId : null,
        toClassId: _kind.takesTo ? _toClassId : null,
        endState: _kind == MovementKind.endState ? _endState : null,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        occurredAt: _occurredAt,
        tags: _tags.chosen,
      );
      if (mounted) Navigator.of(context).pop();
    } on LedgerConflict catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return FormDialog(
        title: widget.title,
        subtitle: widget.subtitle,
        actionLabel: 'Record',
        children: const [
          SizedBox(
            height: 240,
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }

    final blocker = _blocker;
    final wrong = blocker?.wrong ?? const {};
    final shortcut = widget.shortcut;

    return FormDialog(
      title: widget.title,
      subtitle: widget.subtitle,
      actionLabel: 'Record',
      onAction: _saving ? null : _save,
      blocker: blocker?.reason,
      children: [
        if (widget.propertyId == null) ...[
          SearchPicker<String>(
            label: 'Property',
            value: _propertyId,
            onChanged: _selectProperty,
            entries: [
              for (final p in _properties)
                SearchEntry(p.id, p.name, alsoFoundBy: p.pic),
            ],
            emptyHint: 'No paddocks yet',
          ),
          const SizedBox(height: 16),
        ],
        if (shortcut == null) ...[
          // Icons alone: four labels do not fit a phone-width dialog. A tick
          // in place of the selected icon would hide which kind it is.
          SegmentedButton<MovementKind>(
            segments: [
              for (final kind in recordableKinds)
                ButtonSegment(
                  value: kind,
                  icon: Ringed(fromAbove: true, child: Icon(kind.icon)),
                  tooltip: kind.label,
                ),
            ],
            showSelectedIcon: false,
            selected: {_kind},
            onSelectionChanged: (s) => _selectKind(s.first),
          ),
          const SizedBox(height: 16),
        ],

        if (_kind.takesFrom) ...[
          if (shortcut == null) ...[
            _PaddockField(
              label: _kind == MovementKind.intake ? 'Paddock' : 'From paddock',
              paddocks: _paddocks,
              value: _fromPaddockId,
              onChanged: _selectFromPaddock,
            ),
            const SizedBox(height: 12),
          ],
          if (shortcut != _Shortcut.readyToSell) ...[
            SearchPicker<String>(
              label: 'Mob',
              value: _fromClassId,
              onChanged: _selectFromClass,
              entries: [
                for (final mob in _mobs)
                  classEntry(
                    mob.stockClass,
                    label: '${mob.head} × ${mob.label}',
                  ),
              ],
              emptyHint: _fromPaddockId == null
                  ? 'Choose a paddock first'
                  : 'This paddock is empty',
            ),
            const SizedBox(height: 12),
          ],
        ],

        if (_kind == MovementKind.intake || _kind == MovementKind.age) ...[
          SearchPicker<String>(
            key: ValueKey(_kind),
            label: _kind == MovementKind.age ? 'Ages into' : 'Class',
            entries: [
              for (final c
                  in _kind == MovementKind.age ? _ageTargets : _classes)
                classEntry(c),
            ],
            value: _toClassId,
            wrong: wrong.contains(_Field.toClass),
            onChanged: (id) => setState(() => _toClassId = id),
            emptyHint: 'No classes yet: add one in Templates',
          ),
          const SizedBox(height: 12),
        ],

        if (_kind == MovementKind.intake || _kind == MovementKind.move) ...[
          _PaddockField(
            label: _kind == MovementKind.intake ? 'Into' : 'To paddock',
            paddocks: _paddocks,
            value: _toPaddockId,
            wrong: wrong.contains(_Field.toPaddock),
            onChanged: (id) => setState(() => _toPaddockId = id),
          ),
          const SizedBox(height: 12),
        ],

        if (_kind == MovementKind.endState && shortcut == null) ...[
          DropdownButtonFormField<EndState>(
            initialValue: _endState,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Destination'),
            onChanged: (v) => setState(() => _endState = v!),
            items: [
              for (final state in EndState.values)
                DropdownMenuItem(value: state, child: Text(state.name)),
            ],
          ),
          const SizedBox(height: 12),
        ],

        if (_death) ...[
          TextField(
            controller: _date,
            readOnly: true,
            decoration: InputDecoration(
              labelText: 'Date',
              suffixIcon: const Icon(Icons.calendar_today_outlined),
              error: wrong.contains(_Field.date) ? wrongField : null,
            ),
            onTap: _pickDate,
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _head,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Head',
            helperText: _headHelper,
            error: wrong.contains(_Field.head) ? wrongField : null,
          ),
          onChanged: (_) {
            setState(() {});
            _chooseWholeMobIfNeeded();
          },
        ),
        const SizedBox(height: 12),
        // A mob's tags are still offered with tags off, or its tagged head
        // could not leave.
        if (!_kind.takesFrom && widget.repository.settings.usesTags) ...[
          TagField(
            selection: _tags,
            label: 'Tags to add (optional)',
            wrong: wrong.contains(_Field.tags),
          ),
          const SizedBox(height: 12),
        ] else if (_tags.mob.isNotEmpty) ...[
          TagPicker(
            selection: _tags,
            label: _kind == MovementKind.readyToSell && _unmarking
                ? 'Tags no longer ready to sell'
                : _kind.tagsLabel,
            wrong: wrong.contains(_Field.tags),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _note,
          decoration: InputDecoration(
            labelText: _death ? 'Cause or note (optional)' : 'Note (optional)',
          ),
        ),
      ],
    );
  }

  bool get _unmarking => _mob?.stockClass.isReadyToSell ?? false;
}

class _PaddockField extends StatelessWidget {
  const _PaddockField({
    required this.label,
    required this.paddocks,
    required this.value,
    required this.onChanged,
    this.wrong = false,
  });

  final String label;
  final List<Paddock> paddocks;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    return SearchPicker<String>(
      label: label,
      value: value,
      onChanged: onChanged,
      entries: [for (final p in paddocks) SearchEntry(p.id, p.name)],
      emptyHint: 'No paddocks yet',
      wrong: wrong,
    );
  }
}
