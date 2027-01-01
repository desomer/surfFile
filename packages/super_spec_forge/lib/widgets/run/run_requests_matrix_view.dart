/// Vue Matrice & Synthèse des demandes Run (Impact × Complexité / Risque et
/// répartition par typologie) ([RunRequestsMatrixView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/run/run_request.dart';
import '../../models/run/run_requests_ui_state.dart';
import '../spec_chat_focus.dart';

export '../../models/run/run_requests_ui_state.dart'
    show RunRequestMatrixHorizontalAxis, RunRequestMatrixImpactAxis;

/// Vue visuelle de synthèse (KPIs, répartition par les 7 types et matrice
/// interactive Impact × Complexité ou Impact × Risque).
class RunRequestsMatrixView extends StatefulWidget {
  /// Crée la vue Matrice & Synthèse.
  const RunRequestsMatrixView({
    required this.requests,
    required this.onSelectRequest,
    this.onFilterByType,
    this.typeColorFor,
    this.impactColorFor,
    this.impactAxis = RunRequestMatrixImpactAxis.max,
    this.horizontalAxis = RunRequestMatrixHorizontalAxis.complexity,
    this.onImpactAxisChanged,
    this.onHorizontalAxisChanged,
    super.key,
  });

  /// Demandes filtrées à représenter.
  final List<RunRequest> requests;

  /// Callback déclenchée au clic sur une demande dans la matrice.
  final ValueChanged<RunRequest> onSelectRequest;

  /// Callback optionnelle au clic sur une tuile de typologie.
  final ValueChanged<RunRequestType>? onFilterByType;

  /// Résolveur optionnel de couleur par type.
  final Color Function(RunRequestType, ColorScheme)? typeColorFor;

  /// Résolveur optionnel de couleur par niveau d'impact.
  final Color Function(RunImpactLevel, ColorScheme)? impactColorFor;

  /// Axe vertical d'impact initial/piloté.
  final RunRequestMatrixImpactAxis impactAxis;

  /// Axe horizontal initial/piloté.
  final RunRequestMatrixHorizontalAxis horizontalAxis;

  /// Callback lors du changement d'axe vertical.
  final ValueChanged<RunRequestMatrixImpactAxis>? onImpactAxisChanged;

  /// Callback lors du changement d'axe horizontal.
  final ValueChanged<RunRequestMatrixHorizontalAxis>? onHorizontalAxisChanged;

  @override
  State<RunRequestsMatrixView> createState() => _RunRequestsMatrixViewState();
}

class _RunRequestsMatrixViewState extends State<RunRequestsMatrixView> {
  late RunRequestMatrixImpactAxis _impactAxis;
  late RunRequestMatrixHorizontalAxis _horizontalAxis;

  @override
  void initState() {
    super.initState();
    _impactAxis = widget.impactAxis;
    _horizontalAxis = widget.horizontalAxis;
  }

  @override
  void didUpdateWidget(covariant RunRequestsMatrixView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.impactAxis != oldWidget.impactAxis) {
      _impactAxis = widget.impactAxis;
    }
    if (widget.horizontalAxis != oldWidget.horizontalAxis) {
      _horizontalAxis = widget.horizontalAxis;
    }
  }

  RunImpactLevel _impactOf(RunRequest req) => switch (_impactAxis) {
    RunRequestMatrixImpactAxis.max => req.impact.maxLevel,
    RunRequestMatrixImpactAxis.business => req.impact.business,
    RunRequestMatrixImpactAxis.technical => req.impact.technical,
  };

  RunRequestLevel _horizontalOf(RunRequest req) => switch (_horizontalAxis) {
    RunRequestMatrixHorizontalAxis.complexity => req.complexity,
    RunRequestMatrixHorizontalAxis.risk => req.risk,
  };

  Color _typeColor(RunRequestType type, ColorScheme colors) {
    if (widget.typeColorFor != null) return widget.typeColorFor!(type, colors);
    return switch (type) {
      RunRequestType.incident => colors.error,
      RunRequestType.defect => Colors.deepOrange.shade700,
      RunRequestType.productEnhancement => colors.primary,
      RunRequestType.technicalEnhancement => Colors.teal.shade700,
      RunRequestType.technicalDebt => Colors.amber.shade800,
      RunRequestType.architecture => Colors.indigo.shade700,
      RunRequestType.aiInitiative => Colors.purple.shade700,
    };
  }

  Color _impactColor(RunImpactLevel level, ColorScheme colors) {
    if (widget.impactColorFor != null) {
      return widget.impactColorFor!(level, colors);
    }
    return switch (level) {
      RunImpactLevel.critical => colors.error,
      RunImpactLevel.high => Colors.deepOrange.shade700,
      RunImpactLevel.medium => colors.primary,
      RunImpactLevel.low => colors.outline,
    };
  }

  String _quadrantHint(RunImpactLevel impact, RunRequestLevel x) {
    if (_horizontalAxis == RunRequestMatrixHorizontalAxis.complexity) {
      if (impact.weight >= 3 && x == RunRequestLevel.low) return 'Quick Win';
      if (impact.weight == 4) return 'Priorité critique';
      if (impact.weight >= 3 && x == RunRequestLevel.high) return 'Chantier majeur';
      if (impact == RunImpactLevel.low && x == RunRequestLevel.high) {
        return 'À questionner';
      }
      return '';
    }
    if (impact.weight >= 3 && x == RunRequestLevel.high) return 'Zone critique';
    if (impact.weight >= 3 && x == RunRequestLevel.low) return 'Fort levier sûr';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final requests = widget.requests;

    final openCount = requests.where((r) => r.status.isOpen).length;
    final highImpactCount = requests
        .where((r) => r.impact.maxLevel.weight >= RunImpactLevel.high.weight)
        .length;
    final highRiskCount =
        requests.where((r) => r.risk == RunRequestLevel.high).length;
    final incidentDefectCount = requests
        .where(
          (r) =>
              r.type == RunRequestType.incident ||
              r.type == RunRequestType.defect,
        )
        .length;

    const impactRows = <RunImpactLevel>[
      RunImpactLevel.critical,
      RunImpactLevel.high,
      RunImpactLevel.medium,
      RunImpactLevel.low,
    ];
    const xCols = <RunRequestLevel>[
      RunRequestLevel.low,
      RunRequestLevel.medium,
      RunRequestLevel.high,
    ];

    return SingleChildScrollView(
      key: const ValueKey('run-requests-matrix-view'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          // KPIs synthétiques
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _KpiTile(
                label: 'Demandes affichées',
                value: '${requests.length}',
                subtitle: '$openCount ouverte(s)',
                icon: Icons.inbox_rounded,
                accent: colors.primary,
              ),
              _KpiTile(
                label: 'Incidents & Defects',
                value: '$incidentDefectCount',
                subtitle: 'Stabilisation Run',
                icon: Icons.warning_amber_rounded,
                accent: colors.error,
              ),
              _KpiTile(
                label: 'Impact High / Critical',
                value: '$highImpactCount',
                subtitle: 'Enjeu métier ou tech fort',
                icon: Icons.bolt_rounded,
                accent: Colors.deepOrange.shade700,
              ),
              _KpiTile(
                label: 'Risque High',
                value: '$highRiskCount',
                subtitle: 'Cadrage / ADR recommandé',
                icon: Icons.shield_outlined,
                accent: Colors.purple.shade700,
              ),
            ],
          ),

          // Répartition par les 7 typologies
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text(
                    'Répartition par typologie (7 catégories)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in RunRequestType.values)
                        Builder(
                          builder: (context) {
                            final count = requests
                                .where((r) => r.type == type)
                                .length;
                            final accent = _typeColor(type, colors);
                            return ActionChip(
                              key: ValueKey('matrix-type-chip-${type.name}'),
                              avatar: CircleAvatar(
                                backgroundColor: accent.withValues(alpha: 0.16),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                              label: Text(type.label),
                              onPressed: widget.onFilterByType == null
                                  ? null
                                  : () => widget.onFilterByType!(type),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Sélecteurs d'axes de la matrice
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Matrice de priorisation',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              SegmentedButton<RunRequestMatrixImpactAxis>(
                key: const ValueKey('matrix-impact-axis-selector'),
                showSelectedIcon: false,
                segments: [
                  for (final axis in RunRequestMatrixImpactAxis.values)
                    ButtonSegment<RunRequestMatrixImpactAxis>(
                      value: axis,
                      label: Text(axis.label),
                    ),
                ],
                selected: <RunRequestMatrixImpactAxis>{_impactAxis},
                onSelectionChanged: (sel) {
                  setState(() => _impactAxis = sel.first);
                  widget.onImpactAxisChanged?.call(sel.first);
                },
              ),
              SegmentedButton<RunRequestMatrixHorizontalAxis>(
                key: const ValueKey('matrix-horizontal-axis-selector'),
                showSelectedIcon: false,
                segments: [
                  for (final axis in RunRequestMatrixHorizontalAxis.values)
                    ButtonSegment<RunRequestMatrixHorizontalAxis>(
                      value: axis,
                      label: Text('× ${axis.label}'),
                    ),
                ],
                selected: <RunRequestMatrixHorizontalAxis>{_horizontalAxis},
                onSelectionChanged: (sel) {
                  setState(() => _horizontalAxis = sel.first);
                  widget.onHorizontalAxisChanged?.call(sel.first);
                },
              ),
            ],
          ),

          // Grille 4x3 Impact × Complexité / Risque
          LayoutBuilder(
            builder: (context, constraints) {
              return Table(
                border: TableBorder.all(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(12),
                ),
                columnWidths: const <int, TableColumnWidth>{
                  0: FixedColumnWidth(120),
                  1: FlexColumnWidth(),
                  2: FlexColumnWidth(),
                  3: FlexColumnWidth(),
                },
                children: [
                  TableRow(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          '${_impactAxis.label}\n↓  /  ${_horizontalAxis.label} →',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      for (final col in xCols)
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Center(
                            child: Text(
                              '${_horizontalAxis.label} : ${col.label}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (final impact in impactRows)
                    TableRow(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          color: _impactColor(impact, colors)
                              .withValues(alpha: 0.08),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                impact.yamlLabel,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: _impactColor(impact, colors),
                                ),
                              ),
                              Text(
                                impact.labelFr,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final col in xCols)
                          Builder(
                            builder: (context) {
                              final cellItems = requests
                                  .where(
                                    (r) =>
                                        _impactOf(r) == impact &&
                                        _horizontalOf(r) == col,
                                  )
                                  .toList()
                                ..sort(
                                  (a, b) => b.priorityScore
                                      .compareTo(a.priorityScore),
                                );
                              final hint = _quadrantHint(impact, col);
                              return Container(
                                key: ValueKey(
                                  'matrix-cell-${impact.name}-${col.name}',
                                ),
                                constraints: const BoxConstraints(minHeight: 96),
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 6,
                                  children: [
                                    if (hint.isNotEmpty)
                                      Text(
                                        hint,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                              fontStyle: FontStyle.italic,
                                            ),
                                      ),
                                    if (cellItems.isEmpty)
                                      Text(
                                        '—',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.outlineVariant,
                                            ),
                                      )
                                    else
                                      for (final req in cellItems)
                                        InkWell(
                                          key: ValueKey(
                                            'matrix-item-${req.id}',
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () =>
                                              widget.onSelectRequest(req),
                                          child: Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _typeColor(
                                                req.type,
                                                colors,
                                              ).withValues(alpha: 0.1),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: _typeColor(
                                                  req.type,
                                                  colors,
                                                ).withValues(alpha: 0.35),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              spacing: 2,
                                              children: [
                                                Row(
                                                  spacing: 6,
                                                  children: [
                                                    Text(
                                                      req.code,
                                                      style: theme
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: _typeColor(
                                                              req.type,
                                                              colors,
                                                            ),
                                                          ),
                                                    ),
                                                    Text(
                                                      req.type.shortCode,
                                                      style: theme
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color: colors
                                                                .onSurfaceVariant,
                                                          ),
                                                    ),
                                                    const Spacer(),
                                                    Text(
                                                      req.status.shortLabel,
                                                      style: theme
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color: colors
                                                                .onSurfaceVariant,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        req.title,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight.w600,
                                                            ),
                                                      ),
                                                    ),
                                                    SpecChatFocusToggle(
                                                      itemId: req.id,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                  ],
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: 200,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
