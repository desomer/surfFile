/// Carte d'avancement de la rubrique « Spécifier » : une ligne par feature, une
/// case par étape ([SpecProgressMapView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_initiative.dart';
import '../models/spec_progress_map.dart';
import 'spec_forge_progress_mark.dart';

/// Affiche l'avancement de toutes les features et ouvre l'étape choisie.
class SpecProgressMapView extends StatefulWidget {
  /// Crée la carte ; les rappels sont `null` pendant une réponse de l'IA.
  const SpecProgressMapView({
    required this.map,
    required this.activeFeatureId,
    required this.pendingDecisionsCount,
    this.onSelectFeature,
    this.onOpenCell,
    super.key,
  });

  /// Avancement affiché.
  final SpecProgressMap map;

  /// Feature surlignée.
  final String activeFeatureId;

  /// Décisions à prendre sur le projet, sans doublon entre features.
  final int pendingDecisionsCount;

  /// Rend une feature active.
  final ValueChanged<SpecFeatureSpec>? onSelectFeature;

  /// Ouvre l'étape d'une feature.
  final void Function(SpecFeatureSpec feature, SpecProgressCell cell)?
  onOpenCell;

  @override
  State<SpecProgressMapView> createState() => _SpecProgressMapViewState();
}

class _SpecProgressMapViewState extends State<SpecProgressMapView> {
  final _collapsed = <String>{};

  /// Largeur sous laquelle le nom passe au-dessus des cases.
  static const double _compactWidth = 900;
  static const double _nameWidth = 300;

  static String _plural(int count, String one, String many) =>
      '$count ${count > 1 ? many : one}';

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    if (map.groups.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final summary = <String>[
      '${_plural(map.validatedFeaturesCount, 'feature validée', 'features validées')} sur ${map.featuresCount}',
      '${_plural(map.countOf(SpecProgressState.validated), 'étape validée', 'étapes validées')} sur ${map.stepsCount}',
      if (widget.pendingDecisionsCount > 0)
        _plural(
          widget.pendingDecisionsCount,
          'décision à prendre',
          'décisions à prendre',
        ),
    ].join(' · ');
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < _compactWidth;
        return Column(
          key: const ValueKey('spec-progress-map'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Avancement du projet',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              summary,
              key: const ValueKey('spec-progress-summary'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            _OverallBar(map: map),
            const SizedBox(height: 10),
            _Legend(map: map),
            const SizedBox(height: 16),
            if (!compact) const _ColumnHeaders(nameWidth: _nameWidth),
            for (final group in map.groups) ...[
              _buildGroupHeader(theme, group),
              if (!_collapsed.contains(group.initiative.id))
                for (final row in group.rows) _buildRow(theme, row, compact),
            ],
          ],
        );
      },
    );
  }

  Widget _buildGroupHeader(ThemeData theme, SpecProgressGroup group) {
    final id = group.initiative.id;
    final collapsed = _collapsed.contains(id);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Semantics(
        expanded: !collapsed,
        child: InkWell(
          key: ValueKey('spec-progress-group-$id'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() {
            if (!_collapsed.remove(id)) _collapsed.add(id);
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                Icon(
                  collapsed
                      ? Icons.chevron_right_rounded
                      : Icons.expand_more_rounded,
                  size: 20,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    group.initiative.name,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${group.countOf(SpecProgressState.validated)} / ${group.stepsCount}',
                  semanticsLabel:
                      '${group.countOf(SpecProgressState.validated)} étapes validées sur ${group.stepsCount}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(ThemeData theme, SpecProgressRow row, bool compact) {
    final colors = theme.colorScheme;
    final feature = row.feature;
    final active = feature.id == widget.activeFeatureId;
    final onSelect = widget.onSelectFeature;
    final onOpen = widget.onOpenCell;
    final name = Tooltip(
      message: feature.displayLabel,
      child: InkWell(
        key: ValueKey('spec-progress-feature-${feature.id}'),
        borderRadius: BorderRadius.circular(6),
        onTap: onSelect == null ? null : () => onSelect(feature),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Text(
            feature.displayLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? colors.onSurface : colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
    final cells = Row(
      children: [
        for (final cell in row.cells)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: _Cell(
                key: ValueKey(
                  'spec-progress-cell-${feature.id}-${cell.step.name}',
                ),
                featureLabel: feature.displayLabel,
                cell: cell,
                onTap:
                    onOpen == null ||
                        cell.state == SpecProgressState.notApplicable
                    ? null
                    : () => onOpen(feature, cell),
              ),
            ),
          ),
      ],
    );
    return Semantics(
      selected: active,
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
        decoration: BoxDecoration(
          color: active ? colors.surfaceContainerHighest : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [name, cells, const SizedBox(height: 4)],
              )
            : Row(
                children: [
                  SizedBox(width: _nameWidth, child: name),
                  Expanded(child: cells),
                ],
              ),
      ),
    );
  }
}

/// Couleurs d'un état ; l'ambre est réservé aux décisions attendues.
({Color fill, Color ink, Color? border}) _paletteOf(
  ColorScheme colors,
  SpecProgressState state,
) => switch (state) {
  SpecProgressState.validated => (
    fill: colors.primary,
    ink: colors.onPrimary,
    border: null,
  ),
  SpecProgressState.inProgress => (
    fill: colors.primaryContainer,
    ink: colors.onPrimaryContainer,
    border: null,
  ),
  SpecProgressState.decision => (
    fill: specForgeDecisionFill,
    ink: specForgeDecisionInk,
    border: null,
  ),
  SpecProgressState.todo => (
    fill: Colors.transparent,
    ink: colors.onSurfaceVariant,
    border: colors.outlineVariant,
  ),
  SpecProgressState.notApplicable => (
    fill: Colors.transparent,
    ink: colors.onSurfaceVariant,
    border: null,
  ),
};

/// Signe d'un état, pour ne pas dépendre de la seule couleur.
IconData? _iconOf(SpecProgressState state) => switch (state) {
  SpecProgressState.validated => Icons.check_rounded,
  SpecProgressState.inProgress => Icons.more_horiz_rounded,
  SpecProgressState.decision => Icons.question_mark_rounded,
  SpecProgressState.todo => null,
  SpecProgressState.notApplicable => Icons.remove_rounded,
};

class _Cell extends StatelessWidget {
  const _Cell({
    required this.featureLabel,
    required this.cell,
    required this.onTap,
    super.key,
  });

  final String featureLabel;
  final SpecProgressCell cell;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(Theme.of(context).colorScheme, cell.state);
    final icon = _iconOf(cell.state);
    final count = cell.decisionsCount;
    final status = cell.state == SpecProgressState.decision
        ? '$count ${count > 1 ? 'décisions attendues' : 'décision attendue'}'
        : cell.state.label;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: switch (palette.border) {
        final color? => BorderSide(color: color),
        null => BorderSide.none,
      },
    );
    return Tooltip(
      message: '$featureLabel\n${cell.step.label} : $status',
      child: Material(
        color: palette.fill,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 26,
            child: icon == null
                ? null
                : Icon(icon, size: 16, color: palette.ink),
          ),
        ),
      ),
    );
  }
}

class _ColumnHeaders extends StatelessWidget {
  const _ColumnHeaders({required this.nameWidth});

  final double nameWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(width: nameWidth),
          for (final step in SpecProgressStep.values)
            Expanded(
              child: Text(
                step.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// États comptés dans la barre et la légende, du plus au moins avancé.
const _countedStates = <SpecProgressState>[
  SpecProgressState.validated,
  SpecProgressState.inProgress,
  SpecProgressState.decision,
  SpecProgressState.todo,
];

class _OverallBar extends StatelessWidget {
  const _OverallBar({required this.map});

  final SpecProgressMap map;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // La légende, juste dessous, donne les mêmes nombres en texte.
    return ExcludeSemantics(
      child: SizedBox(
        height: 14,
        child: Row(
          spacing: 2,
          children: [
            for (final state in _countedStates)
              if (map.countOf(state) case final count when count > 0)
                Expanded(
                  flex: count,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: state == SpecProgressState.todo
                          ? colors.surfaceContainerHighest
                          : _paletteOf(colors, state).fill,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.map});

  final SpecProgressMap map;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: [
        for (final state in SpecProgressState.values)
          if (map.countOf(state) case final count
              when count > 0 || state != SpecProgressState.notApplicable)
            Row(
              key: ValueKey('spec-progress-legend-${state.name}'),
              mainAxisSize: MainAxisSize.min,
              children: [
                _LegendMark(state: state),
                const SizedBox(width: 6),
                Text(
                  '${state.label} · $count',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
      ],
    );
  }
}

class _LegendMark extends StatelessWidget {
  const _LegendMark({required this.state});

  final SpecProgressState state;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(Theme.of(context).colorScheme, state);
    final icon = _iconOf(state);
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: palette.fill,
        borderRadius: BorderRadius.circular(4),
        border: switch (palette.border) {
          final color? => Border.all(color: color),
          null => null,
        },
      ),
      child: icon == null ? null : Icon(icon, size: 13, color: palette.ink),
    );
  }
}
