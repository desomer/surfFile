/// Atelier de l'étape Coûts 2 : Chiffrage Build (CAPEX / WBS) par T-shirt, PERT 3 points et jours/homme ([CostWbsEditorView]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/cost/cost_forge_spec.dart';
import '../../models/cost/cost_forge_stage.dart';
import '../../models/cost/cost_wbs_item_spec.dart';
import '../../models/enterprise_rate_card.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../services/cost_calculator.dart';
import '../../services/cost_project_aggregator.dart';
import '../../services/exporters/wbs_work_dossier_exporter.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_prism_scope.dart';
import 'cost_calculation_help_dialog.dart';
import 'cost_scope_widgets.dart';
import 'cost_wbs_detail_dialog.dart';
import 'markdown_summary_config_dialog.dart';
import 'markdown_viewer_dialog.dart';

enum _WbsEffortInputMode { tshirt, directDays, pert3Points }

typedef _WbsChartSlice = ({String label, Color color, double value});

class _WbsBuildCharts extends StatelessWidget {
  const _WbsBuildCharts({required this.lot, required this.spec});

  final CostLotSummary lot;
  final CostForgeSpec spec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = [
      colors.primary,
      const Color(0xFF31A7CC),
      const Color(0xFF36A875),
      const Color(0xFFE28D31),
      const Color(0xFFDF6599),
      const Color(0xFFDA6259),
      const Color(0xFFADB94A),
    ];
    final useAi = spec.aiProductivity.enabled;

    List<_WbsChartSlice> slicesFor(
      double Function(CostDisciplineBreakdown) valueFor,
    ) => [
      for (final breakdown in lot.byDiscipline.values)
        if (valueFor(breakdown) case final value when value > 0)
          (
            label: breakdown.discipline.shortLabel,
            color: palette[breakdown.discipline.index],
            value: value,
          ),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Répartition par métier', style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(
            useAi
                ? 'WBS direct avec gains IA · Hors charges transverses et aléas'
                : 'WBS direct · Hors charges transverses et aléas',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final chartWidth = width >= 620 ? (width - 16) / 2 : width;
              return Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: chartWidth,
                    child: _WbsDisciplinePie(
                      title: 'Charge directe (j/h)',
                      slices: slicesFor(
                        (b) => useAi ? b.aiExpectedDays : b.classicExpectedDays,
                      ),
                      formatValue: CostCalculator.formatDays,
                    ),
                  ),
                  SizedBox(
                    width: chartWidth,
                    child: _WbsDisciplinePie(
                      title: 'Coût direct (${spec.currency.symbol})',
                      slices: slicesFor(
                        (b) => useAi ? b.aiCost : b.classicCost,
                      ),
                      formatValue: (value) =>
                          CostCalculator.formatAmount(value, spec.currency),
                    ),
                  ),
                ],
              );
            },
          ),
          if (lot.effectiveTotalDays > 0) ...[
            const Divider(height: 24),
            _WbsTotalDaysBar(lot: lot, useAi: useAi),
          ],
        ],
      ),
    );
  }
}

class _WbsDisciplinePie extends StatelessWidget {
  const _WbsDisciplinePie({
    required this.title,
    required this.slices,
    required this.formatValue,
  });

  final String title;
  final List<_WbsChartSlice> slices;
  final String Function(double) formatValue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final total = slices.fold(0.0, (sum, slice) => sum + slice.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: textTheme.labelLarge),
        const SizedBox(height: 6),
        if (slices.isEmpty)
          Text('Aucune valeur à répartir.', style: textTheme.bodySmall)
        else
          Row(
            children: [
              CustomPaint(
                size: const Size.square(76),
                painter: _WbsPiePainter(slices, total),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final slice in slices)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: _WbsChartLegendItem(
                          slice: slice,
                          total: total,
                          formattedValue: formatValue(slice.value),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _WbsTotalDaysBar extends StatelessWidget {
  const _WbsTotalDaysBar({required this.lot, required this.useAi});

  final CostLotSummary lot;
  final bool useAi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final total = lot.effectiveTotalDays;
    final parts = <_WbsChartSlice>[
      (
        label: 'WBS direct',
        color: colors.primary,
        value: useAi ? lot.aiWbsExpectedDays : lot.wbsExpectedDays,
      ),
      (
        label: 'Charges transverses',
        color: colors.tertiary,
        value: useAi ? lot.aiTransverseDays : lot.transverseDays,
      ),
      (
        label: 'Provision pour aléas',
        color: const Color(0xFFE28D31),
        value: useAi ? lot.aiContingencyDays : lot.contingencyDays,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Composition de la charge totale · ${CostCalculator.formatDays(total)}',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 10,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                key: const ValueKey('cost-wbs-total-days-bar'),
                children: [
                  for (final part in parts)
                    if (part.value > 0)
                      SizedBox(
                        width: constraints.maxWidth * (part.value / total),
                        height: double.infinity,
                        child: ColoredBox(color: part.color),
                      ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final part in parts)
              _WbsChartLegendItem(
                slice: part,
                total: total,
                formattedValue: CostCalculator.formatDays(part.value),
              ),
          ],
        ),
      ],
    );
  }
}

class _WbsChartLegendItem extends StatelessWidget {
  const _WbsChartLegendItem({
    required this.slice,
    required this.total,
    required this.formattedValue,
  });

  final _WbsChartSlice slice;
  final double total;
  final String formattedValue;

  @override
  Widget build(BuildContext context) {
    final percent = (slice.value / total * 100)
        .toStringAsFixed(1)
        .replaceFirst('.', ',');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 9, color: slice.color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '${slice.label} · $formattedValue ($percent %)',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _WbsPiePainter extends CustomPainter {
  const _WbsPiePainter(this.slices, this.total);

  final List<_WbsChartSlice> slices;
  final double total;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint();
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = 2 * math.pi * (slice.value / total);
      canvas.drawArc(bounds, start, sweep, true, paint..color = slice.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_WbsPiePainter oldDelegate) => oldDelegate.slices != slices;
}

/// Éditeur de l'étape 2 du wizard d'estimation de coût IT : découpage WBS traçable,
/// pré-chiffrage automatique depuis la spec, lotissement MoSCoW et saisie en T-shirt / jours/homme / PERT.
class CostWbsEditorView extends StatefulWidget {
  /// Crée l'éditeur WBS connecté au [controller].
  const CostWbsEditorView({
    required this.controller,
    this.markdownViewerSurfaceBuilder,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Surface optionnelle injectée dans le visualiseur Markdown (utile en test).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  @override
  State<CostWbsEditorView> createState() => _CostWbsEditorViewState();
}

class _CostWbsEditorViewState extends State<CostWbsEditorView> {
  CostScopeFilter _scopeFilter = CostScopeFilter.fullTarget;
  final Set<CostDiscipline> _selectedDisciplines = {};
  String? _featureFilterId;
  bool _onlyPendingModeration = false;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final rawProject = widget.controller.project;
    final project = widget.controller.effectiveCostProject;
    if (rawProject == null || project == null) return const SizedBox.shrink();
    final canEdit = SpecForgePrismScope.of(context).canEdit;

    final isWholeProject =
        widget.controller.effectiveCostScopeMode ==
        CostWorkspaceScopeMode.wholeProject;
    final mutualReport = isWholeProject
        ? widget.controller.costMutualizationReport
        : null;
    final scopedFeatures = isWholeProject
        ? CostProjectAggregator.scopedFeatures(rawProject)
        : const [];

    // Réinitialiser le filtre feature si on repasse en mode FEAT ou si la FEAT n'existe plus.
    final activeFeatureFilter = !isWholeProject
        ? null
        : (_featureFilterId == null ||
                  _featureFilterId == CostCalculator.sharedCoreFilterKey ||
                  scopedFeatures.any((e) => e.$2.id == _featureFilterId)
              ? _featureFilterId
              : null);

    final spec = project.costSpec;
    final lot = CostCalculator.computeLot(
      spec,
      scope: _scopeFilter,
      disciplines: _selectedDisciplines,
      featureFilterId: activeFeatureFilter,
      project: rawProject,
    );
    final disciplineLabel = switch (_selectedDisciplines.length) {
      0 => null,
      1 => _selectedDisciplines.single.shortLabel,
      final count => '$count disciplines',
    };
    final lotLabel = disciplineLabel == null
        ? _scopeFilter.label
        : '${_scopeFilter.label} · $disciplineLabel';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final query = _search.trim().toLowerCase();
    final moderation = projectPrunedModeration(rawProject);
    final effectiveOnlyPending =
        _onlyPendingModeration &&
        moderation.pendingCountForKinds(
              ProjectWizardModerationTracker.costWbsKinds,
            ) >
            0;
    final filtered = spec.wbsItems.where((item) {
      if (effectiveOnlyPending &&
          !moderation.hasPendingFor(
            ReverseSpecArtifactKind.costWbsItem,
            item.id,
          )) {
        return false;
      }
      if (!_scopeFilter.includes(item.priority)) return false;
      if (_selectedDisciplines.isNotEmpty &&
          !_selectedDisciplines.contains(item.discipline)) {
        return false;
      }
      if (!CostCalculator.matchesFeatureFilter(
        item,
        activeFeatureFilter,
        project: rawProject,
      )) {
        return false;
      }
      if (query.isNotEmpty &&
          !item.code.toLowerCase().contains(query) &&
          !item.title.toLowerCase().contains(query) &&
          !item.description.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList();

    return CustomScrollView(
      key: const ValueKey('cost-wbs-editor-view'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isWholeProject
                          ? 'Chiffrage Build Projet (CAPEX / WBS mutualisé)'
                          : 'Chiffrage Build (CAPEX / WBS)',
                      style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  const CostCalculationHelpButton(
                    stage: CostForgeStage.buildWbs,
                  ),
                  if (canEdit) OutlinedButton.icon(
                    key: const ValueKey('cost-seed-wbs-btn'),
                    onPressed: () async {
                      final seeded =
                          await widget.controller.seedCostFromProject();
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(
                          content: Text(
                            seeded.totalAdded > 0
                                ? (isWholeProject
                                      ? 'Pré-chiffrage projet (mutualisé) : +${seeded.addedWbsCount} lots WBS, +${seeded.addedRunCount} postes Run, +${seeded.addedRiskCount} risques.'
                                      : 'Pré-chiffrage : +${seeded.addedWbsCount} lots WBS, +${seeded.addedRunCount} postes Run, +${seeded.addedRiskCount} risques.')
                                : 'Tous les artefacts actuels de la spec sont déjà couverts.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: Text(
                      isWholeProject
                          ? 'Pré-chiffrer tout le projet'
                          : 'Pré-chiffrer depuis la Spec',
                    ),
                  ),
                  if (canEdit) FilledButton.icon(
                    key: const ValueKey('cost-add-wbs-btn'),
                    onPressed: () => _openWbsDialog(
                      context,
                      project,
                      rawProject: rawProject,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Ajouter un lot WBS'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (isWholeProject && mutualReport != null)
          CostMutualizationBanner(
            report: mutualReport,
            projectCostHasItems:
                spec.wbsItems.isNotEmpty || spec.runItems.isNotEmpty,
            onConsolidateFromFeatures: canEdit && mutualReport.hasPerFeatureCosts
                ? () async {
                    final result = await widget.controller
                        .consolidateFeatureCostsToProject();
                    if (!context.mounted) return;
                    final dedupParts = <String>[
                      if (result.mergedDuplicateWbsCount > 0)
                        '${result.mergedDuplicateWbsCount} lot(s) Data fusionné(s)',
                      if (result.deduplicatedBusinessObjectNames.isNotEmpty)
                        '${result.deduplicatedBusinessObjectNames.length} objet(s) mutualisé(s) dédupliqué(s)',
                      if (result.deduplicatedRunCount > 0)
                        '${result.deduplicatedRunCount} poste(s) Run mutualisé(s)',
                      if (result.savedDaysFromDeduplication > 0.05)
                        '-${CostCalculator.formatDays(result.savedDaysFromDeduplication)} évité(s)',
                    ];
                    final dedupSuffix = dedupParts.isEmpty
                        ? ''
                        : ' · Déduplication : ${dedupParts.join(', ')}';
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(
                        content: Text(
                          result.totalAdded > 0 || result.totalDeduplicated > 0
                              ? 'Consolidation (${result.importedFeatureCount} FEAT) : +${result.addedWbsCount} WBS, +${result.addedRunCount} Run, +${result.addedRiskCount} risques$dedupSuffix.'
                              : 'Tous les chiffrages FEAT existants sont déjà consolidés dans le coût projet.',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                : null,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _KpiChip(
                key: const ValueKey('cost-wbs-kpi-direct'),
                label:
                    'WBS Direct (${lot.itemCount} ${lot.itemCount <= 1 ? 'lot' : 'lots'})',
                value:
                    '${CostCalculator.formatDays(lot.wbsExpectedDays)} · P80 ${CostCalculator.formatDays(lot.wbsP80Days)}',
                colors: colors,
              ),
              _KpiChip(
                key: const ValueKey('cost-wbs-kpi-total'),
                label: 'Charge Totale ($lotLabel)',
                value: CostCalculator.formatDays(lot.effectiveTotalDays),
                colors: colors,
              ),
              _KpiChip(
                key: const ValueKey('cost-wbs-kpi-budget'),
                label: 'Budget Build',
                value:
                    '${CostCalculator.formatAmount(lot.effectiveTotalCost, spec.currency)} (P80 : ${CostCalculator.formatAmount(lot.effectiveP80Cost, spec.currency, compact: true)})',
                colors: colors,
                highlight: true,
              ),
              if (spec.aiProductivity.enabled && lot.aiSavedDays > 0)
                _KpiChip(
                  key: const ValueKey('cost-wbs-kpi-ai'),
                  label: 'Économie IA',
                  value:
                      '-${CostCalculator.formatDays(lot.aiSavedDays)} · -${CostCalculator.formatAmount(lot.aiSavedCost, spec.currency, compact: true)}',
                  colors: colors,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final f in CostScopeFilter.values)
                ChoiceChip(
                  key: ValueKey('cost-scope-chip-${f.name}'),
                  label: Text(f.label),
                  selected: _scopeFilter == f,
                  onSelected: (_) => setState(() => _scopeFilter = f),
                ),
              const SizedBox(width: 8),
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    key: const ValueKey('cost-disciplines-all'),
                    leadingIcon: const Icon(Icons.filter_alt_off_outlined),
                    onPressed: _selectedDisciplines.isEmpty
                        ? null
                        : () => setState(_selectedDisciplines.clear),
                    child: const Text('Toutes disciplines'),
                  ),
                  for (final d in CostDiscipline.values)
                    CheckboxMenuButton(
                      value: _selectedDisciplines.contains(d),
                      closeOnActivate: false,
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selectedDisciplines.add(d);
                        } else {
                          _selectedDisciplines.remove(d);
                        }
                      }),
                      child: Text(d.shortLabel),
                    ),
                ],
                builder: (context, menu, _) => OutlinedButton.icon(
                  key: const ValueKey('cost-discipline-dropdown'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: disciplineLabel == null
                        ? null
                        : colors.secondaryContainer,
                    foregroundColor: disciplineLabel == null
                        ? null
                        : colors.onSecondaryContainer,
                  ),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_drop_down_rounded, size: 18),
                  label: Text(disciplineLabel ?? 'Toutes disciplines'),
                ),
              ),
              if (isWholeProject)
                DropdownButton<String?>(
                  key: const ValueKey('cost-feature-filter-dropdown'),
                  value: activeFeatureFilter,
                  hint: const Text('Tous périmètres'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Tous périmètres (Socle + FEAT)'),
                    ),
                    const DropdownMenuItem<String?>(
                      value: CostCalculator.sharedCoreFilterKey,
                      child: Text('Socle mutualisé uniquement'),
                    ),
                    for (final (_, feat) in scopedFeatures)
                      DropdownMenuItem<String?>(
                        value: feat.id,
                        child: Text(
                          feat.code.trim().isNotEmpty
                              ? '${feat.code.trim()} — ${feat.name}'
                              : feat.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _featureFilterId = v),
                ),
              SizedBox(
                width: 210,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Filtrer code ou titre…',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
            ],
          ),
        ),
        ProjectModerationBanner(
          bannerKey: const ValueKey('cost-wbs-moderation-banner'),
          controller: widget.controller,
          kinds: ProjectWizardModerationTracker.costWbsKinds,
          onlyPendingFilter: effectiveOnlyPending,
          onToggleOnlyPending: (v) =>
              setState(() => _onlyPendingModeration = v),
        ),
        const Divider(height: 1),
            ],
          ),
        ),
        if (lot.itemCount > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: _WbsBuildCharts(lot: lot, spec: spec),
            ),
          ),
        if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calculate_outlined,
                      size: 42,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      spec.wbsItems.isEmpty
                          ? 'Aucun lot WBS chiffré pour le moment.'
                          : 'Aucun lot WBS ne correspond aux filtres actifs.',
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    if (spec.wbsItems.isEmpty)
                      const Text(
                        'Cliquez sur « Pré-chiffrer depuis la Spec » pour générer automatiquement le WBS initial à partir de vos exigences, objets métiers, écrans UX et tests BDD/TDD.',
                        textAlign: TextAlign.center,
                      ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) => _buildWbsCard(
                context,
                project,
                rawProject,
                isWholeProject,
                mutualReport,
                spec,
                filtered[index],
                theme,
                colors,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildWbsCard(
    BuildContext context,
    SpecForgeProject project,
    SpecForgeProject rawProject,
    bool isWholeProject,
    CostMutualizationReport? mutualReport,
    CostForgeSpec spec,
    CostWbsItemSpec item,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final profile = CostCalculator.resolveItemProfile(item, spec);
    final effDays = CostCalculator.itemEffectiveDays(item, spec);
    final effCost = CostCalculator.itemEffectiveCost(item, spec);
    final traceCount = item.requirementIds.length +
        item.businessObjectIds.length +
        item.uxScreenIds.length +
        item.qaFeatureIds.length +
        item.tddSuiteIds.length +
        item.impactFindingIds.length;

    final moderation = projectPrunedModeration(rawProject);
    final modStyle = moderationCardDecoration(
      moderation.entryFor(ReverseSpecArtifactKind.costWbsItem, item.id),
      colors,
    );

    return Card(
      key: ValueKey('cost-wbs-card-${item.id}'),
      margin: EdgeInsets.zero,
      color: modStyle.cardBg,
      shape: modStyle.cardBorder != null
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: modStyle.cardBorder!,
                width: modStyle.borderWidth,
              ),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SpecChatFocusToggle(itemId: item.id),
                    Chip(
                      label: Text(item.code),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(item.priority.code),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(item.discipline.shortLabel),
                      visualDensity: VisualDensity.compact,
                    ),
                    Text(
                      item.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    ProjectModerationBadge(
                      controller: widget.controller,
                      kind: ReverseSpecArtifactKind.costWbsItem,
                      artifactId: item.id,
                      registry: moderation,
                    ),
                  ],
                ),
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final size in CostTShirtSize.standardSizes)
                      InkWell(
                        key: ValueKey('cost-wbs-tshirt-${item.id}-${size.name}'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: !SpecForgePrismScope.of(context).canEdit ? null : () {
                          final updated =
                              item.withTShirtPreset(spec.presetFor(size));
                          _replaceItem(spec, updated);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: item.tshirtSize == size
                                ? colors.primaryContainer
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            size.code,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: item.tshirtSize == size
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Text(
                      '${CostCalculator.formatDays(effDays)} · ${CostCalculator.formatAmount(effCost, spec.currency)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (SpecForgePrismScope.of(context).canEdit) IconButton(
                      tooltip: 'Modifier ce lot WBS',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => _openWbsDialog(
                        context,
                        project,
                        rawProject: rawProject,
                        existing: item,
                      ),
                    ),
                    if (SpecForgePrismScope.of(context).canEdit) IconButton(
                      tooltip: 'Supprimer ce lot WBS',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      onPressed: () {
                        final next = spec.wbsItems
                            .where((w) => w.id != item.id)
                            .toList();
                        widget.controller.updateCostSpec(
                          spec.copyWith(wbsItems: next),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Profil : ${profile.name} (${CostCalculator.formatAmount(profile.effectiveDailyRate(spec.deliveryMode), spec.currency)}/j) · '
                  '${item.isDirectDays ? 'Charge directe fixe : ${CostCalculator.formatDays(item.expectedDays)}' : 'PERT O/M/P : ${item.optimisticDays}/${item.mostLikelyDays}/${item.pessimisticDays} → ${CostCalculator.formatDays(item.expectedDays)}'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Tooltip(
                  message:
                      'Afficher le contenu détaillé, la cause du pré-chiffrage, les formules PERT/IA et les artefacts liés',
                  child: InkWell(
                    key: ValueKey('cost-wbs-detail-btn-${item.id}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => showCostWbsDetailDialog(
                      context,
                      item: item,
                      costSpec: spec,
                      effectiveProject: project,
                      rawProject: rawProject,
                      isWholeProject: isWholeProject,
                      mutualizationReport: mutualReport,
                      onEdit: () => _openWbsDialog(
                        context,
                        project,
                        rawProject: rawProject,
                        existing: item,
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 13,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            traceCount > 0
                                ? 'Détails · $traceCount réf. liées'
                                : 'Détails & calcul',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message:
                      'Générer par réflexion IA un résumé du travail à accomplir sur ce lot WBS (livrables, tâches, règles, impacts SI et tests)',
                  child: InkWell(
                    key: ValueKey('cost-wbs-work-summary-btn-${item.id}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _openWbsWorkSummary(
                      context,
                      item: item,
                      costSpec: spec,
                      effectiveProject: project,
                      rawProject: rawProject,
                      isWholeProject: isWholeProject,
                      mutualizationReport: mutualReport,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: colors.tertiary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 13,
                            color: colors.tertiary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Travail à accomplir (IA)',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.tertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (isWholeProject &&
                (item.isSharedCore || item.featureIds.isNotEmpty)) ...[
              const SizedBox(height: 4),
              CostWbsScopeBadges(item: item, project: rawProject),
            ],
            if (item.description.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(item.description, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openWbsWorkSummary(
    BuildContext context, {
    required CostWbsItemSpec item,
    required CostForgeSpec costSpec,
    required SpecForgeProject effectiveProject,
    required SpecForgeProject rawProject,
    required bool isWholeProject,
    CostMutualizationReport? mutualizationReport,
  }) async {
    final activePrism = SpecForgePrismScope.maybeOf(context);
    final title = '${item.code} — ${item.title}';
    final dossierMarkdown = WbsWorkDossierExporter.buildMarkdown(
      item: item,
      costSpec: costSpec,
      effectiveProject: effectiveProject,
      rawProject: rawProject,
      isWholeProject: isWholeProject,
      mutualizationReport: mutualizationReport,
    );
    final initialOptions = WbsWorkDossierExporter.defaultSummaryOptions(
      item: item,
      activePrism: activePrism,
    );

    final chosen = await showMarkdownSummaryConfigDialog(
      context,
      title: title,
      markdown: dossierMarkdown,
      initialOptions: initialOptions,
      dialogTitle: WbsWorkDossierExporter.summaryDialogTitle,
      generateButtonLabel: WbsWorkDossierExporter.summaryGenerateButtonLabel,
      systemInstructionOverride: WbsWorkDossierExporter.systemInstruction,
    );
    if (chosen == null || !context.mounted) return;

    await showSpecMarkdownViewerDialog(
      context,
      markdown: dossierMarkdown,
      title: title,
      filenameStem: 'wbs_${item.code}_travail',
      surfaceBuilder: widget.markdownViewerSurfaceBuilder,
      aiService: widget.controller.aiService,
      initialPrism: activePrism,
      autoStartSummaryOptions: chosen,
      summarySpeedMode: VibeAiSpeedMode.reasoning,
      summarySystemInstructionOverride:
          WbsWorkDossierExporter.systemInstruction,
      summaryDialogTitle: WbsWorkDossierExporter.summaryDialogTitle,
      summaryGenerateButtonLabel:
          WbsWorkDossierExporter.summaryGenerateButtonLabel,
      summaryProgressTitle: WbsWorkDossierExporter.summaryProgressTitle,
      summaryProgressSubtitle: WbsWorkDossierExporter.summaryProgressSubtitle,
    );
  }

  void _replaceItem(CostForgeSpec spec, CostWbsItemSpec updated) {
    final next = [
      for (final w in spec.wbsItems)
        if (w.id == updated.id) updated else w,
    ];
    widget.controller.updateCostSpec(spec.copyWith(wbsItems: next));
  }

  Future<void> _openWbsDialog(
    BuildContext context,
    SpecForgeProject project, {
    SpecForgeProject? rawProject,
    CostWbsItemSpec? existing,
  }) async {
    final spec = project.costSpec;
    final portfolioSource = rawProject ?? project;
    final showFeatureAttribution = portfolioSource.totalFeatureCount > 1;
    final scopedFeatures = showFeatureAttribution
        ? CostProjectAggregator.scopedFeatures(portfolioSource)
        : const [];
    final nextIndex = spec.wbsItems.length + 1;
    final codeCtrl = TextEditingController(
      text: existing?.code ?? 'WBS-${nextIndex.toString().padLeft(3, '0')}',
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    var mode = existing == null
        ? _WbsEffortInputMode.tshirt
        : (existing.isDirectDays
              ? _WbsEffortInputMode.directDays
              : (existing.tshirtSize == CostTShirtSize.custom
                    ? _WbsEffortInputMode.pert3Points
                    : _WbsEffortInputMode.tshirt));
    var tshirt = existing != null && existing.tshirtSize != CostTShirtSize.custom
        ? existing.tshirtSize
        : CostTShirtSize.m;
    var priority = existing?.priority ?? RequirementPriority.must;
    var discipline = existing?.discipline ?? CostDiscipline.backend;
    var profileId = existing?.profileId ??
        spec.resolveProfileForDiscipline(discipline).id;
    var aiEligible = existing?.aiEligible ?? true;
    var isSharedCore = existing?.isSharedCore ?? false;
    final selectedFeatureIds = <String>{...?existing?.featureIds};

    final preset = spec.presetFor(tshirt);
    final directCtrl = TextEditingController(
      text: (existing?.expectedDays ?? preset.mostLikelyDays).toStringAsFixed(1),
    );
    final optCtrl = TextEditingController(
      text: (existing?.optimisticDays ?? preset.optimisticDays).toString(),
    );
    final mostCtrl = TextEditingController(
      text: (existing?.mostLikelyDays ?? preset.mostLikelyDays).toString(),
    );
    final pessCtrl = TextEditingController(
      text: (existing?.pessimisticDays ?? preset.pessimisticDays).toString(),
    );

    final saved = await showDialog<CostWbsItemSpec>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(
            existing == null ? 'Nouveau lot Build WBS' : 'Modifier ${existing.code}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(labelText: 'Code'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('cost-wbs-dialog-title-input'),
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Intitulé du lot *',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Hypothèses & livrables inclus',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<RequirementPriority>(
                          initialValue: priority,
                          decoration: const InputDecoration(
                            labelText: 'Lot MoSCoW',
                          ),
                          items: [
                            for (final p in RequirementPriority.values)
                              DropdownMenuItem(
                                value: p,
                                child: Text('${p.code} (${p.label})'),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setModal(() => priority = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<CostDiscipline>(
                          initialValue: discipline,
                          decoration: const InputDecoration(
                            labelText: 'Discipline',
                          ),
                          items: [
                            for (final d in CostDiscipline.values)
                              DropdownMenuItem(value: d, child: Text(d.label)),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setModal(() {
                                discipline = v;
                                profileId =
                                    spec.resolveProfileForDiscipline(v).id;
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: spec.profiles.any((p) => p.id == profileId)
                        ? profileId
                        : spec.profiles.first.id,
                    decoration: const InputDecoration(labelText: 'Profil TJM'),
                    items: [
                      for (final p in spec.profiles)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.code} — ${p.name} (${CostCalculator.formatAmount(p.effectiveDailyRate(spec.deliveryMode), spec.currency)}/j)',
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setModal(() => profileId = v);
                    },
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<_WbsEffortInputMode>(
                    segments: const [
                      ButtonSegment(
                        value: _WbsEffortInputMode.tshirt,
                        label: Text('Taille T-shirt'),
                      ),
                      ButtonSegment(
                        value: _WbsEffortInputMode.directDays,
                        label: Text('Jours/homme (fixe)'),
                      ),
                      ButtonSegment(
                        value: _WbsEffortInputMode.pert3Points,
                        label: Text('PERT 3 points (j/h)'),
                      ),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => setModal(() => mode = s.first),
                  ),
                  const SizedBox(height: 12),
                  if (mode == _WbsEffortInputMode.tshirt)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in CostTShirtSize.standardSizes)
                          ChoiceChip(
                            label: Text(
                              '${s.code} (${CostCalculator.formatDays(spec.presetFor(s).expectedDays)})',
                            ),
                            selected: tshirt == s,
                            onSelected: (_) => setModal(() => tshirt = s),
                          ),
                      ],
                    )
                  else if (mode == _WbsEffortInputMode.directDays)
                    TextField(
                      key: const ValueKey('cost-wbs-dialog-direct-days-input'),
                      controller: directCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Charge fixe en jours/homme (j/h)',
                        border: OutlineInputBorder(),
                      ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: optCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Optimiste O (j/h)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: mostCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Probable M (j/h)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: pessCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Pessimiste P (j/h)',
                            ),
                          ),
                        ),
                      ],
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Éligible à l’accélération IA'),
                    value: aiEligible,
                    onChanged: (v) => setModal(() => aiEligible = v),
                  ),
                  if (showFeatureAttribution) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Lot de socle mutualisé'),
                      subtitle: const Text(
                        'Objets métiers partagés, Design System, SSO ou socle transverse',
                      ),
                      value: isSharedCore,
                      onChanged: (v) => setModal(() => isSharedCore = v),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Features concernées',
                      style: Theme.of(ctx).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (_, feat) in scopedFeatures)
                          FilterChip(
                            label: Text(
                              feat.code.trim().isNotEmpty
                                  ? feat.code.trim()
                                  : feat.name,
                            ),
                            selected: selectedFeatureIds.contains(feat.id),
                            onSelected: (selected) => setModal(() {
                              if (selected) {
                                selectedFeatureIds.add(feat.id);
                              } else {
                                selectedFeatureIds.remove(feat.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('cost-wbs-dialog-save-btn'),
              onPressed: () {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) return;
                var base = CostWbsItemSpec(
                  id: existing?.id ?? 'wbs_${shortid.generate()}',
                  code: codeCtrl.text.trim().isEmpty
                      ? 'WBS-001'
                      : codeCtrl.text.trim(),
                  title: title,
                  description: descCtrl.text.trim(),
                  discipline: discipline,
                  priority: priority,
                  profileId: profileId,
                  aiEligible: aiEligible,
                  moduleId: existing?.moduleId ?? '',
                  requirementIds: existing?.requirementIds ?? const [],
                  businessObjectIds: existing?.businessObjectIds ?? const [],
                  uxScreenIds: existing?.uxScreenIds ?? const [],
                  qaFeatureIds: existing?.qaFeatureIds ?? const [],
                  tddSuiteIds: existing?.tddSuiteIds ?? const [],
                  impactFindingIds: existing?.impactFindingIds ?? const [],
                  featureIds: selectedFeatureIds.toList(),
                  isSharedCore: isSharedCore,
                  origin: existing?.origin ?? 'manual',
                );
                if (mode == _WbsEffortInputMode.tshirt) {
                  base = base.withTShirtPreset(spec.presetFor(tshirt));
                } else if (mode == _WbsEffortInputMode.directDays) {
                  final d = double.tryParse(
                        directCtrl.text.replaceAll(',', '.'),
                      ) ??
                      1.0;
                  base = base.withDirectDays(d);
                } else {
                  final rawO =
                      (double.tryParse(optCtrl.text.replaceAll(',', '.')) ??
                              1.0)
                          .clamp(0.0, 10000.0);
                  final rawM =
                      (double.tryParse(mostCtrl.text.replaceAll(',', '.')) ??
                              rawO)
                          .clamp(0.0, 10000.0);
                  final rawP =
                      (double.tryParse(pessCtrl.text.replaceAll(',', '.')) ??
                              rawM)
                          .clamp(0.0, 10000.0);
                  final sorted = <double>[rawO, rawM, rawP]..sort();
                  base = base.copyWith(
                    tshirtSize: CostTShirtSize.custom,
                    optimisticDays: sorted[0],
                    mostLikelyDays: sorted[1],
                    pessimisticDays: sorted[2],
                  );
                }
                Navigator.of(ctx).pop(base);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final nextList = List<CostWbsItemSpec>.from(spec.wbsItems);
    final idx = nextList.indexWhere((w) => w.id == saved.id);
    if (idx >= 0) {
      nextList[idx] = saved;
    } else {
      nextList.add(saved);
    }
    await widget.controller.updateCostSpec(spec.copyWith(wbsItems: nextList));
  }
}

class _KpiChip extends StatelessWidget {
  const _KpiChip({
    super.key,
    required this.label,
    required this.value,
    required this.colors,
    this.highlight = false,
  });

  final String label;
  final String value;
  final ColorScheme colors;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: highlight
            ? colors.primaryContainer.withValues(alpha: 0.5)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelSmall),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
