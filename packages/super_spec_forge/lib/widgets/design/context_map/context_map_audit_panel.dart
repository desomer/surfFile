/// Panneau interactif « Audit d'urbanisme » de l'atelier Context Map
/// affichant les constats de [ContextMapCoherenceAnalyzer] avec filtrage par
/// gravité, navigation vers l'élément cible et résolution assistée par l'IA
/// ([ContextMapAuditPanel]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../services/context_map_coherence_analyzer.dart';
import '../../spec_forge_glass.dart';

/// Panneau d'audit d'urbanisme listant les [issues] issues de
/// [ContextMapCoherenceAnalyzer.analyze].
class ContextMapAuditPanel extends StatefulWidget {
  /// Crée le panneau d'audit.
  const ContextMapAuditPanel({
    required this.issues,
    required this.onClose,
    required this.onInspectIssue,
    this.onResolveWithAi,
    this.onResolveAllWithAi,
    this.canEdit = true,
    this.isAiBusy = false,
    super.key,
  });

  /// Constats triés par gravité.
  final List<ContextMapCoherenceIssue> issues;

  /// Callback de fermeture du panneau.
  final VoidCallback onClose;

  /// Navigation vers l'étape et l'élément concerné par le constat.
  final ValueChanged<ContextMapCoherenceIssue> onInspectIssue;

  /// Envoie un prompt ciblé à l'Architecte IA pour résoudre un constat précis.
  final ValueChanged<ContextMapCoherenceIssue>? onResolveWithAi;

  /// Envoie un prompt global à l'Architecte IA pour traiter les erreurs/avertissements.
  final VoidCallback? onResolveAllWithAi;

  /// Autorise les actions de remédiation IA.
  final bool canEdit;

  /// Vrai lorsqu'un tour IA est déjà en cours.
  final bool isAiBusy;

  @override
  State<ContextMapAuditPanel> createState() => _ContextMapAuditPanelState();
}

class _ContextMapAuditPanelState extends State<ContextMapAuditPanel> {
  ContextMapIssueSeverity? _severityFilter;

  Color _severityColor(ContextMapIssueSeverity severity, ColorScheme colors) =>
      switch (severity) {
        ContextMapIssueSeverity.error => colors.error,
        ContextMapIssueSeverity.warning => SpecForgeGlass.tone(Colors.deepOrange.shade700, colors),
        ContextMapIssueSeverity.info => colors.primary,
      };

  IconData _severityIcon(ContextMapIssueSeverity severity) => switch (severity) {
    ContextMapIssueSeverity.error => Icons.error_outline_rounded,
    ContextMapIssueSeverity.warning => Icons.warning_amber_rounded,
    ContextMapIssueSeverity.info => Icons.info_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final issues = widget.issues;
    final errorCount = issues
        .where((i) => i.severity == ContextMapIssueSeverity.error)
        .length;
    final warningCount = issues
        .where((i) => i.severity == ContextMapIssueSeverity.warning)
        .length;
    final infoCount = issues
        .where((i) => i.severity == ContextMapIssueSeverity.info)
        .length;

    final filtered = _severityFilter == null
        ? issues
        : issues.where((i) => i.severity == _severityFilter).toList();

    return Container(
      key: const ValueKey('context-map-audit-panel'),
      constraints: const BoxConstraints(maxHeight: 280),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 10, 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.fact_check_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    Text(
                      'Audit d’urbanisme (${issues.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FilterChip(
                      key: const ValueKey('audit-filter-all'),
                      visualDensity: VisualDensity.compact,
                      label: Text('Tous (${issues.length})'),
                      selected: _severityFilter == null,
                      onSelected: (_) =>
                          setState(() => _severityFilter = null),
                    ),
                    if (errorCount > 0)
                      FilterChip(
                        key: const ValueKey('audit-filter-error'),
                        visualDensity: VisualDensity.compact,
                        label: Text('Erreurs ($errorCount)'),
                        selected:
                            _severityFilter == ContextMapIssueSeverity.error,
                        onSelected: (sel) => setState(
                          () => _severityFilter = sel
                              ? ContextMapIssueSeverity.error
                              : null,
                        ),
                      ),
                    if (warningCount > 0)
                      FilterChip(
                        key: const ValueKey('audit-filter-warning'),
                        visualDensity: VisualDensity.compact,
                        label: Text('Avertissements ($warningCount)'),
                        selected:
                            _severityFilter == ContextMapIssueSeverity.warning,
                        onSelected: (sel) => setState(
                          () => _severityFilter = sel
                              ? ContextMapIssueSeverity.warning
                              : null,
                        ),
                      ),
                    if (infoCount > 0)
                      FilterChip(
                        key: const ValueKey('audit-filter-info'),
                        visualDensity: VisualDensity.compact,
                        label: Text('Infos ($infoCount)'),
                        selected:
                            _severityFilter == ContextMapIssueSeverity.info,
                        onSelected: (sel) => setState(
                          () => _severityFilter = sel
                              ? ContextMapIssueSeverity.info
                              : null,
                        ),
                      ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    if (widget.canEdit &&
                        widget.onResolveAllWithAi != null &&
                        (errorCount + warningCount) > 0)
                      FilledButton.tonalIcon(
                        key: const ValueKey('audit-resolve-all-ai-btn'),
                        onPressed: widget.isAiBusy
                            ? null
                            : widget.onResolveAllWithAi,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                        label: Text(
                          'Résoudre ${errorCount + warningCount} alerte(s) avec l’IA',
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('audit-panel-close-btn'),
                      tooltip: 'Fermer le panneau d’audit',
                      visualDensity: VisualDensity.compact,
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 18,
                    color: SpecForgeGlass.tone(Colors.green.shade700, colors),
                  ),
                  Text(
                    issues.isEmpty
                        ? 'Aucun écart d’urbanisme détecté sur les 5 couches.'
                        : 'Aucun constat pour ce filtre de gravité.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final issue = filtered[index];
                  final accent = _severityColor(issue.severity, colors);
                  return Material(
                    color: SpecForgeGlass.fill(colors),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: accent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: InkWell(
                      key: ValueKey(
                        'audit-issue-row-${issue.code}-${issue.targetId}-$index',
                      ),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => widget.onInspectIssue(issue),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            Icon(
                              _severityIcon(issue.severity),
                              size: 18,
                              color: accent,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          issue.scope.label,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: accent,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      Text(
                                        issue.message,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                  if (issue.suggestion.isNotEmpty)
                                    Text(
                                      issue.suggestion,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            if (widget.canEdit &&
                                widget.onResolveWithAi != null)
                              TextButton.icon(
                                key: ValueKey(
                                  'audit-resolve-ai-${issue.code}-${issue.targetId}-$index',
                                ),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: widget.isAiBusy
                                    ? null
                                    : () => widget.onResolveWithAi!(issue),
                                icon: const Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 14,
                                ),
                                label: const Text('Résoudre avec l’IA'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
