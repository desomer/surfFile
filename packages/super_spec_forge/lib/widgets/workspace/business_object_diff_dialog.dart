/// Composants visuels réutilisables d'écarts d'objets métiers et modale unifiée
/// de comparaison multi-sources ([AttributeDiffStatusPill],
/// [ObjectDeltaSummaryBadge], [AttributePropertyDiffCard],
/// [BusinessObjectDiffDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/business_object_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/feature_object_sync_baseline.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../services/business_object_diff_analyzer.dart';
import '../../services/feature_object_sync_engine.dart';
import '../../services/spec_forge_controller.dart';
import 'import_sync_business_objects_dialog.dart';

typedef _DiffPalette = ({Color bg, Color fg, Color border});

_DiffPalette _paletteForDiffKind(
  AttributeDiffKind kind,
  ColorScheme colors, {
  bool hasSubtreeChanges = false,
}) {
  final isDark = colors.brightness == Brightness.dark;
  switch (kind) {
    case AttributeDiffKind.added:
      return (
        bg: Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12),
        fg: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
        border: Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35),
      );
    case AttributeDiffKind.modified:
      return (
        bg: Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13),
        fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
        border: Colors.orange.withValues(alpha: isDark ? 0.50 : 0.38),
      );
    case AttributeDiffKind.removed:
      return (
        bg: Colors.red.withValues(alpha: isDark ? 0.22 : 0.12),
        fg: isDark ? Colors.red.shade200 : Colors.red.shade800,
        border: Colors.red.withValues(alpha: isDark ? 0.52 : 0.36),
      );
    case AttributeDiffKind.unchanged:
      if (hasSubtreeChanges) {
        return (
          bg: Colors.orange.withValues(alpha: isDark ? 0.20 : 0.12),
          fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
          border: Colors.orange.withValues(alpha: isDark ? 0.48 : 0.35),
        );
      }
      return (
        bg: Colors.green.withValues(alpha: isDark ? 0.20 : 0.11),
        fg: isDark ? Colors.green.shade200 : Colors.green.shade800,
        border: Colors.green.withValues(alpha: isDark ? 0.46 : 0.32),
      );
  }
}

_DiffPalette _warningPalette(ColorScheme colors) {
  final isDark = colors.brightness == Brightness.dark;
  return (
    bg: Colors.deepOrange.withValues(alpha: isDark ? 0.24 : 0.13),
    fg: isDark ? Colors.deepOrange.shade200 : Colors.deepOrange.shade900,
    border: Colors.deepOrange.withValues(alpha: isDark ? 0.56 : 0.42),
  );
}

IconData _iconForReferenceTarget(
  ObjectDiffReferenceTarget target, {
  bool hasValidatedWarning = false,
}) {
  if (hasValidatedWarning) {
    return Icons.warning_amber_rounded;
  }
  if (target.isValidatedFeature) {
    return Icons.verified_rounded;
  }
  return switch (target.kind) {
    ObjectDiffReferenceKind.siblingFeature => Icons.share_outlined,
    ObjectDiffReferenceKind.designDomain => Icons.architecture_rounded,
    ObjectDiffReferenceKind.syncBaseline => Icons.sync_rounded,
  };
}

Widget _wrapClickablePill({
  required BorderRadius borderRadius,
  required Color accentColor,
  required Widget child,
  VoidCallback? onTap,
}) {
  if (onTap == null) return child;
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: borderRadius,
      mouseCursor: SystemMouseCursors.click,
      hoverColor: accentColor.withValues(alpha: 0.08),
      splashColor: accentColor.withValues(alpha: 0.14),
      onTap: onTap,
      child: child,
    ),
  );
}

/// Pastille visuelle indiquant le statut d'écart d'un attribut métier
/// (`+ Nouveau`, `~ Modifié`, `- Non repris` ou `~ Sous-champs modifiés`).
class AttributeDiffStatusPill extends StatelessWidget {
  /// Crée une pastille de statut d'écart pour [entry].
  const AttributeDiffStatusPill({
    required this.entry,
    this.compact = false,
    this.onTap,
    super.key,
  });

  /// Entrée d'écart de l'attribut ; si `null` ou sans changement dans le sous-arbre, rien n'est affiché.
  final AttributeDiffEntry? entry;

  /// Active le mode miniature (`+`, `~`, `~•`, `-`) adapté aux lignes denses d'arborescence.
  final bool compact;

  /// Callback optionnel déclenché au clic sur la pastille.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final currentEntry = entry;
    if (currentEntry == null || !currentEntry.hasSubtreeChanges) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;
    final palette = _paletteForDiffKind(
      currentEntry.kind,
      colors,
      hasSubtreeChanges: currentEntry.hasSubtreeChanges,
    );

    final String label = switch (currentEntry.kind) {
      AttributeDiffKind.added => compact ? '+' : '+ Nouveau',
      AttributeDiffKind.modified => compact ? '~' : '~ Modifié',
      AttributeDiffKind.removed => compact ? '-' : '- Non repris',
      AttributeDiffKind.unchanged => compact ? '~•' : '~ Sous-champs modifiés',
    };

    final radius = BorderRadius.circular(compact ? 6 : 999);
    final pill = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5.5 : 8.0,
        vertical: compact ? 1.5 : 3.0,
      ),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: radius,
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.fg,
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: compact ? FontWeight.w800 : FontWeight.w600,
                height: 1.15,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );

    return Tooltip(
      message: currentEntry.tooltipSummary,
      child: _wrapClickablePill(
        borderRadius: radius,
        accentColor: palette.fg,
        onTap: onTap,
        child: pill,
      ),
    );
  }
}

/// Badge synthétique cliquable résumant le delta d'un objet métier face à une
/// cible de référence (`FEAT-01 · =`, `FEAT-01 · Δ +2 · ~1`, `Design · Parc · Δ +1`).
class ObjectDeltaSummaryBadge extends StatelessWidget {
  /// Crée un badge synthétique d'écart d'objet métier.
  const ObjectDeltaSummaryBadge({
    required this.report,
    this.hasValidatedWarning = false,
    this.compact = true,
    this.onTap,
    super.key,
  });

  /// Rapport de comparaison dont l'état et les compteurs sont affichés.
  final BusinessObjectDiffReport report;

  /// Active la palette d'alerte orange/corail et le préfixe `⚠` en cas de rupture sur Feature validée.
  final bool hasValidatedWarning;

  /// Réduit les marges et la taille de police pour l'intégration dans les en-têtes d'objets.
  final bool compact;

  /// Action exécutée au clic (ouverture de [BusinessObjectDiffDialog]).
  final VoidCallback? onTap;

  _DiffPalette _resolvePalette(ColorScheme colors) {
    if (hasValidatedWarning) {
      return _warningPalette(colors);
    }
    if (report.isIdentical) {
      return _paletteForDiffKind(AttributeDiffKind.unchanged, colors);
    }
    if (report.addedCount > 0 &&
        report.modifiedCount == 0 &&
        report.removedCount == 0 &&
        report.metadataDiffs.isEmpty &&
        report.relations.every(
          (r) =>
              r.kind == AttributeDiffKind.unchanged ||
              r.kind == AttributeDiffKind.added,
        ) &&
        report.lifecycle.every(
          (l) =>
              l.kind == AttributeDiffKind.unchanged ||
              l.kind == AttributeDiffKind.added,
        )) {
      return _paletteForDiffKind(AttributeDiffKind.added, colors);
    }
    return _paletteForDiffKind(AttributeDiffKind.modified, colors);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final palette = _resolvePalette(colors);
    final icon = _iconForReferenceTarget(
      report.target,
      hasValidatedWarning: hasValidatedWarning,
    );
    final warningPrefix = hasValidatedWarning ? '⚠ ' : '';
    final label =
        '$warningPrefix${report.target.shortBadgePrefix} · ${report.compactDeltaLabel}';
    final tooltip =
        '${report.target.label} — ${report.detailedDeltaLabel} (cliquer pour voir le diff)';

    final radius = BorderRadius.circular(compact ? 8 : 999);
    final badge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7.5 : 10.0,
        vertical: compact ? 2.5 : 4.5,
      ),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: radius,
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(icon, size: compact ? 13 : 15, color: palette.fg),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.fg,
                fontSize: compact ? 11.0 : 12.0,
                fontWeight: FontWeight.w600,
                height: 1.15,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );

    return Tooltip(
      message: tooltip,
      child: _wrapClickablePill(
        borderRadius: radius,
        accentColor: palette.fg,
        onTap: onTap,
        child: badge,
      ),
    );
  }
}

/// Carte réutilisable présentant l'écart détaillé (`Avant → Après`) des
/// propriétés d'un attribut métier par rapport à une source de référence.
class AttributePropertyDiffCard extends StatelessWidget {
  /// Crée une carte de détail des écarts de propriétés pour [entry].
  const AttributePropertyDiffCard({
    required this.entry,
    required this.referenceLabel,
    this.onOpenFullDiff,
    super.key,
  });

  /// Entrée d'écart de l'attribut inspecté.
  final AttributeDiffEntry entry;

  /// Libellé de la source de référence comparée (ex. `FEAT-01 · Référentiel Parc`).
  final String referenceLabel;

  /// Callback optionnel permettant d'ouvrir [BusinessObjectDiffDialog] depuis la carte.
  final VoidCallback? onOpenFullDiff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = _paletteForDiffKind(
      entry.kind,
      colors,
      hasSubtreeChanges: entry.hasSubtreeChanges,
    );

    final (IconData icon, String headerTitle) = switch (entry.kind) {
      AttributeDiffKind.added => (
        Icons.add_circle_outline_rounded,
        '+ Nouvel attribut par rapport à $referenceLabel',
      ),
      AttributeDiffKind.modified => (
        Icons.edit_note_rounded,
        '~ Attribut modifié par rapport à $referenceLabel',
      ),
      AttributeDiffKind.removed => (
        Icons.remove_circle_outline_rounded,
        '- Attribut non repris par rapport à $referenceLabel',
      ),
      AttributeDiffKind.unchanged =>
        entry.hasSubtreeChanges
            ? (
                Icons.account_tree_outlined,
                '~ Sous-champs modifiés par rapport à $referenceLabel',
              )
            : (
                Icons.check_circle_outline_rounded,
                '= Attribut identique à $referenceLabel',
              ),
    };

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.bg.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(icon, size: 16, color: palette.fg),
                  Flexible(
                    child: Text(
                      headerTitle,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: palette.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (onOpenFullDiff != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: onOpenFullDiff,
                  icon: const Icon(Icons.compare_arrows_rounded, size: 15),
                  label: const Text('Voir tout le diff'),
                ),
            ],
          ),
          if (entry.propertyDiffs.isNotEmpty)
            _PropertyDiffRowsBox(diffs: entry.propertyDiffs),
        ],
      ),
    );
  }
}

/// Modale unifiée 1-clic de comparaison multi-sources d'un [BusinessObjectSpec]
/// face à sa baseline de synchronisation, aux Features sœurs et aux domaines Design.
class BusinessObjectDiffDialog extends StatefulWidget {
  /// Crée la modale de comparatif et diff d'un objet métier.
  const BusinessObjectDiffDialog({
    required this.controller,
    required this.project,
    required this.object,
    this.initialBundle,
    this.initialTargetKey,
    super.key,
  });

  /// Contrôleur portant l'état temps réel du projet et du catalogue Design.
  final SpecForgeController controller;

  /// Projet SpecForge fourni à l'ouverture de la modale.
  final SpecForgeProject project;

  /// Spécification de l'objet métier inspecté.
  final BusinessObjectSpec object;

  /// Agrégat multi-sources précalculé optionnel utilisé avant toute mutation du contrôleur.
  final ObjectMultiSourceDiffBundle? initialBundle;

  /// Clé de la cible de référence ([ObjectDiffReferenceTarget.key]) sélectionnée par défaut.
  final String? initialTargetKey;

  /// Affiche la modale de comparatif multi-sources pour [object].
  static Future<void> show(
    BuildContext context, {
    required SpecForgeController controller,
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    ObjectMultiSourceDiffBundle? initialBundle,
    String? initialTargetKey,
  }) => showDialog<void>(
    context: context,
    builder: (_) => BusinessObjectDiffDialog(
      controller: controller,
      project: project,
      object: object,
      initialBundle: initialBundle,
      initialTargetKey: initialTargetKey,
    ),
  );

  @override
  State<BusinessObjectDiffDialog> createState() =>
      _BusinessObjectDiffDialogState();
}

class _BusinessObjectDiffDialogState extends State<BusinessObjectDiffDialog> {
  late final SpecForgeProject _initialProjectSnapshot;
  late final DomainCatalog _initialCatalogSnapshot;
  String? _selectedTargetKey;
  bool _differencesOnly = true;

  @override
  void initState() {
    super.initState();
    _initialProjectSnapshot = widget.controller.project ?? widget.project;
    _initialCatalogSnapshot = widget.controller.domainCatalog;
    _selectedTargetKey = widget.initialTargetKey;
  }

  BusinessObjectSpec _resolveLiveObject(SpecForgeProject liveProject) {
    final activeObjects = liveProject.activeFeature.businessObjects;
    final byId = activeObjects
        .where((o) => o.id == widget.object.id)
        .firstOrNull;
    if (byId != null) return byId;
    final lowerTech = widget.object.technicalName.toLowerCase();
    final byTech = activeObjects
        .where((o) => o.technicalName.toLowerCase() == lowerTech)
        .firstOrNull;
    return byTech ?? widget.object;
  }

  ObjectMultiSourceDiffBundle _resolveLiveBundle({
    required SpecForgeProject liveProject,
    required BusinessObjectSpec liveObject,
    required DomainCatalog liveCatalog,
  }) {
    if (widget.initialBundle != null &&
        identical(liveProject, _initialProjectSnapshot) &&
        identical(liveCatalog, _initialCatalogSnapshot) &&
        widget.initialBundle!.objectId == liveObject.id) {
      return widget.initialBundle!;
    }
    return BusinessObjectDiffAnalyzer.analyzeObject(
      project: liveProject,
      object: liveObject,
      featureId: liveProject.activeFeature.id,
      domainCatalog: liveCatalog,
    );
  }

  ({
    ObjectSyncSourceKind sourceKind,
    String? featureId,
    String? domainId,
  })? _resolveSyncTargetParams({
    required ObjectDiffReferenceTarget target,
    required SpecForgeProject liveProject,
    required DomainCatalog liveCatalog,
  }) {
    bool isValidSiblingFeature(String? rawFeatureId) {
      final clean = rawFeatureId?.trim() ?? '';
      if (clean.isEmpty || clean == liveProject.activeFeatureId) return false;
      final feat = liveProject.featureById(clean);
      return feat != null && feat.effectiveStatus != SpecPortfolioStatus.archived;
    }

    bool isValidDesignDomain(String? rawDomainId) {
      final clean = rawDomainId?.trim() ?? '';
      if (clean.isEmpty) return false;
      return liveCatalog.domains.any((d) => d.id == clean);
    }

    switch (target.kind) {
      case ObjectDiffReferenceKind.siblingFeature:
        if (!isValidSiblingFeature(target.featureId)) return null;
        return (
          sourceKind: ObjectSyncSourceKind.feature,
          featureId: target.featureId!.trim(),
          domainId: null,
        );
      case ObjectDiffReferenceKind.designDomain:
        if (!isValidDesignDomain(target.domainId)) return null;
        return (
          sourceKind: ObjectSyncSourceKind.designDomain,
          featureId: null,
          domainId: target.domainId!.trim(),
        );
      case ObjectDiffReferenceKind.syncBaseline:
        if (isValidDesignDomain(target.domainId)) {
          return (
            sourceKind: ObjectSyncSourceKind.designDomain,
            featureId: null,
            domainId: target.domainId!.trim(),
          );
        }
        if (isValidSiblingFeature(target.featureId)) {
          return (
            sourceKind: ObjectSyncSourceKind.feature,
            featureId: target.featureId!.trim(),
            domainId: null,
          );
        }
        return null;
    }
  }

  Future<void> _openSyncDialog({
    required BuildContext context,
    required BusinessObjectSpec liveObject,
    required ({
      ObjectSyncSourceKind sourceKind,
      String? featureId,
      String? domainId,
    }) syncParams,
  }) async {
    final result = await ImportSyncBusinessObjectsDialog.show(
      context,
      controller: widget.controller,
      initialSourceKind: syncParams.sourceKind,
      initialSourceFeatureId: syncParams.featureId,
      initialSourceDomainId: syncParams.domainId,
      preselectedObjectIdOrTechName: liveObject.technicalName,
    );
    if (result != null && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(formatFeatureObjectSyncSummary(result))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final screen = MediaQuery.sizeOf(context);
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        final liveProject = widget.controller.project ?? widget.project;
        final liveCatalog = widget.controller.domainCatalog;
        final liveObject = _resolveLiveObject(liveProject);
        final bundle = _resolveLiveBundle(
          liveProject: liveProject,
          liveObject: liveObject,
          liveCatalog: liveCatalog,
        );

        String? effectiveTargetKey = _selectedTargetKey;
        if (effectiveTargetKey == null ||
            !bundle.reportsByTargetKey.containsKey(effectiveTargetKey)) {
          effectiveTargetKey =
              bundle.primaryTarget?.key ??
              bundle.availableTargets.firstOrNull?.key;
        }
        final report = effectiveTargetKey == null
            ? null
            : bundle.reportsByTargetKey[effectiveTargetKey];

        final syncParams = report == null
            ? null
            : _resolveSyncTargetParams(
                target: report.target,
                liveProject: liveProject,
                liveCatalog: liveCatalog,
              );
        final isTargetSyncedUpToDate =
            syncParams != null &&
            FeatureObjectSyncEngine.isSyncedUpToDateWithSource(
              project: liveProject,
              objectId: liveObject.id,
              sourceKind: syncParams.sourceKind,
              sourceFeatureId: syncParams.featureId,
              sourceDomainId: syncParams.domainId,
              catalog: liveCatalog,
              modelPreferences: widget.controller.modelPreferences,
            );

        final dialogWidth = (screen.width - 64).clamp(260.0, 920.0);
        final dialogHeight = (screen.height - 196).clamp(180.0, 620.0);

        return AlertDialog(
          key: const ValueKey('business-object-diff-dialog'),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          actionsPadding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
          title: Row(
            children: [
              Icon(Icons.compare_arrows_rounded, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Comparatif & Diff · ${liveObject.name} (${liveObject.technicalName})',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Feature courante : ${liveProject.activeFeature.displayLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: !bundle.hasAnyReference || report == null
                ? Center(
                    child: Text(
                      'Aucune référence disponible (Baseline Sync, Feature sœur ou Domaine applicatif Design) '
                      'pour comparer « ${liveObject.name} ».',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 132),
                        child: SingleChildScrollView(
                          child: _buildTopControlsBar(
                            theme: theme,
                            colors: colors,
                            bundle: bundle,
                            selectedKey: effectiveTargetKey!,
                          ),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              _buildSummaryStrip(
                                theme: theme,
                                colors: colors,
                                report: report,
                                isTargetSyncedUpToDate: isTargetSyncedUpToDate,
                              ),
                              ..._buildDiffBodySections(
                                theme: theme,
                                colors: colors,
                                report: report,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          actions: [
            if (syncParams != null)
              isTargetSyncedUpToDate
                  ? OutlinedButton.icon(
                      key: const ValueKey('bobj-diff-open-sync-btn'),
                      onPressed: () => _openSyncDialog(
                        context: context,
                        liveObject: liveObject,
                        syncParams: syncParams,
                      ),
                      icon: const Icon(Icons.sync_alt_rounded, size: 17),
                      label: const Text('Re-synchroniser / Options…'),
                    )
                  : FilledButton.tonalIcon(
                      key: const ValueKey('bobj-diff-open-sync-btn'),
                      onPressed: () => _openSyncDialog(
                        context: context,
                        liveObject: liveObject,
                        syncParams: syncParams,
                      ),
                      icon: const Icon(Icons.sync_alt_rounded, size: 17),
                      label: const Text('Synchroniser / Fusionner 3-voies…'),
                    ),
            TextButton(
              key: const ValueKey('bobj-diff-close-btn'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTopControlsBar({
    required ThemeData theme,
    required ColorScheme colors,
    required ObjectMultiSourceDiffBundle bundle,
    required String selectedKey,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Référence :',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              for (final target in bundle.availableTargets)
                _buildReferenceTargetChip(
                  theme: theme,
                  colors: colors,
                  target: target,
                  targetReport: bundle.reportsByTargetKey[target.key],
                  isSelected: target.key == selectedKey,
                ),
            ],
          ),
          FilterChip(
            key: const ValueKey('bobj-diff-filter-only-changes'),
            visualDensity: VisualDensity.compact,
            selected: _differencesOnly,
            tooltip: _differencesOnly
                ? 'Afficher également les attributs, relations et états identiques (=)'
                : 'Masquer les éléments identiques pour ne conserver que les écarts',
            label: Text(
              _differencesOnly
                  ? 'Différences uniquement'
                  : 'Tous les attributs',
            ),
            onSelected: (value) => setState(() => _differencesOnly = value),
          ),
        ],
      ),
    );
  }

  Widget _buildReferenceTargetChip({
    required ThemeData theme,
    required ColorScheme colors,
    required ObjectDiffReferenceTarget target,
    required BusinessObjectDiffReport? targetReport,
    required bool isSelected,
  }) {
    final deltaText = targetReport?.compactDeltaLabel ?? '=';
    final chipCaption = '${target.label} ($deltaText)';
    final tooltip = targetReport == null
        ? '${target.kind.label} — ${target.label}'
        : '${target.kind.label} — ${target.label} : ${targetReport.detailedDeltaLabel}';

    return Tooltip(
      message: tooltip,
      child: ChoiceChip(
        key: ValueKey('bobj-diff-target-${target.key}'),
        visualDensity: VisualDensity.compact,
        selected: isSelected,
        avatar: Icon(
          _iconForReferenceTarget(target),
          size: 15,
          color: isSelected
              ? colors.onSecondaryContainer
              : colors.onSurfaceVariant,
        ),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            chipCaption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        onSelected: (_) => setState(() => _selectedTargetKey = target.key),
      ),
    );
  }

  Widget _buildSummaryStrip({
    required ThemeData theme,
    required ColorScheme colors,
    required BusinessObjectDiffReport report,
    bool isTargetSyncedUpToDate = false,
  }) {
    final identicalPalette = _paletteForDiffKind(
      AttributeDiffKind.unchanged,
      colors,
    );
    final addedPalette = _paletteForDiffKind(AttributeDiffKind.added, colors);
    final modifiedPalette = _paletteForDiffKind(
      AttributeDiffKind.modified,
      colors,
    );
    final removedPalette = _paletteForDiffKind(
      AttributeDiffKind.removed,
      colors,
    );

    final relationDiffCount = report.relations
        .where((r) => r.kind.hasDifference)
        .length;
    final lifecycleDiffCount = report.lifecycle
        .where((l) => l.kind.hasDifference)
        .length;

    return Container(
      key: const ValueKey('bobj-diff-summary-strip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _SummaryPill(
            label: report.target.kind.label,
            icon: _iconForReferenceTarget(report.target),
            backgroundColor: colors.surfaceContainerHighest,
            foregroundColor: colors.onSurfaceVariant,
            borderColor: colors.outlineVariant,
          ),
          if (report.target.isValidatedFeature)
            _SummaryPill(
              key: const ValueKey('bobj-diff-validated-feature-badge'),
              label: 'Feature Validée',
              icon: Icons.verified_rounded,
              backgroundColor: identicalPalette.bg,
              foregroundColor: identicalPalette.fg,
              borderColor: identicalPalette.border,
            ),
          if (isTargetSyncedUpToDate)
            _SummaryPill(
              key: const ValueKey('bobj-diff-synced-up-to-date-badge'),
              label: 'Synchro 3-voies à jour',
              icon: Icons.check_circle_outline_rounded,
              backgroundColor: identicalPalette.bg,
              foregroundColor: identicalPalette.fg,
              borderColor: identicalPalette.border,
            ),
          if (report.isIdentical)
            _SummaryPill(
              label: '= Identique',
              icon: Icons.check_circle_outline_rounded,
              backgroundColor: identicalPalette.bg,
              foregroundColor: identicalPalette.fg,
              borderColor: identicalPalette.border,
            )
          else ...[
            if (report.addedCount > 0)
              _SummaryPill(
                label: '+${report.addedCount} nouveau(x)',
                backgroundColor: addedPalette.bg,
                foregroundColor: addedPalette.fg,
                borderColor: addedPalette.border,
              ),
            if (report.modifiedCount > 0)
              _SummaryPill(
                label: '~${report.modifiedCount} modifié(s)',
                backgroundColor: modifiedPalette.bg,
                foregroundColor: modifiedPalette.fg,
                borderColor: modifiedPalette.border,
              ),
            if (report.removedCount > 0)
              _SummaryPill(
                label: '-${report.removedCount} non repris / supprimé(s)',
                backgroundColor: removedPalette.bg,
                foregroundColor: removedPalette.fg,
                borderColor: removedPalette.border,
              ),
            if (report.metadataDiffs.isNotEmpty)
              _SummaryPill(
                label: '${report.metadataDiffs.length} métadonnée(s)',
                backgroundColor: modifiedPalette.bg,
                foregroundColor: modifiedPalette.fg,
                borderColor: modifiedPalette.border,
              ),
            if (relationDiffCount > 0)
              _SummaryPill(
                label: '$relationDiffCount relation(s)',
                backgroundColor: modifiedPalette.bg,
                foregroundColor: modifiedPalette.fg,
                borderColor: modifiedPalette.border,
              ),
            if (lifecycleDiffCount > 0)
              _SummaryPill(
                label: '$lifecycleDiffCount cycle de vie',
                backgroundColor: modifiedPalette.bg,
                foregroundColor: modifiedPalette.fg,
                borderColor: modifiedPalette.border,
              ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildDiffBodySections({
    required ThemeData theme,
    required ColorScheme colors,
    required BusinessObjectDiffReport report,
  }) {
    final sections = <Widget>[];

    // 1. Métadonnées de l'objet
    if (report.metadataDiffs.isNotEmpty) {
      sections.add(
        _SectionCard(
          title: 'Métadonnées de l’objet (${report.metadataDiffs.length})',
          icon: Icons.tune_rounded,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: _PropertyDiffRowsBox(diffs: report.metadataDiffs),
          ),
        ),
      );
    }

    // 2. Attributs & Sous-objets
    final visibleAttributes = _filterAttributeEntries(report.attributes);
    if (visibleAttributes.isNotEmpty) {
      final flatRows = <Widget>[];
      _collectAttributeRows(
        entries: visibleAttributes,
        depth: 0,
        theme: theme,
        colors: colors,
        out: flatRows,
      );
      sections.add(
        _SectionCard(
          title: 'Attributs & Sous-objets',
          icon: Icons.account_tree_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < flatRows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.55),
                  ),
                flatRows[i],
              ],
            ],
          ),
        ),
      );
    }

    // 3. Relations
    final hasRelationDiffs = report.relations.any((r) => r.kind.hasDifference);
    if (hasRelationDiffs || (!_differencesOnly && report.relations.isNotEmpty)) {
      final visibleRelations = _differencesOnly
          ? report.relations.where((r) => r.kind.hasDifference).toList()
          : report.relations;
      sections.add(
        _SectionCard(
          title: 'Relations (${visibleRelations.length})',
          icon: Icons.hub_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < visibleRelations.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.55),
                  ),
                _buildRelationDiffRow(
                  theme: theme,
                  colors: colors,
                  entry: visibleRelations[i],
                ),
              ],
            ],
          ),
        ),
      );
    }

    // 4. Cycle de vie
    final hasLifecycleDiffs = report.lifecycle.any((l) => l.kind.hasDifference);
    if (hasLifecycleDiffs ||
        (!_differencesOnly && report.lifecycle.isNotEmpty)) {
      final visibleLifecycle = _differencesOnly
          ? report.lifecycle.where((l) => l.kind.hasDifference).toList()
          : report.lifecycle;
      sections.add(
        _SectionCard(
          title: 'Cycle de vie (${visibleLifecycle.length})',
          icon: Icons.autorenew_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < visibleLifecycle.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.55),
                  ),
                _buildLifecycleDiffRow(
                  theme: theme,
                  colors: colors,
                  entry: visibleLifecycle[i],
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (sections.isEmpty) {
      sections.add(
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Text(
            _differencesOnly
                ? 'Aucune différence détectée avec « ${report.target.label} ». '
                      'Désactivez « Différences uniquement » pour afficher l’ensemble des attributs alignés.'
                : 'Cet objet ne contient aucun attribut, relation ni cycle de vie.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return sections;
  }

  List<AttributeDiffEntry> _filterAttributeEntries(
    List<AttributeDiffEntry> entries,
  ) {
    if (!_differencesOnly) return entries;
    return <AttributeDiffEntry>[
      for (final entry in entries)
        if (entry.hasSubtreeChanges) entry,
    ];
  }

  void _collectAttributeRows({
    required List<AttributeDiffEntry> entries,
    required int depth,
    required ThemeData theme,
    required ColorScheme colors,
    required List<Widget> out,
  }) {
    for (final entry in entries) {
      if (_differencesOnly && !entry.hasSubtreeChanges) continue;
      out.add(
        _buildAttributeDiffRow(
          theme: theme,
          colors: colors,
          entry: entry,
          depth: depth,
        ),
      );
      if (entry.children.isNotEmpty) {
        _collectAttributeRows(
          entries: entry.children,
          depth: depth + 1,
          theme: theme,
          colors: colors,
          out: out,
        );
      }
    }
  }

  Widget _buildAttributeDiffRow({
    required ThemeData theme,
    required ColorScheme colors,
    required AttributeDiffEntry entry,
    required int depth,
  }) {
    final indent = (depth * 18.0).clamp(0.0, 72.0);
    final isRemoved = entry.kind == AttributeDiffKind.removed;
    final isPureUnchanged =
        entry.kind == AttributeDiffKind.unchanged && !entry.hasSubtreeChanges;
    final unchangedPalette = _paletteForDiffKind(
      AttributeDiffKind.unchanged,
      colors,
    );

    return Padding(
      key: ValueKey('bobj-diff-attr-row-${entry.displayPath}'),
      padding: EdgeInsets.fromLTRB(12 + indent, 9, 12, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (depth > 0)
                Icon(
                  Icons.subdirectory_arrow_right_rounded,
                  size: 14,
                  color: colors.onSurfaceVariant,
                ),
              if (isPureUnchanged)
                _SummaryPill(
                  key: ValueKey(
                    'bobj-diff-attr-unchanged-${entry.displayPath}',
                  ),
                  label: '=',
                  backgroundColor: unchangedPalette.bg,
                  foregroundColor: unchangedPalette.fg,
                  borderColor: unchangedPalette.border,
                )
              else
                AttributeDiffStatusPill(entry: entry),
              Text(
                entry.name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: isRemoved ? colors.onSurfaceVariant : colors.onSurface,
                  decoration: isRemoved ? TextDecoration.lineThrough : null,
                ),
              ),
              if (entry.typeSummary.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    entry.typeSummary,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              if (depth > 0)
                Text(
                  entry.displayPath,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (entry.propertyDiffs.isNotEmpty)
            _PropertyDiffRowsBox(diffs: entry.propertyDiffs),
        ],
      ),
    );
  }

  Widget _buildRelationDiffRow({
    required ThemeData theme,
    required ColorScheme colors,
    required RelationDiffEntry entry,
  }) {
    final palette = _paletteForDiffKind(entry.kind, colors);
    final pillLabel = entry.kind == AttributeDiffKind.unchanged
        ? '='
        : '${entry.kind.symbol} ${entry.kind.label}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _SummaryPill(
            label: pillLabel,
            backgroundColor: palette.bg,
            foregroundColor: palette.fg,
            borderColor: palette.border,
          ),
          Text(
            entry.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            entry.summary,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLifecycleDiffRow({
    required ThemeData theme,
    required ColorScheme colors,
    required LifecycleDiffEntry entry,
  }) {
    final palette = _paletteForDiffKind(entry.kind, colors);
    final pillLabel = entry.kind == AttributeDiffKind.unchanged
        ? '='
        : '${entry.kind.symbol} ${entry.kind.label}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _SummaryPill(
            label: pillLabel,
            backgroundColor: palette.bg,
            foregroundColor: palette.fg,
            borderColor: palette.border,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(entry.itemKind, style: theme.textTheme.labelSmall),
          ),
          Text(
            entry.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            entry.summary,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(9),
              ),
            ),
            child: Row(
              spacing: 6,
              children: [
                Icon(icon, size: 15, color: colors.primary),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _PropertyDiffRowsBox extends StatelessWidget {
  const _PropertyDiffRowsBox({required this.diffs});

  final List<FieldPropertyDiff> diffs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final afterFg = isDark ? Colors.teal.shade200 : Colors.teal.shade900;
    final afterBg = Colors.teal.withValues(alpha: isDark ? 0.20 : 0.11);
    final afterBorder = Colors.teal.withValues(alpha: isDark ? 0.46 : 0.32);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          for (final diff in diffs)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${diff.propertyLabel} :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
                if (!diff.isContractual)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      'descriptif',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.7,
                    ),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    diff.beforeValue,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
                Text(
                  '→',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: afterBg,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: afterBorder),
                  ),
                  child: Text(
                    diff.afterValue,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      color: afterFg,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    this.icon,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: foregroundColor),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.15,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
