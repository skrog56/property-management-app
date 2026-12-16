import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/app_settings.dart';
import '../../data/tables.dart';
import '../../shell/figure.dart';
import '../../shell/focus_ring.dart';
import '../templates/species.dart';
import 'farm_map.dart';

/// What colours the paddocks on the map.
enum ColourBy {
  stocked,
  head,
  density,
  rested,
  animal;

  static const _setting = 'map.colourBy';

  static ColourBy of(AppSettings settings) =>
      values.asNameMap()[settings[_setting]] ?? stocked;

  Future<void> keep(AppSettings settings) => settings.put(_setting, name);

  String label(AreaUnit unit) => switch (this) {
    stocked => 'Stocked or empty',
    head => 'Head',
    density => 'Head per ${unit == AreaUnit.acres ? 'acre' : 'hectare'}',
    rested => 'Days since grazed',
    animal => 'Animal',
  };
}

/// One line of a legend: a swatch, or an outline alone where [colour] is
/// null, and what it stands for.
typedef LegendEntry = ({String label, Color? colour});

/// How each paddock is filled for one [ColourBy], and the legend that says
/// so. Every scale is one blue, lighter for more over imagery and darker for
/// more over streets, so its faint end still shows against either. Amber
/// stays for what is chosen.
class Shading {
  Shading._(this.by, this.legend, this._fill, {this.headWord});

  /// [stockedFill] is the fill for [ColourBy.stocked], whose legend goes
  /// without saying, so it has none.
  factory Shading(
    ColourBy by,
    Iterable<MappedPaddock> paddocks, {
    required bool dark,
    required AreaUnit unit,
    required Color stockedFill,
    required DateTime now,
  }) {
    final ramp = dark ? _overImagery : _overStreets;
    final grey = dark ? _greyOverImagery : _greyOverStreets;

    switch (by) {
      case ColourBy.stocked:
        return Shading._(
          by,
          const [],
          (k) => stockedFill.withValues(alpha: k.head == 0 ? 0.12 : 0.35),
        );

      case ColourBy.head:
        return _binned(
          by,
          paddocks,
          ramp,
          value: (k) => k.head == 0 ? null : k.head.toDouble(),
          whole: true,
          none: 'Empty',
        );

      case ColourBy.density:
        double? perUnit(MappedPaddock k) {
          final hectares = k.row.hectares;
          if (k.head == 0 || hectares <= 0) return null;
          return k.head / unit.fromHectares(hectares);
        }
        return _binned(
          by,
          paddocks,
          ramp,
          value: perUnit,
          whole: false,
          none: 'Empty, or no area',
        );

      case ColourBy.rested:
        const bounds = [30, 90, 180];
        int? days(MappedPaddock k) => switch (k.summary.lastGrazed) {
          final at? => now.difference(at).inDays,
          null => null,
        };
        Color? fill(MappedPaddock k) {
          if (k.head > 0) return grey.withValues(alpha: _alpha);
          final rested = days(k);
          if (rested == null) return null;
          final step = bounds.where((b) => rested >= b).length;
          return ramp[step].withValues(alpha: _alpha);
        }
        return Shading._(by, [
          (label: 'Stocked now', colour: grey),
          (label: 'Under 30 days', colour: ramp[0]),
          (label: '30 to 89 days', colour: ramp[1]),
          (label: '90 to 179 days', colour: ramp[2]),
          (label: '180 days or more', colour: ramp[3]),
          (label: 'Never stocked', colour: null),
        ], fill);

      case ColourBy.animal:
        final colours = dark ? _animalsOverImagery : _animalsOverStreets;
        Species? only(MappedPaddock k) {
          final kinds = {
            for (final m in k.summary.mobs) m.stockClass.template.species,
          };
          return kinds.length == 1 ? kinds.single : null;
        }
        Color? fill(MappedPaddock k) {
          if (k.head == 0) return null;
          return (colours[only(k)] ?? grey).withValues(alpha: _alpha);
        }
        final shown = {
          for (final k in paddocks)
            if (k.head > 0) colours.containsKey(only(k)) ? only(k) : null,
        };
        return Shading._(
          by,
          [
            for (final MapEntry(key: species, value: colour) in colours.entries)
              if (shown.contains(species))
                (label: species.label, colour: colour),
            if (shown.contains(null)) (label: 'Mixed or other', colour: grey),
            (label: 'Empty', colour: null),
          ],
          fill,
          headWord: (k) => switch (only(k)) {
            final species? when colours.containsKey(species) =>
              species.label.toLowerCase(),
            _ => 'head',
          },
        );
    }
  }

  /// Equal steps of a round size, as many as reach the largest [value]: a
  /// null value is [none].
  static Shading _binned(
    ColourBy by,
    Iterable<MappedPaddock> paddocks,
    List<Color> ramp, {
    required double? Function(MappedPaddock) value,
    required bool whole,
    required String none,
  }) {
    final largest = paddocks.map(value).nonNulls.fold(0.0, math.max);
    final step = _roundUp(largest / ramp.length, whole: whole);
    final steps = largest == 0
        ? 0
        : (largest / step).ceil().clamp(1, ramp.length);

    String number(double n) => whole
        ? figure(n.round())
        : n.toStringAsFixed(n < 1 ? 2 : 1).replaceFirst(RegExp(r'\.?0+$'), '');

    return Shading._(
      by,
      [
        for (var i = 0; i < steps; i++)
          (
            label: switch ((whole ? i * step + 1 : i * step, (i + 1) * step)) {
              (final from, final to) when from == to => number(to),
              (final from, final to) => '${number(from)} to ${number(to)}',
            },
            colour: ramp[i],
          ),
        (label: none, colour: null),
      ],
      (k) {
        final v = value(k);
        if (v == null) return null;
        final i = (v / step).ceil() - 1;
        return ramp[i.clamp(0, ramp.length - 1)].withValues(alpha: _alpha);
      },
    );
  }

  /// The smallest of 1, 2, 2.5 and 5 times a power of ten at least [x], and
  /// a whole number when [whole].
  static double _roundUp(double x, {required bool whole}) {
    if (x <= 0) return 1;
    final power = math.pow(10, (math.log(x) / math.ln10).floor()).toDouble();
    for (final m in [1.0, 2.0, 2.5, 5.0, 10.0]) {
      final step = m * power;
      if (step >= x - 1e-9 && (!whole || step == step.roundToDouble())) {
        return step;
      }
    }
    return 10 * power;
  }

  final ColourBy by;
  final List<LegendEntry> legend;
  final Color? Function(MappedPaddock) _fill;

  /// What a paddock's head are called in its label: its animal, where that
  /// is what colours it, as in "40 cattle".
  final String Function(MappedPaddock)? headWord;

  /// Null leaves the paddock unfilled, its outline alone.
  Color? fillOf(MappedPaddock paddock) => _fill(paddock);

  // Fills let the ground show through; the legend shows each colour whole.
  static const _alpha = 0.6;

  // Checked with the dataviz validator: one hue, even steps of lightness, and
  // the faint end at least 2:1 against each base.
  static const _overStreets = [
    Color(0xFF6AABF1),
    Color(0xFF2370CD),
    Color(0xFF1757AC),
    Color(0xFF0E3D7E),
  ];
  static const _overImagery = [
    Color(0xFF2370CD),
    Color(0xFF519CED),
    Color(0xFF9DC8F7),
    Color(0xFFE6F1FE),
  ];
  static const _greyOverStreets = Color(0xFF8C8C8C);
  static const _greyOverImagery = Color(0xFFB4B4B4);

  // Only the three a station mostly runs; more hues than three can't be told
  // apart by everyone, so the rest are Mixed or other. Over imagery, sheep
  // and goats are close for some colour blindness, which the labels' "40
  // sheep" makes up for.
  static const _animalsOverStreets = {
    Species.cattle: Color(0xFF257DE0),
    Species.sheep: Color(0xFFEC4647),
    Species.goat: Color(0xFF00B894),
  };
  static const _animalsOverImagery = {
    Species.cattle: Color(0xFF338CED),
    Species.sheep: Color(0xFFEB6263),
    Species.goat: Color(0xFF00A888),
  };
}

/// What the paddocks' colours stand for, over the map's corner. A tap folds
/// it to its title, and back.
class MapLegend extends StatefulWidget {
  const MapLegend({
    super.key,
    required this.title,
    required this.entries,
    required this.outline,
  });

  final String title;
  final List<LegendEntry> entries;

  /// The paddocks' own outline, for the entries left unfilled.
  final Color outline;

  @override
  State<MapLegend> createState() => _MapLegendState();
}

class _MapLegendState extends State<MapLegend> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme.bodySmall;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Ringed(
        child: InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.title, style: theme.textTheme.labelMedium),
                    Icon(
                      _open ? Icons.expand_more : Icons.expand_less,
                      size: 18,
                      semanticLabel: _open ? 'Fold legend' : 'Open legend',
                    ),
                  ],
                ),
                if (_open)
                  for (final entry in widget.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: entry.colour,
                              border: entry.colour == null
                                  ? Border.all(
                                      color: widget.outline,
                                      width: 1.5,
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(entry.label, style: text),
                        ],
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
