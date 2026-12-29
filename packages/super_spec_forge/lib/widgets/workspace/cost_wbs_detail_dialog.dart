/// Boîte de dialogue détaillée d'inspection et de traçabilité d'un lot Build WBS
/// ([CostWbsDetailDialog], [showCostWbsDetailDialog]).
///
/// Explique pour un [CostWbsItemSpec] donné :
/// - l'origine et la cause du chiffrage / pré-chiffrage (`seed`, `ai`, `manual`),
///   les facteurs de complexité observés et la mutualisation inter-features ;
/// - la décomposition mathématique complète (PERT 3 points O/M/P, écart-type,
///   accélération IA par discipline, profil TJM effectif et quote-part transverses) ;
/// - l'impact sur le SI (domaines applicatifs, applicatifs, capacités, objets
///   métiers existants, connecteurs externes, similitudes et risques) ;
/// - le contenu détaillé résolu de chaque artefact lié (exigences `EXF`/`ENF`,
///   objets métiers + mutualisation, écrans UX `SCR`, features `BDD` et suites `TDD`).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/business_object_spec.dart';
import '../../models/business_rule_spec.dart';
import '../../models/cost/cost_forge_spec.dart';
import '../../models/cost/cost_wbs_item_spec.dart';
import '../../models/event_storming_spec.dart';
import '../../models/example_mapping_spec.dart';
import '../../models/impact_analysis_spec.dart';
import '../../models/qa/gherkin_feature_spec.dart';
import '../../models/qa/qa_fixture_spec.dart';
import '../../models/qa/tdd_suite_spec.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../models/ux/ux_document_spec.dart';
import '../../models/ux/ux_journey_spec.dart';
import '../../models/ux/ux_screen_spec.dart';
import '../../services/cost_calculator.dart';
import '../../services/cost_impact_links.dart';
import '../../services/cost_project_aggregator.dart';
import '../../services/project_si_impact_aggregator.dart';
import '../../services/spec_storage_slug.dart';

/// Ouvre la boîte de dialogue de détail, d'explication du chiffrage et de traçabilité
/// complète pour le lot WBS [item].
Future<void> showCostWbsDetailDialog(
  BuildContext context, {
  required CostWbsItemSpec item,
  required CostForgeSpec costSpec,
  required SpecForgeProject effectiveProject,
  required SpecForgeProject rawProject,
  required bool isWholeProject,
  CostMutualizationReport? mutualizationReport,
  VoidCallback? onEdit,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => CostWbsDetailDialog(
      item: item,
      costSpec: costSpec,
      effectiveProject: effectiveProject,
      rawProject: rawProject,
      isWholeProject: isWholeProject,
      mutualizationReport: mutualizationReport,
      onEdit: onEdit,
    ),
  );
}

/// Boîte de dialogue pédagogique et exhaustive présentant le contenu, la cause du
/// pré-chiffrage, le détail de calcul PERT/IA/TJM et les artefacts liés d'un lot WBS.
class CostWbsDetailDialog extends StatelessWidget {
  /// Crée la boîte de dialogue d'inspection pour [item].
  const CostWbsDetailDialog({
    required this.item,
    required this.costSpec,
    required this.effectiveProject,
    required this.rawProject,
    required this.isWholeProject,
    this.mutualizationReport,
    this.onEdit,
    super.key,
  });

  /// Lot WBS inspecté.
  final CostWbsItemSpec item;

  /// Spécification FinOps active (projet ou feature).
  final CostForgeSpec costSpec;

  /// Projet effectif (projet consolidé ou feature active).
  final SpecForgeProject effectiveProject;

  /// Projet brut portant le portefeuille Initiatives & Features.
  final SpecForgeProject rawProject;

  /// Vrai en portée « Tout le projet ».
  final bool isWholeProject;

  /// Rapport de mutualisation optionnel en portée projet.
  final CostMutualizationReport? mutualizationReport;

  /// Action optionnelle ouvrant la modale d'édition du lot.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final resolved = _ResolvedWbsTraceability.resolve(
      item: item,
      effectiveProject: effectiveProject,
      rawProject: rawProject,
      mutualizationReport: mutualizationReport,
    );
    final axes = WbsComplexityAxes._compute(
      resolved: resolved,
      rawProject: rawProject,
      isWholeProject: isWholeProject,
      mutualizationReport: mutualizationReport,
    );

    final profile = CostCalculator.resolveItemProfile(item, costSpec);
    final dailyRate = profile.effectiveDailyRate(costSpec.deliveryMode);
    final classicDays = CostCalculator.itemClassicDays(item);
    final aiDays = CostCalculator.itemAiDays(item, costSpec);
    final effDays = CostCalculator.itemEffectiveDays(item, costSpec);
    final classicCost = CostCalculator.itemClassicCost(item, costSpec);
    final effCost = CostCalculator.itemEffectiveCost(item, costSpec);
    final savedDays = classicDays - aiDays;
    final savedCost = classicCost - effCost;
    final gainPct = (costSpec.aiProductivity.enabled && item.aiEligible)
        ? costSpec.aiProductivity.gainPctFor(item.discipline)
        : 0.0;

    final ratios = costSpec.transverseRatios;
    final transversePct =
        ratios.projectManagementPct +
        ratios.architectureDevOpsPct +
        ratios.transverseQaPct;
    final loadedMultiplier =
        (1.0 + transversePct / 100.0) * (1.0 + ratios.contingencyPct / 100.0);
    final indicativeLoadedCost = effCost * loadedMultiplier;

    final originMeta = _originDescriptor(item.origin);
    final totalRefs =
        item.requirementIds.length +
        item.businessObjectIds.length +
        item.uxScreenIds.length +
        item.qaFeatureIds.length +
        item.tddSuiteIds.length +
        item.impactFindingIds.length;

    return AlertDialog(
      key: ValueKey('cost-wbs-detail-dialog-${item.id}'),
      titlePadding: const EdgeInsets.fromLTRB(22, 18, 16, 12),
      contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.analytics_outlined,
              size: 22,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Pill(
                      label: item.code,
                      bg: colors.primaryContainer,
                      fg: colors.onPrimaryContainer,
                      bold: true,
                    ),
                    _Pill(
                      label: '${item.priority.code} (${item.priority.label})',
                      bg: colors.secondaryContainer,
                      fg: colors.onSecondaryContainer,
                    ),
                    _Pill(
                      label: item.discipline.label,
                      bg: colors.surfaceContainerHighest,
                      fg: colors.onSurfaceVariant,
                    ),
                    _Pill(
                      icon: originMeta.icon,
                      label: originMeta.label,
                      bg: colors.tertiaryContainer.withValues(alpha: 0.75),
                      fg: colors.onTertiaryContainer,
                    ),
                    if (item.isSharedCore || item.featureIds.length > 1)
                      _Pill(
                        icon: Icons.hub_outlined,
                        label: 'Socle mutualisé',
                        bg: colors.tertiaryContainer,
                        fg: colors.onTertiaryContainer,
                        bold: true,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  item.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (resolved.module != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Module fonctionnel : ${resolved.module!.name}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
      content: SizedBox(
        width: 780,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 1),
              const SizedBox(height: 14),

              // 1. Cause & origine du pré-chiffrage / contenu
              _SectionCard(
                icon: Icons.lightbulb_outline_rounded,
                title: 'Origine, cause du chiffrage & périmètre',
                colors: colors,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _buildCauseExplanation(
                        item: item,
                        resolved: resolved,
                        axes: axes,
                        isWholeProject: isWholeProject,
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.45,
                        color: colors.onSurface,
                      ),
                    ),
                    if (item.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Hypothèses & livrables inclus',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.description.trim(),
                              style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (resolved.features.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        item.isSharedCore || resolved.features.length > 1
                            ? 'Features bénéficiaires de ce lot mutualisé (${resolved.features.length}) :'
                            : 'Feature de rattachement :',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final f in resolved.features)
                            _Pill(
                              icon: Icons.extension_outlined,
                              label: f.displayLabel,
                              bg: colors.secondaryContainer.withValues(
                                alpha: 0.75,
                              ),
                              fg: colors.onSecondaryContainer,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Décomposition mathématique PERT, IA & TJM
              _SectionCard(
                icon: Icons.calculate_outlined,
                title: 'Décomposition du calcul (PERT, Gain IA & TJM)',
                colors: colors,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        _MetricTile(
                          label: item.isDirectDays
                              ? 'Charge directe fixe'
                              : 'Charge PERT classique',
                          value: CostCalculator.formatDays(classicDays),
                          sub: item.isDirectDays
                              ? 'Saisie fixe (O = M = P)'
                              : 'Taille ${item.tshirtSize.code} · O:${_fmtNum(item.optimisticDays)} / M:${_fmtNum(item.mostLikelyDays)} / P:${_fmtNum(item.pessimisticDays)}',
                          colors: colors,
                        ),
                        _MetricTile(
                          label: 'Charge retenue',
                          value: CostCalculator.formatDays(effDays),
                          sub: costSpec.aiProductivity.enabled &&
                                  item.aiEligible &&
                                  gainPct > 0
                              ? 'Gain IA -${gainPct.toStringAsFixed(0)} % (-${CostCalculator.formatDays(savedDays)})'
                              : (item.aiEligible
                                    ? 'IA désactivée (étape 1)'
                                    : 'Non éligible IA (incompressible)'),
                          colors: colors,
                        ),
                        _MetricTile(
                          label: 'Coût WBS direct',
                          value: CostCalculator.formatAmount(
                            effCost,
                            costSpec.currency,
                          ),
                          sub:
                              '${profile.code} · ${CostCalculator.formatAmount(dailyRate, costSpec.currency)}/j (${costSpec.deliveryMode.label})',
                          colors: colors,
                          highlight: true,
                        ),
                        if (savedCost > 0.01)
                          _MetricTile(
                            label: 'Économie IA sur ce lot',
                            value:
                                '-${CostCalculator.formatAmount(savedCost, costSpec.currency)}',
                            sub:
                                'Classique : ${CostCalculator.formatAmount(classicCost, costSpec.currency)}',
                            colors: colors,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _FormulaLine(
                      label: item.isDirectDays ? 'Mode direct' : 'Formule PERT',
                      formula: item.isDirectDays
                          ? 'Charge fixe = ${CostCalculator.formatDays(classicDays)} (écart-type σ = 0)'
                          : 'E = (${_fmtNum(item.optimisticDays)} + 4×${_fmtNum(item.mostLikelyDays)} + ${_fmtNum(item.pessimisticDays)}) / 6 = ${CostCalculator.formatDays(classicDays)}  ·  σ = ${_fmtNum(item.stdDevDays)} j/h  ·  σ² = ${_fmtNum(item.varianceDays)}',
                      colors: colors,
                    ),
                    const SizedBox(height: 6),
                    _FormulaLine(
                      label: 'Profil & TJM',
                      formula:
                          '${profile.name} (${profile.seniority}) — Interne ${CostCalculator.formatAmount(profile.internalDailyRate, costSpec.currency)}/j · Externe ${CostCalculator.formatAmount(profile.externalDailyRate, costSpec.currency)}/j → Effectif (${costSpec.deliveryMode.label}) = ${CostCalculator.formatAmount(dailyRate, costSpec.currency)}/j',
                      colors: colors,
                    ),
                    const SizedBox(height: 6),
                    _FormulaLine(
                      label: 'Effet transverses',
                      formula:
                          'Hors forfait : PM +${_fmtNum(ratios.projectManagementPct)} %, Archi/DevOps +${_fmtNum(ratios.architectureDevOpsPct)} %, QA transverse +${_fmtNum(ratios.transverseQaPct)} %, Aléas +${_fmtNum(ratios.contingencyPct)} % → coût complet indicatif ≈ ${CostCalculator.formatAmount(indicativeLoadedCost, costSpec.currency)}',
                      colors: colors,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Impact sur le SI du lot WBS
              _WbsSiImpactSection(
                siImpact: axes.siImpact,
                colors: colors,
              ),
              const SizedBox(height: 12),

              // 4. Axes de complexité du périmètre (Event Storming, RG, Example Map, Objets, UX, BDD, TDD, Impacts)
              _SectionCard(
                key: const ValueKey('cost-wbs-detail-complexity-axes'),
                icon: Icons.radar_rounded,
                title: 'Axes de complexité du périmètre (${axes.scopeLabel})',
                colors: colors,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            axes.isDependencyScoped
                                ? 'Indicateurs calculés à partir des dépendances liées à ce lot WBS (${axes.scopeLabel}) pour apprécier sa difficulté réelle :'
                                : 'Indicateurs issus des ateliers Métier, UX et QA sur ${axes.scopeLabel} pour apprécier la difficulté réelle du lot :',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _DifficultyBadge(
                          level: axes.overallLevel,
                          prefix: 'Global : ',
                          colors: colors,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCols = constraints.maxWidth >= 560;
                        final cardWidth = twoCols
                            ? (constraints.maxWidth - 10) / 2
                            : constraints.maxWidth;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            for (final card in axes.cards)
                              SizedBox(
                                width: cardWidth,
                                child: _ComplexityAxisTile(
                                  card: card,
                                  colors: colors,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 4. Artefacts liés résolus
              _SectionCard(
                icon: Icons.link_rounded,
                title:
                    'Contenu & traçabilité des artefacts liés ($totalRefs réf.)',
                colors: colors,
                child: totalRefs == 0
                    ? Text(
                        'Aucun artefact spécifique (EXF, objet métier, écran UX, BDD ou TDD) n’est explicitement rattaché à ce lot. '
                        'Il correspond à un chantier transverse, technique ou saisi manuellement.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (resolved.functionalRequirements.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Exigences fonctionnelles (${resolved.functionalRequirements.length})',
                              icon: Icons.rule_folder_outlined,
                              colors: colors,
                              children: [
                                for (final entry
                                    in resolved.functionalRequirements)
                                  _ArtifactRow(
                                    code: entry.req.code.trim().isNotEmpty
                                        ? entry.req.code.trim()
                                        : entry.req.id,
                                    title: entry.req.title,
                                    badge: entry.req.priority.code,
                                    featureBadge: entry.featureCode,
                                    detail: [
                                      if (entry.req.description
                                          .trim()
                                          .isNotEmpty)
                                        entry.req.description.trim(),
                                      'Complexité : ${entry.req.acceptanceCriteria.length} critère(s) d’acceptation, ${entry.req.actorIds.length} acteur(s)',
                                    ].join(' · '),
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.nonFunctionalRequirements.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Exigences non fonctionnelles (${resolved.nonFunctionalRequirements.length})',
                              icon: Icons.shield_outlined,
                              colors: colors,
                              children: [
                                for (final entry
                                    in resolved.nonFunctionalRequirements)
                                  _ArtifactRow(
                                    code: entry.enf.code.trim().isNotEmpty
                                        ? entry.enf.code.trim()
                                        : entry.enf.id,
                                    title: entry.enf.title,
                                    badge: entry.enf.category.label,
                                    featureBadge: entry.featureCode,
                                    detail: [
                                      if (entry.enf.description
                                          .trim()
                                          .isNotEmpty)
                                        entry.enf.description.trim(),
                                      if (entry.enf.targetMetric
                                          .trim()
                                          .isNotEmpty)
                                        'Cible : ${entry.enf.targetMetric.trim()}',
                                    ].join(' · '),
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.businessObjects.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Objets métiers (${resolved.businessObjects.length})',
                              icon: Icons.data_object_rounded,
                              colors: colors,
                              children: [
                                for (final entry in resolved.businessObjects)
                                  _ArtifactRow(
                                    code: entry.object.technicalName
                                            .trim()
                                            .isNotEmpty
                                        ? entry.object.technicalName.trim()
                                        : entry.object.id,
                                    title: entry.object.name,
                                    badge: entry.mutualizedFeatureCodes.length >
                                            1
                                        ? 'Mutualisé (${entry.mutualizedFeatureCodes.length} FEAT)'
                                        : 'Entité',
                                    featureBadge: entry
                                            .mutualizedFeatureCodes
                                            .isNotEmpty
                                        ? entry.mutualizedFeatureCodes
                                              .take(4)
                                              .join(', ')
                                        : null,
                                    detail: [
                                      if (entry.object.description
                                          .trim()
                                          .isNotEmpty)
                                        entry.object.description.trim(),
                                      '${entry.object.totalAttributeCount} attribut(s) · ${entry.object.relations.length} relation(s) · ${entry.object.lifecycleStates.length} état(s)',
                                    ].join(' · '),
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.uxScreens.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Écrans UX (${resolved.uxScreens.length})',
                              icon: Icons.web_outlined,
                              colors: colors,
                              children: [
                                for (final entry in resolved.uxScreens)
                                  _ArtifactRow(
                                    code: entry.screen.code.trim().isNotEmpty
                                        ? entry.screen.code.trim()
                                        : entry.screen.id,
                                    title: entry.screen.name,
                                    badge: entry.screen.pattern.label,
                                    featureBadge: entry.featureCode,
                                    detail: [
                                      if (entry.screen.purpose
                                          .trim()
                                          .isNotEmpty)
                                        entry.screen.purpose.trim(),
                                      '${entry.screen.zones.length} zone(s) · ${entry.screen.actions.length} action(s)',
                                    ].join(' · '),
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.qaFeatures.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Features Gherkin BDD (${resolved.qaFeatures.length})',
                              icon: Icons.science_outlined,
                              colors: colors,
                              children: [
                                for (final entry in resolved.qaFeatures)
                                  _ArtifactRow(
                                    code: entry.feature.code.trim().isNotEmpty
                                        ? entry.feature.code.trim()
                                        : entry.feature.id,
                                    title: entry.feature.title,
                                    badge:
                                        '${entry.feature.scenarios.length} scénario(s)',
                                    featureBadge: entry.featureCode,
                                    detail: entry.feature.narrative
                                        .trim()
                                        .isNotEmpty
                                        ? entry.feature.narrative.trim()
                                        : 'Automatisation Gherkin BDD.',
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.tddSuites.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Suites de tests TDD (${resolved.tddSuites.length})',
                              icon: Icons.verified_outlined,
                              colors: colors,
                              children: [
                                for (final entry in resolved.tddSuites)
                                  _ArtifactRow(
                                    code: entry.suite.code.trim().isNotEmpty
                                        ? entry.suite.code.trim()
                                        : entry.suite.id,
                                    title: entry.suite.name,
                                    badge:
                                        '${entry.suite.cases.length} cas · ${entry.suite.layer.label}',
                                    featureBadge: entry.featureCode,
                                    detail: entry.suite.description
                                        .trim()
                                        .isNotEmpty
                                        ? entry.suite.description.trim()
                                        : 'Tests unitaires / contrats TDD.',
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.impactFindings.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Impacts SI chiffrés (${resolved.impactFindings.length})',
                              icon: Icons.hub_outlined,
                              colors: colors,
                              children: [
                                for (final entry in resolved.impactFindings)
                                  _ArtifactRow(
                                    code: CostImpactLinks.refLabel(
                                      entry.finding,
                                    ),
                                    title: entry.finding.targetName,
                                    badge:
                                        '${entry.finding.actionType.label} · ${entry.finding.impactLevel.label}',
                                    featureBadge: entry.feature.code
                                            .trim()
                                            .isNotEmpty
                                        ? entry.feature.code.trim()
                                        : null,
                                    detail:
                                        entry.finding.proposedChanges
                                            .trim()
                                            .isNotEmpty
                                        ? entry.finding.proposedChanges.trim()
                                        : entry.finding.rationale.trim(),
                                    colors: colors,
                                  ),
                              ],
                            ),
                          if (resolved.unresolvedRefs.isNotEmpty)
                            _ArtifactGroup(
                              title:
                                  'Autres références liées (${resolved.unresolvedRefs.length})',
                              icon: Icons.tag_rounded,
                              colors: colors,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final rawRef
                                        in resolved.unresolvedRefs)
                                      _Pill(
                                        label: rawRef,
                                        bg: colors.surfaceContainerHighest,
                                        fg: colors.onSurfaceVariant,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (onEdit != null)
          OutlinedButton.icon(
            key: const ValueKey('cost-wbs-detail-edit-btn'),
            onPressed: () {
              Navigator.of(context).pop();
              onEdit!();
            },
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Modifier ce lot'),
          ),
        FilledButton(
          key: const ValueKey('cost-wbs-detail-close-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  static ({String label, IconData icon}) _originDescriptor(String origin) =>
      switch (origin.trim().toLowerCase()) {
        'seed' => (
          label: 'Pré-chiffrage auto',
          icon: Icons.auto_fix_high_rounded,
        ),
        'ai' => (label: 'Chiffrage IA', icon: Icons.auto_awesome_rounded),
        _ => (label: 'Saisie manuelle', icon: Icons.edit_note_rounded),
      };

  static String _buildCauseExplanation({
    required CostWbsItemSpec item,
    required _ResolvedWbsTraceability resolved,
    required WbsComplexityAxes axes,
    required bool isWholeProject,
  }) {
    final parts = <String>[];
    switch (item.origin.trim().toLowerCase()) {
      case 'seed':
        parts.add(
          'Ce lot a été généré automatiquement par le moteur de pré-chiffrage (CostAutoSeeder) à partir des artefacts formalisés dans les spécifications.',
        );
      case 'ai':
        parts.add(
          'Ce lot a été structuré et calibré par l’agent IA « WBS & PERT Cost Estimator » en agrégeant les exigences, objets métiers, écrans UX et tests du périmètre.',
        );
      default:
        parts.add(
          'Ce lot a été créé ou ajusté manuellement dans le découpage WBS.',
        );
    }

    final drivers = <String>[];
    if (resolved.functionalRequirements.isNotEmpty) {
      final totalCriteria = resolved.functionalRequirements.fold<int>(
        0,
        (s, e) => s + e.req.acceptanceCriteria.length,
      );
      drivers.add(
        '${resolved.functionalRequirements.length} exigence(s) fonctionnelle(s)'
        '${totalCriteria > 0 ? ' ($totalCriteria critère(s) d’acceptation)' : ''}',
      );
    }
    if (resolved.nonFunctionalRequirements.isNotEmpty) {
      drivers.add(
        '${resolved.nonFunctionalRequirements.length} exigence(s) non fonctionnelle(s) (sécurité/scalabilité/conformité)',
      );
    }
    if (resolved.businessObjects.isNotEmpty) {
      final totalAttrs = resolved.businessObjects.fold<int>(
        0,
        (s, e) => s + e.object.totalAttributeCount,
      );
      final totalStates = resolved.businessObjects.fold<int>(
        0,
        (s, e) => s + e.object.lifecycleStates.length,
      );
      drivers.add(
        '${resolved.businessObjects.length} objet(s) métier(s) ($totalAttrs attribut(s)'
        '${totalStates > 0 ? ', $totalStates état(s) de cycle de vie' : ''})',
      );
    }
    if (resolved.uxScreens.isNotEmpty) {
      drivers.add('${resolved.uxScreens.length} écran(s) UX');
    }
    if (resolved.qaFeatures.isNotEmpty) {
      final totalScenarios = resolved.qaFeatures.fold<int>(
        0,
        (s, e) => s + e.feature.scenarios.length,
      );
      drivers.add(
        '${resolved.qaFeatures.length} feature(s) BDD ($totalScenarios scénario(s))',
      );
    }
    if (resolved.tddSuites.isNotEmpty) {
      final totalCases = resolved.tddSuites.fold<int>(
        0,
        (s, e) => s + e.suite.cases.length,
      );
      drivers.add(
        '${resolved.tddSuites.length} suite(s) TDD ($totalCases cas unitaire(s))',
      );
    }

    if (drivers.isNotEmpty) {
      parts.add('Facteurs directs liés : ${drivers.join(', ')}.');
    }

    final scopeHighlights = <String>[
      if (axes.esSteps > 0) '${axes.esSteps} étape(s) Event Storming',
      if (axes.rgCount > 0) '${axes.rgCount} règle(s) RG',
      if (axes.emExamples > 0)
        'Example Map ${axes.emLevel.label.toLowerCase()} (${axes.emExamples} ex.)',
      if (axes.bddScenarios > 0) '${axes.bddScenarios} scénario(s) BDD',
      if (axes.tddCases > 0) '${axes.tddCases} cas TDD',
    ];
    if (scopeHighlights.isNotEmpty) {
      parts.add(
        'Contexte d’atelier (${axes.scopeLabel}) : ${scopeHighlights.join(' · ')}.',
      );
    }

    if (isWholeProject &&
        (item.isSharedCore || resolved.features.length > 1)) {
      parts.add(
        'Mutualisation projet : ce lot appartient au Socle mutualisé afin de n’être chiffré qu’une seule fois pour l’ensemble des features consommatrices (sans double comptage).',
      );
    }

    return parts.join(' ');
  }

  static String _fmtNum(double v) {
    if ((v - v.roundToDouble()).abs() < 0.05) {
      return v.round().toString();
    }
    return v.toStringAsFixed(1).replaceAll('.', ',');
  }
}

class _ResolvedWbsTraceability {
  const _ResolvedWbsTraceability({
    required this.module,
    required this.features,
    required this.functionalRequirements,
    required this.nonFunctionalRequirements,
    required this.businessObjects,
    required this.uxScreens,
    required this.qaFeatures,
    required this.tddSuites,
    required this.impactFindings,
    required this.unresolvedRefs,
  });

  final SpecModule? module;
  final List<SpecFeatureSpec> features;
  final List<
    ({FunctionalRequirement req, String? featureCode, List<String> featureIds})
  >
  functionalRequirements;
  final List<
    ({
      NonFunctionalRequirement enf,
      String? featureCode,
      List<String> featureIds,
    })
  >
  nonFunctionalRequirements;
  final List<
    ({
      BusinessObjectSpec object,
      List<String> mutualizedFeatureCodes,
      List<String> featureIds,
      List<String> sourceObjectIds,
    })
  >
  businessObjects;
  final List<({UxScreenSpec screen, String? featureCode, List<String> featureIds})>
  uxScreens;
  final List<
    ({GherkinFeatureSpec feature, String? featureCode, List<String> featureIds})
  >
  qaFeatures;
  final List<
    ({TddTestSuiteSpec suite, String? featureCode, List<String> featureIds})
  >
  tddSuites;

  /// Impacts SI explicitement portés par le lot, avec leur FEAT propriétaire.
  final List<({ImpactFindingSpec finding, SpecFeatureSpec feature})>
  impactFindings;
  final List<String> unresolvedRefs;

  int get linkedArtifactCount =>
      functionalRequirements.length +
      nonFunctionalRequirements.length +
      businessObjects.length +
      uxScreens.length +
      qaFeatures.length +
      tddSuites.length +
      impactFindings.length;

  bool get hasLinkedArtifacts => linkedArtifactCount > 0;

  static _ResolvedWbsTraceability resolve({
    required CostWbsItemSpec item,
    required SpecForgeProject effectiveProject,
    required SpecForgeProject rawProject,
    CostMutualizationReport? mutualizationReport,
  }) {
    final featurePool = rawProject.allFeatures;
    final featureById = <String, SpecFeatureSpec>{
      for (final f in featurePool) f.id: f,
    };

    // Module fonctionnel
    SpecModule? module;
    if (item.moduleId.trim().isNotEmpty) {
      final needle = item.moduleId.trim().toLowerCase();
      for (final m in effectiveProject.cahierDesCharges.modules) {
        if (m.id.toLowerCase() == needle || m.name.toLowerCase() == needle) {
          module = m;
          break;
        }
      }
    }

    // Features explicitement rattachées via item.featureIds
    final explicitFeatures = <SpecFeatureSpec>[];
    final seenExplicitFeatIds = <String>{};
    for (final ref in item.featureIds) {
      final norm = ref.trim().toLowerCase();
      if (norm.isEmpty) continue;
      for (final f in featurePool) {
        if (f.id.toLowerCase() == norm ||
            (f.code.trim().isNotEmpty &&
                f.code.trim().toLowerCase() == norm)) {
          if (seenExplicitFeatIds.add(f.id)) explicitFeatures.add(f);
          break;
        }
      }
    }

    final unresolved = <String>[];

    // 1. Exigences (EF/EXF + ENF) — recherche dans effectiveProject puis toutes les features
    final funcReqs =
        <
          ({
            FunctionalRequirement req,
            String? featureCode,
            List<String> featureIds,
          })
        >[];
    final seenFuncIds = <String>{};
    final nonFuncReqs =
        <
          ({
            NonFunctionalRequirement enf,
            String? featureCode,
            List<String> featureIds,
          })
        >[];
    final seenEnfIds = <String>{};

    for (final rawRef in item.requirementIds) {
      final needle = rawRef.trim().toLowerCase();
      if (needle.isEmpty) continue;
      var matched = false;

      // Recherche dans les exigences fonctionnelles
      for (final r in effectiveProject.cahierDesCharges.functionalRequirements) {
        if (_matchesIdOrCode(r.id, r.code, needle)) {
          if (seenFuncIds.add(r.id)) {
            final ownerIds =
                mutualizationReport?.requirementFeatureIds[r.id] ??
                _findFuncReqOwnerFeatureIds(r, featurePool);
            final fCode = ownerIds.isNotEmpty
                ? (mutualizationReport?.featureCodeById[ownerIds.first] ??
                      _featureShortCode(featureById[ownerIds.first]))
                : null;
            funcReqs.add((
              req: r,
              featureCode: fCode,
              featureIds: List<String>.unmodifiable(ownerIds),
            ));
          }
          matched = true;
          break;
        }
      }
      if (!matched) {
        for (final feat in featurePool) {
          for (final r in feat.cahierDesCharges.functionalRequirements) {
            if (_matchesIdOrCodeWithFeaturePrefix(
              r.id,
              r.code,
              feat.code,
              needle,
            )) {
              if (seenFuncIds.add('${feat.id}:${r.id}')) {
                funcReqs.add((
                  req: r,
                  featureCode: _featureShortCode(feat),
                  featureIds: <String>[feat.id],
                ));
              }
              matched = true;
              break;
            }
          }
          if (matched) break;
        }
      }

      // Recherche dans les exigences non fonctionnelles
      if (!matched) {
        for (final e
            in effectiveProject.cahierDesCharges.nonFunctionalRequirements) {
          if (_matchesIdOrCode(e.id, e.code, needle)) {
            if (seenEnfIds.add(e.id)) {
              final ownerIds =
                  mutualizationReport?.nfrFeatureIds[e.id] ??
                  _findEnfOwnerFeatureIds(e, featurePool);
              final fCode = ownerIds.isNotEmpty
                  ? (mutualizationReport?.featureCodeById[ownerIds.first] ??
                        _featureShortCode(featureById[ownerIds.first]))
                  : null;
              nonFuncReqs.add((
                enf: e,
                featureCode: fCode,
                featureIds: List<String>.unmodifiable(ownerIds),
              ));
            }
            matched = true;
            break;
          }
        }
      }
      if (!matched) {
        for (final feat in featurePool) {
          for (final e in feat.cahierDesCharges.nonFunctionalRequirements) {
            if (_matchesIdOrCodeWithFeaturePrefix(
              e.id,
              e.code,
              feat.code,
              needle,
            )) {
              if (seenEnfIds.add('${feat.id}:${e.id}')) {
                nonFuncReqs.add((
                  enf: e,
                  featureCode: _featureShortCode(feat),
                  featureIds: <String>[feat.id],
                ));
              }
              matched = true;
              break;
            }
          }
          if (matched) break;
        }
      }

      if (!matched) unresolved.add('Exigence : $rawRef');
    }

    // 2. Objets métiers
    final objects =
        <
          ({
            BusinessObjectSpec object,
            List<String> mutualizedFeatureCodes,
            List<String> featureIds,
            List<String> sourceObjectIds,
          })
        >[];
    final seenObjKeys = <String>{};
    for (final rawRef in item.businessObjectIds) {
      final needle = rawRef.trim();
      if (needle.isEmpty) continue;
      final canonical = mutualizationReport?.findCanonicalObject(needle);
      if (canonical != null) {
        if (seenObjKeys.add(canonical.canonicalKey)) {
          objects.add((
            object: canonical.canonicalObject,
            mutualizedFeatureCodes: canonical.featureCodes,
            featureIds: canonical.featureIds,
            sourceObjectIds: canonical.sourceObjectIds,
          ));
        }
        continue;
      }
      final found = effectiveProject.findBusinessObject(needle);
      if (found != null) {
        if (seenObjKeys.add(found.id.toLowerCase())) {
          final ownerIds = _findObjectOwnerFeatureIds(found, featurePool);
          final codes = [
            for (final fid in ownerIds)
              if (_featureShortCode(featureById[fid]) != null)
                _featureShortCode(featureById[fid])!,
          ];
          objects.add((
            object: found,
            mutualizedFeatureCodes: codes,
            featureIds: ownerIds,
            sourceObjectIds: <String>[found.id],
          ));
        }
        continue;
      }
      BusinessObjectSpec? fallback;
      final fallbackFeatureIds = <String>[];
      final fallbackCodes = <String>[];
      final fallbackSourceIds = <String>[];
      for (final feat in featurePool) {
        for (final bo in feat.businessObjects) {
          if (bo.id.toLowerCase() == needle.toLowerCase() ||
              bo.technicalName.toLowerCase() == needle.toLowerCase() ||
              bo.name.toLowerCase() == needle.toLowerCase()) {
            fallback ??= bo;
            if (!fallbackFeatureIds.contains(feat.id)) {
              fallbackFeatureIds.add(feat.id);
              final code = _featureShortCode(feat);
              if (code != null) fallbackCodes.add(code);
            }
            if (!fallbackSourceIds.contains(bo.id)) {
              fallbackSourceIds.add(bo.id);
            }
            break;
          }
        }
      }
      if (fallback != null) {
        if (seenObjKeys.add(fallback.id.toLowerCase())) {
          objects.add((
            object: fallback,
            mutualizedFeatureCodes: fallbackCodes,
            featureIds: fallbackFeatureIds,
            sourceObjectIds: fallbackSourceIds,
          ));
        }
      } else {
        unresolved.add('Objet : $rawRef');
      }
    }

    // 3. Écrans UX
    final screens =
        <({UxScreenSpec screen, String? featureCode, List<String> featureIds})>[];
    final seenScreenIds = <String>{};
    for (final rawRef in item.uxScreenIds) {
      final needle = rawRef.trim().toLowerCase();
      if (needle.isEmpty) continue;
      var matched = false;
      for (final s in effectiveProject.uxSpec.screens) {
        if (_matchesIdOrCode(s.id, s.code, needle) ||
            s.name.trim().toLowerCase() == needle) {
          if (seenScreenIds.add(s.id)) {
            final ownerIds =
                mutualizationReport?.screenFeatureIds[s.id] ??
                _findScreenOwnerFeatureIds(s, featurePool);
            final fCode = ownerIds.isNotEmpty
                ? (mutualizationReport?.featureCodeById[ownerIds.first] ??
                      _featureShortCode(featureById[ownerIds.first]))
                : null;
            screens.add((
              screen: s,
              featureCode: fCode,
              featureIds: List<String>.unmodifiable(ownerIds),
            ));
          }
          matched = true;
          break;
        }
      }
      if (!matched) {
        for (final feat in featurePool) {
          for (final s in feat.uxSpec.screens) {
            if (_matchesIdOrCodeWithFeaturePrefix(
                  s.id,
                  s.code,
                  feat.code,
                  needle,
                ) ||
                s.name.trim().toLowerCase() == needle) {
              if (seenScreenIds.add('${feat.id}:${s.id}')) {
                screens.add((
                  screen: s,
                  featureCode: _featureShortCode(feat),
                  featureIds: <String>[feat.id],
                ));
              }
              matched = true;
              break;
            }
          }
          if (matched) break;
        }
      }
      if (!matched) unresolved.add('Écran UX : $rawRef');
    }

    // 4. Features Gherkin BDD
    final qaFeats =
        <
          ({
            GherkinFeatureSpec feature,
            String? featureCode,
            List<String> featureIds,
          })
        >[];
    final seenQaIds = <String>{};
    for (final rawRef in item.qaFeatureIds) {
      final needle = rawRef.trim().toLowerCase();
      if (needle.isEmpty) continue;
      var matched = false;
      for (final gf in effectiveProject.qaSpec.features) {
        if (_matchesIdOrCode(gf.id, gf.code, needle) ||
            gf.title.trim().toLowerCase() == needle) {
          if (seenQaIds.add(gf.id)) {
            final ownerIds =
                mutualizationReport?.qaFeatureIdsMap[gf.id] ??
                _findQaFeatureOwnerFeatureIds(gf, featurePool);
            final fCode = ownerIds.isNotEmpty
                ? (mutualizationReport?.featureCodeById[ownerIds.first] ??
                      _featureShortCode(featureById[ownerIds.first]))
                : null;
            qaFeats.add((
              feature: gf,
              featureCode: fCode,
              featureIds: List<String>.unmodifiable(ownerIds),
            ));
          }
          matched = true;
          break;
        }
      }
      if (!matched) {
        for (final feat in featurePool) {
          for (final gf in feat.qaSpec.features) {
            if (_matchesIdOrCodeWithFeaturePrefix(
                  gf.id,
                  gf.code,
                  feat.code,
                  needle,
                ) ||
                gf.title.trim().toLowerCase() == needle) {
              if (seenQaIds.add('${feat.id}:${gf.id}')) {
                qaFeats.add((
                  feature: gf,
                  featureCode: _featureShortCode(feat),
                  featureIds: <String>[feat.id],
                ));
              }
              matched = true;
              break;
            }
          }
          if (matched) break;
        }
      }
      if (!matched) unresolved.add('BDD : $rawRef');
    }

    // 5. Suites TDD
    final tdds =
        <
          ({
            TddTestSuiteSpec suite,
            String? featureCode,
            List<String> featureIds,
          })
        >[];
    final seenTddIds = <String>{};
    for (final rawRef in item.tddSuiteIds) {
      final needle = rawRef.trim().toLowerCase();
      if (needle.isEmpty) continue;
      var matched = false;
      for (final suite in effectiveProject.qaSpec.tddSuites) {
        if (_matchesIdOrCode(suite.id, suite.code, needle) ||
            suite.name.trim().toLowerCase() == needle) {
          if (seenTddIds.add(suite.id)) {
            final ownerIds =
                mutualizationReport?.tddSuiteFeatureIds[suite.id] ??
                _findTddSuiteOwnerFeatureIds(suite, featurePool);
            final fCode = ownerIds.isNotEmpty
                ? (mutualizationReport?.featureCodeById[ownerIds.first] ??
                      _featureShortCode(featureById[ownerIds.first]))
                : null;
            tdds.add((
              suite: suite,
              featureCode: fCode,
              featureIds: List<String>.unmodifiable(ownerIds),
            ));
          }
          matched = true;
          break;
        }
      }
      if (!matched) {
        for (final feat in featurePool) {
          for (final suite in feat.qaSpec.tddSuites) {
            if (_matchesIdOrCodeWithFeaturePrefix(
                  suite.id,
                  suite.code,
                  feat.code,
                  needle,
                ) ||
                suite.name.trim().toLowerCase() == needle) {
              if (seenTddIds.add('${feat.id}:${suite.id}')) {
                tdds.add((
                  suite: suite,
                  featureCode: _featureShortCode(feat),
                  featureIds: <String>[feat.id],
                ));
              }
              matched = true;
              break;
            }
          }
          if (matched) break;
        }
      }
      if (!matched) unresolved.add('TDD : $rawRef');
    }

    // 6. Impacts SI (références locales à la FEAT active ou qualifiées projet)
    final impacts =
        <({ImpactFindingSpec finding, SpecFeatureSpec feature})>[];
    final seenImpactIds = <String>{};
    for (final rawRef in item.impactFindingIds) {
      final needle = rawRef.trim().toLowerCase();
      if (needle.isEmpty) continue;
      var matched = false;
      for (final feat in featurePool) {
        final isActive = feat.id == rawProject.activeFeature.id;
        for (final finding in feat.impactAnalysis.findings) {
          final qualifiedId = CostImpactLinks.qualifiedId(feat.id, finding.id);
          final matches =
              _matchesIdOrCode(
                qualifiedId,
                CostImpactLinks.qualifiedCode(feat.code, finding.code),
                needle,
              ) ||
              (isActive && CostImpactLinks.matchesRef(finding, rawRef));
          if (!matches) continue;
          if (seenImpactIds.add(qualifiedId)) {
            impacts.add((finding: finding, feature: feat));
          }
          matched = true;
          break;
        }
        if (matched) break;
      }
      if (!matched) unresolved.add('Impact SI : $rawRef');
    }

    // 7. Déduction des features propriétaires depuis les dépendances liées
    // si item.featureIds est vide (cas fréquent des lots générés par l'IA ou saisis manuellement).
    final features = <SpecFeatureSpec>[];
    final seenFeatIds = <String>{};

    void addFeatureById(String fid) {
      final feat = featureById[fid];
      if (feat != null && seenFeatIds.add(feat.id)) {
        features.add(feat);
      }
    }

    if (explicitFeatures.isNotEmpty) {
      for (final f in explicitFeatures) {
        addFeatureById(f.id);
      }
      // Ajoute également les features mono-propriétaires d'artefacts directement liés
      // (sans élargir un lot spécifique via un objet mutualisé partagé entre N features).
      for (final e in funcReqs) {
        if (e.featureIds.length == 1) addFeatureById(e.featureIds.single);
      }
      for (final e in screens) {
        if (e.featureIds.length == 1) addFeatureById(e.featureIds.single);
      }
      for (final e in qaFeats) {
        if (e.featureIds.length == 1) addFeatureById(e.featureIds.single);
      }
      for (final e in tdds) {
        if (e.featureIds.length == 1) addFeatureById(e.featureIds.single);
      }
      for (final e in impacts) {
        addFeatureById(e.feature.id);
      }
    } else {
      final inferredIds = <String>{
        for (final e in funcReqs) ...e.featureIds,
        for (final e in nonFuncReqs) ...e.featureIds,
        for (final e in objects) ...e.featureIds,
        for (final e in screens) ...e.featureIds,
        for (final e in qaFeats) ...e.featureIds,
        for (final e in tdds) ...e.featureIds,
        for (final e in impacts) e.feature.id,
      };
      if (inferredIds.isNotEmpty) {
        for (final f in featurePool) {
          if (inferredIds.contains(f.id)) addFeatureById(f.id);
        }
      } else if (item.moduleId.trim().isNotEmpty || module != null) {
        final modNeedle = item.moduleId.trim().toLowerCase();
        final modNameNeedle = module?.name.trim().toLowerCase() ?? '';
        for (final f in featurePool) {
          final hasModule = f.cahierDesCharges.modules.any(
            (m) =>
                (modNeedle.isNotEmpty &&
                    (m.id.toLowerCase() == modNeedle ||
                        m.name.toLowerCase() == modNeedle)) ||
                (modNameNeedle.isNotEmpty &&
                    m.name.trim().toLowerCase() == modNameNeedle),
          );
          if (hasModule) addFeatureById(f.id);
        }
      }
    }

    return _ResolvedWbsTraceability(
      module: module,
      features: features,
      functionalRequirements: funcReqs,
      nonFunctionalRequirements: nonFuncReqs,
      businessObjects: objects,
      uxScreens: screens,
      qaFeatures: qaFeats,
      tddSuites: tdds,
      impactFindings: impacts,
      unresolvedRefs: unresolved,
    );
  }

  static String? _featureShortCode(SpecFeatureSpec? feat) {
    if (feat == null) return null;
    final code = feat.code.trim();
    return code.isNotEmpty ? code : null;
  }

  static bool _matchesIdOrCode(String id, String code, String needle) =>
      id.trim().toLowerCase() == needle ||
      (code.trim().isNotEmpty && code.trim().toLowerCase() == needle);

  static bool _matchesIdOrCodeWithFeaturePrefix(
    String id,
    String code,
    String featureCode,
    String needle,
  ) {
    if (_matchesIdOrCode(id, code, needle)) return true;
    final normFeat = featureCode.trim().toLowerCase();
    if (normFeat.isEmpty) return false;
    final normCode = code.trim().toLowerCase();
    if (normCode.isNotEmpty && '$normFeat:$normCode' == needle) return true;
    final normId = id.trim().toLowerCase();
    if (normId.isNotEmpty && '$normFeat:$normId' == needle) return true;
    return false;
  }

  static List<String> _findFuncReqOwnerFeatureIds(
    FunctionalRequirement target,
    List<SpecFeatureSpec> features,
  ) {
    final ids = <String>[];
    for (final feat in features) {
      for (final r in feat.cahierDesCharges.functionalRequirements) {
        if (r.id.toLowerCase() == target.id.toLowerCase() ||
            (r.code.trim().isNotEmpty &&
                (r.code.trim().toLowerCase() ==
                        target.code.trim().toLowerCase() ||
                    _stripFeaturePrefix(target.code, feat) ==
                        r.code.trim().toLowerCase()))) {
          ids.add(feat.id);
          break;
        }
      }
    }
    return ids;
  }

  static List<String> _findEnfOwnerFeatureIds(
    NonFunctionalRequirement target,
    List<SpecFeatureSpec> features,
  ) {
    final ids = <String>[];
    for (final feat in features) {
      for (final e in feat.cahierDesCharges.nonFunctionalRequirements) {
        if (e.id.toLowerCase() == target.id.toLowerCase() ||
            (e.code.trim().isNotEmpty &&
                e.code.trim().toLowerCase() ==
                    target.code.trim().toLowerCase()) ||
            (e.category == target.category &&
                e.title.trim().toLowerCase() ==
                    target.title.trim().toLowerCase())) {
          ids.add(feat.id);
          break;
        }
      }
    }
    return ids;
  }

  static List<String> _findObjectOwnerFeatureIds(
    BusinessObjectSpec target,
    List<SpecFeatureSpec> features,
  ) {
    final ids = <String>[];
    for (final feat in features) {
      for (final bo in feat.businessObjects) {
        if (_objectsMatch(bo, target)) {
          ids.add(feat.id);
          break;
        }
      }
    }
    return ids;
  }

  static List<String> _findScreenOwnerFeatureIds(
    UxScreenSpec target,
    List<SpecFeatureSpec> features,
  ) {
    final ids = <String>[];
    for (final feat in features) {
      for (final s in feat.uxSpec.screens) {
        if (s.id.toLowerCase() == target.id.toLowerCase() ||
            (s.code.trim().isNotEmpty &&
                _stripFeaturePrefix(target.code, feat) ==
                    s.code.trim().toLowerCase()) ||
            s.name.trim().toLowerCase() == target.name.trim().toLowerCase()) {
          ids.add(feat.id);
          break;
        }
      }
    }
    return ids;
  }

  static List<String> _findQaFeatureOwnerFeatureIds(
    GherkinFeatureSpec target,
    List<SpecFeatureSpec> features,
  ) {
    final ids = <String>[];
    for (final feat in features) {
      for (final gf in feat.qaSpec.features) {
        if (gf.id.toLowerCase() == target.id.toLowerCase() ||
            (gf.code.trim().isNotEmpty &&
                _stripFeaturePrefix(target.code, feat) ==
                    gf.code.trim().toLowerCase()) ||
            gf.title.trim().toLowerCase() == target.title.trim().toLowerCase()) {
          ids.add(feat.id);
          break;
        }
      }
    }
    return ids;
  }

  static List<String> _findTddSuiteOwnerFeatureIds(
    TddTestSuiteSpec target,
    List<SpecFeatureSpec> features,
  ) {
    final ids = <String>[];
    for (final feat in features) {
      for (final suite in feat.qaSpec.tddSuites) {
        if (suite.id.toLowerCase() == target.id.toLowerCase() ||
            (suite.code.trim().isNotEmpty &&
                _stripFeaturePrefix(target.code, feat) ==
                    suite.code.trim().toLowerCase()) ||
            suite.name.trim().toLowerCase() ==
                target.name.trim().toLowerCase()) {
          ids.add(feat.id);
          break;
        }
      }
    }
    return ids;
  }

  static String _stripFeaturePrefix(String raw, SpecFeatureSpec feat) {
    final norm = raw.trim().toLowerCase();
    final fCode = feat.code.trim().toLowerCase();
    if (fCode.isNotEmpty && norm.startsWith('$fCode:')) {
      return norm.substring(fCode.length + 1).trim();
    }
    return norm;
  }

  static bool _objectsMatch(BusinessObjectSpec a, BusinessObjectSpec b) {
    if (a.id.trim().toLowerCase() == b.id.trim().toLowerCase()) return true;
    final techA = a.technicalName.trim().toLowerCase();
    final techB = b.technicalName.trim().toLowerCase();
    if (techA.isNotEmpty && techA == techB) return true;
    final nameA = a.name.trim().toLowerCase();
    final nameB = b.name.trim().toLowerCase();
    return nameA.isNotEmpty && nameA == nameB;
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.colors,
    required this.child,
    super.key,
  });

  final IconData icon;
  final String title;
  final ColorScheme colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.colors,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String sub;
  final ColorScheme colors;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: highlight
            ? colors.primaryContainer.withValues(alpha: 0.6)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlight ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: highlight ? colors.primary : colors.onSurface,
            ),
          ),
          Text(
            sub,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FormulaLine extends StatelessWidget {
  const _FormulaLine({
    required this.label,
    required this.formula,
    required this.colors,
  });

  final String label;
  final String formula;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            formula,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _ArtifactGroup extends StatelessWidget {
  const _ArtifactGroup({
    required this.title,
    required this.icon,
    required this.colors,
    required this.children,
  });

  final String title;
  final IconData icon;
  final ColorScheme colors;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: colors.secondary),
              const SizedBox(width: 6),
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}

class _ArtifactRow extends StatelessWidget {
  const _ArtifactRow({
    required this.code,
    required this.title,
    required this.badge,
    required this.detail,
    required this.colors,
    this.featureBadge,
  });

  final String code;
  final String title;
  final String badge;
  final String detail;
  final String? featureBadge;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Pill(
                label: code,
                bg: colors.primaryContainer.withValues(alpha: 0.7),
                fg: colors.onPrimaryContainer,
                bold: true,
              ),
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              _Pill(
                label: badge,
                bg: colors.surfaceContainerHighest,
                fg: colors.onSurfaceVariant,
              ),
              if (featureBadge != null && featureBadge!.isNotEmpty)
                _Pill(
                  label: featureBadge!,
                  bg: colors.secondaryContainer.withValues(alpha: 0.75),
                  fg: colors.onSecondaryContainer,
                ),
            ],
          ),
          if (detail.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: colors.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Niveau de complexité calculé pour un axe d'atelier ou globalement sur un lot WBS.
enum WbsComplexityLevel {
  /// Aucun artefact pertinent sur cet axe pour le périmètre analysé.
  none('Non renseigné', 0),

  /// Complexité faible.
  low('Faible', 1),

  /// Complexité modérée.
  moderate('Modérée', 2),

  /// Complexité élevée.
  high('Élevée', 3),

  /// Complexité très élevée.
  veryHigh('Très élevée', 4);

  /// Construit un niveau de complexité WBS.
  const WbsComplexityLevel(this.label, this.weight);

  /// Libellé français affiché sur le badge.
  final String label;

  /// Poids numérique utilisé pour calculer la synthèse globale.
  final int weight;
}

/// Données d'affichage d'une carte d'axe de complexité dans [CostWbsDetailDialog].
class WbsComplexityAxisCardData {
  /// Construit une carte d'axe de complexité.
  const WbsComplexityAxisCardData({
    required this.icon,
    required this.title,
    required this.headline,
    required this.detail,
    required this.level,
  });

  /// Icône représentative de l'axe.
  final IconData icon;

  /// Titre de l'axe (ex. `Event Storming`, `Règles de gestion (RG)`).
  final String title;

  /// Indicateur principal affiché en gras.
  final String headline;

  /// Détail secondaire explicatif.
  final String detail;

  /// Niveau de difficulté évalué pour cet axe.
  final WbsComplexityLevel level;
}

/// Origine de rattachement d'un constat d'impact SI à un lot WBS.
enum WbsSiImpactMatchScope {
  /// Constat relié directement aux dépendances du lot WBS (exigences, objets métiers, agrégats ou systèmes externes).
  directDependency,

  /// Constat issu du périmètre complet de la ou des FEAT (lot transverse ou sans lien granulaire).
  featureScope,

  /// Constat SI de niveau FEAT (domaine, applicatif, capacité) déclaré sans lien d'exigence granulaire.
  featureInherited,
}

/// Constat d'impact SI rattaché à un lot WBS avec sa FEAT source et son mode de correspondance.
@immutable
class WbsSiImpactEntry {
  /// Crée une entrée immuable d'impact SI pour un lot WBS.
  const WbsSiImpactEntry({
    required this.finding,
    required this.featureId,
    required this.featureCode,
    required this.matchScope,
  });

  /// Constat d'impact issu de l'étape 5 (`Recherche d'impact`).
  final ImpactFindingSpec finding;

  /// Identifiant technique de la feature source.
  final String featureId;

  /// Code lisible de la feature source (ex. `FEAT-02`).
  final String featureCode;

  /// Mode de rattachement au lot WBS.
  final WbsSiImpactMatchScope matchScope;
}

/// Actif SI consolidé (domaine applicatif, applicatif, capacité ou objet métier)
/// impacté par un lot WBS.
@immutable
class WbsSiImpactedAsset {
  /// Crée une synthèse immuable d'actif SI impacté par le lot WBS.
  WbsSiImpactedAsset({
    required this.assetKey,
    required this.targetKind,
    required this.targetId,
    required this.targetCode,
    required this.targetName,
    required this.targetDomainName,
    required List<WbsSiImpactEntry> entries,
  }) : entries = List<WbsSiImpactEntry>.unmodifiable(entries);

  /// Clé canonique unique de cet actif SI.
  final String assetKey;

  /// Catégorie d'actif SI (`domain`, `service`, `capability`, `businessObject`).
  final ImpactTargetKind targetKind;

  /// Identifiant technique éventuel dans le catalogue Design ou le workspace.
  final String targetId;

  /// Code technique éventuel de l'actif SI.
  final String targetCode;

  /// Nom affiché de l'actif SI.
  final String targetName;

  /// Nom du domaine applicatif parent éventuel.
  final String targetDomainName;

  /// Constats d'impact consolidés pour cet actif dans le périmètre du lot WBS.
  final List<WbsSiImpactEntry> entries;

  /// Niveau d'impact maximal observé pour cet actif.
  ImpactLevel get maxImpactLevel {
    var best = ImpactLevel.low;
    for (final entry in entries) {
      if (_siImpactLevelWeight(entry.finding.impactLevel) >
          _siImpactLevelWeight(best)) {
        best = entry.finding.impactLevel;
      }
    }
    return best;
  }

  /// Vrai si au moins un constat est validé (`accepted`).
  bool get hasAccepted =>
      entries.any((e) => e.finding.status == ImpactDecisionStatus.accepted);

  /// Vrai si cet actif est directement rattaché au lot (ou au périmètre complet du lot).
  bool get isDirectlyLinked => entries.any(
    (e) => e.matchScope != WbsSiImpactMatchScope.featureInherited,
  );

  /// Actions recommandées distinctes sur cet actif.
  Set<ImpactActionType> get actionTypes => <ImpactActionType>{
    for (final entry in entries) entry.finding.actionType,
  };

  /// Codes distincts des features contribuant à cet impact.
  List<String> get featureCodes {
    final seen = <String>{};
    final result = <String>[];
    for (final entry in entries) {
      final code = entry.featureCode.trim();
      if (code.isNotEmpty && seen.add(code)) {
        result.add(code);
      }
    }
    return result;
  }

  /// Première évolution recommandée renseignée parmi les constats.
  String get primaryProposedChanges {
    for (final entry in entries) {
      final text = entry.finding.proposedChanges.trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  /// Première justification métier/technique renseignée parmi les constats.
  String get primaryRationale {
    for (final entry in entries) {
      final text = entry.finding.rationale.trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }
}

/// Système externe / connecteur SI issu de l'Event Storming du périmètre WBS.
@immutable
class WbsExternalSystemImpact {
  /// Crée une référence immuable de système externe impacté.
  WbsExternalSystemImpact({
    required this.id,
    required this.name,
    required List<String> featureCodes,
  }) : featureCodes = List<String>.unmodifiable(featureCodes);

  /// Identifiant catalogue Event Storming éventuel (ex. `EXT-01`).
  final String id;

  /// Nom lisible du système externe (casse d'origine conservée).
  final String name;

  /// Codes des features utilisant ce système externe sur le périmètre du lot.
  final List<String> featureCodes;
}

/// Similitude d'architecture reliée au périmètre d'un lot WBS.
@immutable
class WbsSiSimilarityEntry {
  /// Crée une entrée immuable de similitude d'architecture.
  const WbsSiSimilarityEntry({
    required this.similarity,
    required this.featureCode,
  });

  /// Similitude d'architecture détectée ou validée.
  final ArchitectureSimilaritySpec similarity;

  /// Code de la feature source.
  final String featureCode;
}

/// Risque ou point de vigilance SI rattaché au périmètre d'un lot WBS.
@immutable
class WbsSiRiskEntry {
  /// Crée une entrée immuable de risque SI.
  const WbsSiRiskEntry({required this.risk, required this.featureCode});

  /// Libellé du risque ou point de vigilance.
  final String risk;

  /// Code de la feature source.
  final String featureCode;
}

/// Synthèse consolidée de l'**Impact sur le SI** pour un lot WBS donné.
@immutable
class WbsSiImpactSummary {
  /// Crée une synthèse immuable d'impact SI pour un lot WBS.
  WbsSiImpactSummary({
    required this.scopeLabel,
    required this.isDependencyScoped,
    required List<WbsSiImpactedAsset> assets,
    required List<WbsExternalSystemImpact> externalSystems,
    required List<WbsSiSimilarityEntry> similarities,
    required List<WbsSiRiskEntry> risks,
  }) : assets = List<WbsSiImpactedAsset>.unmodifiable(assets),
       externalSystems = List<WbsExternalSystemImpact>.unmodifiable(
         externalSystems,
       ),
       similarities = List<WbsSiSimilarityEntry>.unmodifiable(similarities),
       risks = List<WbsSiRiskEntry>.unmodifiable(risks);

  /// Libellé du périmètre retenu pour la consolidation SI.
  final String scopeLabel;

  /// Vrai lorsque le calcul est filtré sur les dépendances du lot WBS.
  final bool isDependencyScoped;

  /// Actifs SI distincts (domaines, applicatifs, capacités, objets métiers) impactés.
  final List<WbsSiImpactedAsset> assets;

  /// Systèmes externes et connecteurs recensés dans l'Event Storming du lot.
  final List<WbsExternalSystemImpact> externalSystems;

  /// Similitudes d'architecture pertinentes pour ce lot.
  final List<WbsSiSimilarityEntry> similarities;

  /// Risques et points de vigilance d'architecture associés.
  final List<WbsSiRiskEntry> risks;

  /// Vrai lorsqu'aucun impact SI, système externe, similitude ni risque n'est recensé.
  bool get isEmpty =>
      assets.isEmpty &&
      externalSystems.isEmpty &&
      similarities.isEmpty &&
      risks.isEmpty;

  /// Nombre total de constats d'impact actifs consolidés.
  int get totalFindingsCount =>
      assets.fold<int>(0, (sum, asset) => sum + asset.entries.length);

  /// Nombre d'actifs SI reliés directement aux dépendances ou au périmètre complet du lot.
  int get directAssetCount => assets.where((a) => a.isDirectlyLinked).length;

  /// Nombre d'actifs SI hérités de la FEAT sans lien EXF granulaire.
  int get inheritedAssetCount =>
      assets.where((a) => !a.isDirectlyLinked).length;

  /// Nombre de constats validés (`accepted`).
  int get acceptedFindingsCount => assets.fold<int>(
    0,
    (sum, asset) =>
        sum +
        asset.entries
            .where((e) => e.finding.status == ImpactDecisionStatus.accepted)
            .length,
  );

  /// Nombre de constats proposés (`proposed`).
  int get proposedFindingsCount => assets.fold<int>(
    0,
    (sum, asset) =>
        sum +
        asset.entries
            .where((e) => e.finding.status == ImpactDecisionStatus.proposed)
            .length,
  );

  /// Nombre d'actifs SI présentant un impact de niveau Fort.
  int get highImpactAssetCount =>
      assets.where((a) => a.maxImpactLevel == ImpactLevel.high).length;

  /// Niveau global d'impact SI (null s'il n'y a aucune donnée d'impact SI).
  ImpactLevel? get maxImpactLevel {
    if (assets.isEmpty) {
      if (externalSystems.isNotEmpty) return ImpactLevel.medium;
      if (risks.isNotEmpty || similarities.isNotEmpty) return ImpactLevel.low;
      return null;
    }
    var best = ImpactLevel.low;
    for (final asset in assets) {
      if (_siImpactLevelWeight(asset.maxImpactLevel) >
          _siImpactLevelWeight(best)) {
        best = asset.maxImpactLevel;
      }
    }
    return best;
  }

  /// Compte les actifs SI distincts impactés pour une catégorie [kind] donnée.
  int countAssetsByKind(ImpactTargetKind kind) =>
      assets.where((a) => a.targetKind == kind).length;
}

int _siImpactLevelWeight(ImpactLevel level) => switch (level) {
  ImpactLevel.high => 3,
  ImpactLevel.medium => 2,
  ImpactLevel.low => 1,
};

int _siKindSortWeight(ImpactTargetKind kind) => switch (kind) {
  ImpactTargetKind.domain => 0,
  ImpactTargetKind.service => 1,
  ImpactTargetKind.capability => 2,
  ImpactTargetKind.businessObject => 3,
};

/// Synthèse complète et filtrée des artefacts métier, UX, QA et SI rattachés
/// au périmètre d'un lot WBS, prête à alimenter un dossier de travail ou une
/// synthèse IA ([WbsWorkDossierContext.resolve]).
@immutable
class WbsWorkDossierContext {
  /// Construit un contexte résolu de dossier de travail WBS.
  const WbsWorkDossierContext({
    required this.item,
    required this.costSpec,
    required this.axes,
    required this.module,
    required this.features,
    required this.functionalRequirements,
    required this.nonFunctionalRequirements,
    required this.eventStormFlows,
    required this.businessRules,
    required this.exampleStories,
    required this.businessObjects,
    required this.uxScreens,
    required this.uxJourneys,
    required this.uxDocuments,
    required this.bddFeatures,
    required this.tddSuites,
    required this.unresolvedRefs,
  });

  /// Lot WBS analysé.
  final CostWbsItemSpec item;

  /// Spécification FinOps active.
  final CostForgeSpec costSpec;

  /// Axes de complexité et synthèse d'impact SI calculés sur le lot.
  final WbsComplexityAxes axes;

  /// Module fonctionnel éventuel rattaché au lot.
  final SpecModule? module;

  /// Features concernées par le lot.
  final List<SpecFeatureSpec> features;

  /// Exigences fonctionnelles résolues sur le périmètre du lot.
  final List<({FunctionalRequirement req, String? featureCode})>
  functionalRequirements;

  /// Exigences non fonctionnelles résolues sur le périmètre du lot.
  final List<({NonFunctionalRequirement enf, String? featureCode})>
  nonFunctionalRequirements;

  /// Flux Event Storming (document + étapes filtrées) du lot.
  final List<
    ({EventStormDocument doc, List<EventStormStep> steps, String featureCode})
  >
  eventStormFlows;

  /// Règles de gestion filtrées du lot.
  final List<({BusinessRuleSpec rule, String featureCode})> businessRules;

  /// Stories Example Mapping filtrées (règles et questions ouvertes) du lot.
  final List<
    ({
      ExampleMapStory story,
      List<ExampleMapRule> rules,
      List<ExampleMapQuestion> openQuestions,
      String featureCode,
    })
  >
  exampleStories;

  /// Objets métiers distincts du lot avec leurs features de mutualisation.
  final List<({BusinessObjectSpec object, List<String> mutualizedFeatureCodes})>
  businessObjects;

  /// Écrans UX filtrés du lot.
  final List<({UxScreenSpec screen, String featureCode})> uxScreens;

  /// Parcours UX filtrés du lot.
  final List<({UxJourneySpec journey, String featureCode})> uxJourneys;

  /// Documents A4 UX filtrés du lot.
  final List<({UxDocumentSpec document, String featureCode})> uxDocuments;

  /// Features et scénarios Gherkin BDD filtrés du lot.
  final List<
    ({
      GherkinFeatureSpec feature,
      List<GherkinScenarioSpec> scenarios,
      String featureCode,
    })
  >
  bddFeatures;

  /// Suites et cas de test TDD filtrés du lot.
  final List<
    ({TddTestSuiteSpec suite, List<TddTestCaseSpec> cases, String featureCode})
  >
  tddSuites;

  /// Références éventuellement non résolues.
  final List<String> unresolvedRefs;

  /// Résout l'ensemble du contexte de travail filtré pour [item].
  static WbsWorkDossierContext resolve({
    required CostWbsItemSpec item,
    required CostForgeSpec costSpec,
    required SpecForgeProject effectiveProject,
    required SpecForgeProject rawProject,
    required bool isWholeProject,
    CostMutualizationReport? mutualizationReport,
  }) {
    final resolved = _ResolvedWbsTraceability.resolve(
      item: item,
      effectiveProject: effectiveProject,
      rawProject: rawProject,
      mutualizationReport: mutualizationReport,
    );
    return WbsComplexityAxes._computeWithContext(
      item: item,
      costSpec: costSpec,
      resolved: resolved,
      rawProject: rawProject,
      isWholeProject: isWholeProject,
      mutualizationReport: mutualizationReport,
    );
  }
}

/// Synthèse des 8 axes de complexité d'un lot WBS calculée en priorité à partir
/// de son graphe de dépendances liées (`requirementIds`, `businessObjectIds`,
/// `uxScreenIds`, `qaFeatureIds`, `tddSuiteIds`) et des features propriétaires.
class WbsComplexityAxes {
  /// Construit une synthèse d'axes de complexité WBS.
  const WbsComplexityAxes({
    required this.scopeLabel,
    required this.isDependencyScoped,
    required this.overallLevel,
    required this.cards,
    required this.esDocs,
    required this.esSteps,
    required this.rgCount,
    required this.emStories,
    required this.emExamples,
    required this.emLevel,
    required this.objectCount,
    required this.uxScreenCount,
    required this.bddFeatures,
    required this.bddScenarios,
    required this.tddSuites,
    required this.tddCases,
    required this.impactFindings,
    required this.enfCount,
    required this.externalSystemCount,
    required this.siImpact,
  });

  /// Libellé lisible du périmètre retenu pour le calcul.
  final String scopeLabel;

  /// Vrai lorsque le calcul est filtré sur le graphe de dépendances du lot WBS.
  final bool isDependencyScoped;

  /// Niveau global agrégé sur les axes renseignés.
  final WbsComplexityLevel overallLevel;

  /// Les 8 cartes d'axes affichées dans la boîte de dialogue de détail WBS.
  final List<WbsComplexityAxisCardData> cards;

  /// Nombre de contextes Event Storming concernés.
  final int esDocs;

  /// Nombre d'étapes Event Storming concernées.
  final int esSteps;

  /// Nombre de règles de gestion (RG) concernées.
  final int rgCount;

  /// Nombre de stories Example Mapping concernées.
  final int emStories;

  /// Nombre d'exemples Example Mapping concernés.
  final int emExamples;

  /// Niveau de difficulté de l'axe Example Mapping.
  final WbsComplexityLevel emLevel;

  /// Nombre d'objets métiers distincts concernés.
  final int objectCount;

  /// Nombre d'écrans UX concernés.
  final int uxScreenCount;

  /// Nombre de features Gherkin BDD concernées.
  final int bddFeatures;

  /// Nombre de scénarios Gherkin BDD concernés.
  final int bddScenarios;

  /// Nombre de suites TDD concernées.
  final int tddSuites;

  /// Nombre de cas de test TDD concernés.
  final int tddCases;

  /// Nombre de constats d'analyse d'impact (non rejetés) concernés.
  final int impactFindings;

  /// Nombre d'exigences non fonctionnelles (ENF) concernées.
  final int enfCount;

  /// Nombre de systèmes externes distincts concernés.
  final int externalSystemCount;

  /// Synthèse consolidée de l'impact sur le SI pour ce lot WBS.
  final WbsSiImpactSummary siImpact;

  /// Calcule directement les 8 axes de complexité pour un lot [item] donné.
  static WbsComplexityAxes computeForItem({
    required CostWbsItemSpec item,
    required SpecForgeProject effectiveProject,
    required SpecForgeProject rawProject,
    required bool isWholeProject,
    CostMutualizationReport? mutualizationReport,
  }) {
    final resolved = _ResolvedWbsTraceability.resolve(
      item: item,
      effectiveProject: effectiveProject,
      rawProject: rawProject,
      mutualizationReport: mutualizationReport,
    );
    return _compute(
      resolved: resolved,
      rawProject: rawProject,
      isWholeProject: isWholeProject,
      mutualizationReport: mutualizationReport,
    );
  }

  static WbsComplexityAxes _compute({
    required _ResolvedWbsTraceability resolved,
    required SpecForgeProject rawProject,
    required bool isWholeProject,
    CostMutualizationReport? mutualizationReport,
  }) => _computeWithContext(
    item: CostWbsItemSpec(id: '_tmp', title: '_tmp'),
    costSpec: CostForgeSpec.empty,
    resolved: resolved,
    rawProject: rawProject,
    isWholeProject: isWholeProject,
    mutualizationReport: mutualizationReport,
  ).axes;

  static WbsWorkDossierContext _computeWithContext({
    required CostWbsItemSpec item,
    required CostForgeSpec costSpec,
    required _ResolvedWbsTraceability resolved,
    required SpecForgeProject rawProject,
    required bool isWholeProject,
    CostMutualizationReport? mutualizationReport,
  }) {
    final List<SpecFeatureSpec> scopeFeatures;
    final String featureScopeLabel;
    if (resolved.features.isNotEmpty) {
      scopeFeatures = resolved.features;
      featureScopeLabel = scopeFeatures.length == 1
          ? (scopeFeatures.single.code.trim().isNotEmpty
                ? scopeFeatures.single.code.trim()
                : scopeFeatures.single.name)
          : '${scopeFeatures.length} FEAT (${scopeFeatures.take(3).map((f) => f.code.trim().isNotEmpty ? f.code.trim() : f.name).join(', ')}${scopeFeatures.length > 3 ? '…' : ''})';
    } else if (isWholeProject && rawProject.totalFeatureCount > 1) {
      scopeFeatures = [
        for (final (_, f) in CostProjectAggregator.scopedFeatures(rawProject)) f,
      ];
      featureScopeLabel = 'Tout le projet (${scopeFeatures.length} FEAT)';
    } else {
      scopeFeatures = <SpecFeatureSpec>[rawProject.activeFeature];
      featureScopeLabel = rawProject.hasSingleDefaultFeature
          ? rawProject.name
          : (rawProject.activeFeature.code.trim().isNotEmpty
                ? rawProject.activeFeature.code.trim()
                : rawProject.activeFeature.name);
    }

    final useDependencyGraph = resolved.hasLinkedArtifacts;
    var anyFeatureUsedDependencyFilter = false;

    // Accumulateurs sur les 8 axes
    var esDocs = 0;
    var esSteps = 0;
    var esEvents = 0;
    var esPolicies = 0;
    var esHotspots = 0;
    var esOpenHotspots = 0;
    var esBlockerHotspots = 0;
    final externalSystems = <String>{};

    final rgIds = <String>{};
    final rgs = <BusinessRuleSpec>[];

    var emStories = 0;
    var emRules = 0;
    var emExamples = 0;
    var emNominal = 0;
    var emBoundary = 0;
    var emError = 0;
    var emTransition = 0;
    var emPermission = 0;
    var emOpenQuestions = 0;

    final uniqueObjs = <String, BusinessObjectSpec>{};

    var uxJourneys = 0;
    var uxRoutes = 0;
    var uxScreens = 0;
    var uxDocs = 0;
    var uxActions = 0;

    var bddFeatures = 0;
    var bddScenarios = 0;
    var bddFixtures = 0;

    var tddSuites = 0;
    var tddCases = 0;
    var tddFormulaOrStateSuites = 0;

    var impactFindings = 0;
    var enfCount = 0;
    var enfCriticalCount = 0;

    final siEntries = <WbsSiImpactEntry>[];
    final siEntryKeys = <String>{};
    final siExternalByNorm =
        <String, ({String id, String name, Set<String> featureCodes})>{};
    final siSimilarities = <WbsSiSimilarityEntry>[];
    final siSimilarityKeys = <String>{};
    final siRisks = <WbsSiRiskEntry>[];
    final siRiskKeys = <String>{};

    final workEsFlows =
        <
          ({
            EventStormDocument doc,
            List<EventStormStep> steps,
            String featureCode,
          })
        >[];
    final workRules = <({BusinessRuleSpec rule, String featureCode})>[];
    final workExampleStories =
        <
          ({
            ExampleMapStory story,
            List<ExampleMapRule> rules,
            List<ExampleMapQuestion> openQuestions,
            String featureCode,
          })
        >[];
    final workUxScreens = <({UxScreenSpec screen, String featureCode})>[];
    final workUxScreenKeys = <String>{};
    final workUxJourneys = <({UxJourneySpec journey, String featureCode})>[];
    final workUxJourneyKeys = <String>{};
    final workUxDocuments = <({UxDocumentSpec document, String featureCode})>[];
    final workUxDocKeys = <String>{};
    final workBddFeatures =
        <
          ({
            GherkinFeatureSpec feature,
            List<GherkinScenarioSpec> scenarios,
            String featureCode,
          })
        >[];
    final workTddSuites =
        <
          ({
            TddTestSuiteSpec suite,
            List<TddTestCaseSpec> cases,
            String featureCode,
          })
        >[];
    final workFuncReqs =
        <({FunctionalRequirement req, String? featureCode})>[];
    final workFuncReqKeys = <String>{};
    final workEnfs = <({NonFunctionalRequirement enf, String? featureCode})>[];
    final workEnfKeys = <String>{};

    for (final entry in resolved.functionalRequirements) {
      final key = '${entry.featureCode ?? ''}:${entry.req.id}';
      if (workFuncReqKeys.add(key)) {
        workFuncReqs.add((req: entry.req, featureCode: entry.featureCode));
      }
    }
    for (final entry in resolved.nonFunctionalRequirements) {
      final key = '${entry.featureCode ?? ''}:${entry.enf.id}';
      if (workEnfKeys.add(key)) {
        workEnfs.add((enf: entry.enf, featureCode: entry.featureCode));
      }
    }

    String featureLabelCode(SpecFeatureSpec f) =>
        f.code.trim().isNotEmpty ? f.code.trim() : f.name.trim();

    void registerSiEntry({
      required SpecFeatureSpec feature,
      required ImpactFindingSpec finding,
      required WbsSiImpactMatchScope matchScope,
    }) {
      if (finding.status == ImpactDecisionStatus.rejected) return;
      if (!siEntryKeys.add('${feature.id}::${finding.id}')) return;
      siEntries.add(
        WbsSiImpactEntry(
          finding: finding,
          featureId: feature.id,
          featureCode: featureLabelCode(feature),
          matchScope: matchScope,
        ),
      );
    }

    void registerExternalSystem({
      required String id,
      required String name,
      required String featureCode,
    }) {
      final cleanName = name.trim();
      if (cleanName.isEmpty) return;
      final norm = cleanName.toLowerCase();
      final existing = siExternalByNorm[norm];
      if (existing == null) {
        siExternalByNorm[norm] = (
          id: id.trim(),
          name: cleanName,
          featureCodes: <String>{if (featureCode.isNotEmpty) featureCode},
        );
      } else {
        if (featureCode.isNotEmpty) existing.featureCodes.add(featureCode);
      }
    }

    void registerSimilarity({
      required SpecFeatureSpec feature,
      required ArchitectureSimilaritySpec similarity,
    }) {
      if (similarity.status == ImpactDecisionStatus.rejected) return;
      if (!siSimilarityKeys.add('${feature.id}::${similarity.id}')) return;
      siSimilarities.add(
        WbsSiSimilarityEntry(
          similarity: similarity,
          featureCode: featureLabelCode(feature),
        ),
      );
    }

    void registerRisk({
      required SpecFeatureSpec feature,
      required String risk,
    }) {
      final clean = risk.trim();
      if (clean.isEmpty) return;
      if (!siRiskKeys.add(clean.toLowerCase())) return;
      siRisks.add(
        WbsSiRiskEntry(risk: clean, featureCode: featureLabelCode(feature)),
      );
    }

    void accumulateWholeFeature(SpecFeatureSpec f) {
      final fCode = featureLabelCode(f);
      final es = f.eventStorming;
      esDocs += es.documents.length;
      esSteps += es.totalStepCount;
      esEvents += es.totalEventCount;
      esPolicies += es.totalPolicyCount;
      esHotspots += es.totalHotspotCount;
      esOpenHotspots += es.openHotspotCount;
      for (final doc in es.documents) {
        if (doc.flow.isNotEmpty) {
          workEsFlows.add((doc: doc, steps: doc.flow, featureCode: fCode));
        }
        for (final ext in doc.catalog.externalSystems) {
          if (ext.name.trim().isNotEmpty) {
            externalSystems.add(ext.name.trim().toLowerCase());
            registerExternalSystem(
              id: ext.id,
              name: ext.name,
              featureCode: fCode,
            );
          }
        }
        for (final h in doc.allHotspots) {
          if (h.hotspot.severity == EventStormHotspotSeverity.blocker &&
              h.hotspot.isOpen) {
            esBlockerHotspots++;
          }
        }
      }

      for (final r in f.businessRules) {
        if (rgIds.add('${f.id}:${r.id}')) {
          rgs.add(r);
          workRules.add((rule: r, featureCode: fCode));
        }
      }

      for (final story in f.exampleMappings) {
        emStories++;
        emRules += story.rules.length;
        emOpenQuestions += story.openQuestionCount;
        workExampleStories.add((
          story: story,
          rules: story.rules,
          openQuestions: [
            for (final q in story.questions)
              if (!q.resolved) q,
          ],
          featureCode: fCode,
        ));
        for (final rule in story.rules) {
          for (final ex in rule.examples) {
            emExamples++;
            switch (ex.kind) {
              case ExampleMapExampleKind.nominal:
                emNominal++;
              case ExampleMapExampleKind.boundary:
                emBoundary++;
              case ExampleMapExampleKind.error:
                emError++;
              case ExampleMapExampleKind.stateTransition:
                emTransition++;
              case ExampleMapExampleKind.permission:
                emPermission++;
            }
          }
        }
      }

      for (final bo in f.businessObjects) {
        final key = _canonicalObjKey(bo);
        uniqueObjs.putIfAbsent(key, () => bo);
      }

      uxJourneys += f.uxSpec.journeys.length;
      uxRoutes += f.uxSpec.navigation.routes.length;
      uxScreens += f.uxSpec.screens.length;
      uxDocs += f.uxSpec.documents.length;
      for (final j in f.uxSpec.journeys) {
        if (workUxJourneyKeys.add('${f.id}:${j.id}')) {
          workUxJourneys.add((journey: j, featureCode: fCode));
        }
      }
      for (final s in f.uxSpec.screens) {
        uxActions += s.actions.length;
        if (workUxScreenKeys.add('${f.id}:${s.id}')) {
          workUxScreens.add((screen: s, featureCode: fCode));
        }
      }
      for (final d in f.uxSpec.documents) {
        if (workUxDocKeys.add('${f.id}:${d.id}')) {
          workUxDocuments.add((document: d, featureCode: fCode));
        }
      }

      bddFeatures += f.qaSpec.features.length;
      bddScenarios += f.qaSpec.totalScenarioCount;
      bddFixtures += f.qaSpec.fixtures.length;
      for (final gf in f.qaSpec.features) {
        workBddFeatures.add((
          feature: gf,
          scenarios: gf.scenarios,
          featureCode: fCode,
        ));
      }

      tddSuites += f.qaSpec.tddSuites.length;
      tddCases += f.qaSpec.totalTddCaseCount;
      for (final suite in f.qaSpec.tddSuites) {
        workTddSuites.add((
          suite: suite,
          cases: suite.cases,
          featureCode: fCode,
        ));
        if (suite.layer == TddTargetLayer.calculationFormula ||
            suite.layer == TddTargetLayer.stateMachine) {
          tddFormulaOrStateSuites++;
        }
      }

      for (final finding in f.impactAnalysis.findings) {
        if (finding.status == ImpactDecisionStatus.rejected) continue;
        impactFindings++;
        registerSiEntry(
          feature: f,
          finding: finding,
          matchScope: WbsSiImpactMatchScope.featureScope,
        );
      }
      for (final sim in f.impactAnalysis.similarities) {
        registerSimilarity(feature: f, similarity: sim);
      }
      for (final risk in f.impactAnalysis.risks) {
        registerRisk(feature: f, risk: risk);
      }
      for (final req in f.cahierDesCharges.functionalRequirements) {
        if (workFuncReqKeys.add('$fCode:${req.id}')) {
          workFuncReqs.add((req: req, featureCode: fCode));
        }
      }
      for (final enf in f.cahierDesCharges.nonFunctionalRequirements) {
        enfCount++;
        if (_isCriticalEnf(enf)) enfCriticalCount++;
        if (workEnfKeys.add('$fCode:${enf.id}')) {
          workEnfs.add((enf: enf, featureCode: fCode));
        }
      }
    }

    if (!useDependencyGraph) {
      for (final f in scopeFeatures) {
        accumulateWholeFeature(f);
      }
    } else {
      final hasExplicitReqs = resolved.functionalRequirements.isNotEmpty;
      final hasExplicitEnfs = resolved.nonFunctionalRequirements.isNotEmpty;
      final hasExplicitObjs = resolved.businessObjects.isNotEmpty;
      final hasExplicitScreens = resolved.uxScreens.isNotEmpty;
      final hasExplicitBdd = resolved.qaFeatures.isNotEmpty;
      final hasExplicitTdd = resolved.tddSuites.isNotEmpty;
      final onlyRequirementsLinked =
          (hasExplicitReqs || hasExplicitEnfs) &&
          !hasExplicitObjs &&
          !hasExplicitScreens &&
          !hasExplicitBdd &&
          !hasExplicitTdd;

      // Table des objets canoniques résolus directement sur le WBS pour éviter
      // de perdre les attributs fusionnés en mode multi-features.
      final explicitCanonicalByKey = <String, BusinessObjectSpec>{
        for (final entry in resolved.businessObjects)
          _canonicalObjKey(entry.object): entry.object,
      };

      for (final f in scopeFeatures) {
        final slice = _FeatureDependencySlice.compute(
          feature: f,
          resolved: resolved,
          hasExplicitReqs: hasExplicitReqs,
          hasExplicitObjs: hasExplicitObjs,
          hasExplicitScreens: hasExplicitScreens,
          hasExplicitBdd: hasExplicitBdd,
          hasExplicitTdd: hasExplicitTdd,
        );

        // Si le lot ne porte que des exigences fonctionnelles mais que la feature
        // ne comporte AUCUNE traçabilité requirementIds dans aucun atelier, on évite
        // d'afficher 8 cartes vides et on replie proprement sur cette feature (et non tout le projet).
        if (onlyRequirementsLinked &&
            hasExplicitReqs &&
            !hasExplicitEnfs &&
            slice.isEmptyBeyondDirectReqs &&
            !_featureHasAnyRequirementCrossLinks(f)) {
          accumulateWholeFeature(f);
          continue;
        }

        anyFeatureUsedDependencyFilter = true;

        final fCode = featureLabelCode(f);

        // 1. Event Storming filtré
        esDocs += slice.esDocs;
        esSteps += slice.esSteps;
        esEvents += slice.esEvents;
        esPolicies += slice.esPolicies;
        esHotspots += slice.esHotspots;
        esOpenHotspots += slice.esOpenHotspots;
        esBlockerHotspots += slice.esBlockerHotspots;
        externalSystems.addAll(slice.externalSystems);
        for (final flow in slice.eventStormFlows) {
          workEsFlows.add((
            doc: flow.doc,
            steps: flow.steps,
            featureCode: fCode,
          ));
        }

        // 2. Règles de gestion filtrées
        for (final r in slice.rules) {
          if (rgIds.add('${f.id}:${r.id}')) {
            rgs.add(r);
            workRules.add((rule: r, featureCode: fCode));
          }
        }

        // 3. Example Mapping filtré
        emStories += slice.emStories;
        emRules += slice.emRules;
        emExamples += slice.emExamples;
        emNominal += slice.emNominal;
        emBoundary += slice.emBoundary;
        emError += slice.emError;
        emTransition += slice.emTransition;
        emPermission += slice.emPermission;
        emOpenQuestions += slice.emOpenQuestions;
        for (final storyEntry in slice.exampleStories) {
          workExampleStories.add((
            story: storyEntry.story,
            rules: storyEntry.rules,
            openQuestions: storyEntry.openQuestions,
            featureCode: fCode,
          ));
        }

        // 4. Objets métiers filtrés (dédupliqués sur le périmètre)
        for (final bo in slice.objects) {
          final key = _canonicalObjKey(bo);
          final preferred = explicitCanonicalByKey[key] ?? bo;
          uniqueObjs.putIfAbsent(key, () => preferred);
        }

        // 5. UX & Interfaces filtrés
        uxJourneys += slice.uxJourneys;
        uxRoutes += slice.uxRoutes;
        uxScreens += slice.uxScreens;
        uxDocs += slice.uxDocs;
        uxActions += slice.uxActions;
        for (final scr in slice.uxScreenList) {
          if (workUxScreenKeys.add('${f.id}:${scr.id}')) {
            workUxScreens.add((screen: scr, featureCode: fCode));
          }
        }
        for (final jrn in slice.uxJourneyList) {
          if (workUxJourneyKeys.add('${f.id}:${jrn.id}')) {
            workUxJourneys.add((journey: jrn, featureCode: fCode));
          }
        }
        for (final doc in slice.uxDocumentList) {
          if (workUxDocKeys.add('${f.id}:${doc.id}')) {
            workUxDocuments.add((document: doc, featureCode: fCode));
          }
        }

        // 6. BDD filtré
        bddFeatures += slice.bddFeatures;
        bddScenarios += slice.bddScenarios;
        bddFixtures += slice.bddFixtures;
        for (final bdd in slice.bddFeatureList) {
          workBddFeatures.add((
            feature: bdd.feature,
            scenarios: bdd.scenarios,
            featureCode: fCode,
          ));
        }

        // 7. TDD filtré
        tddSuites += slice.tddSuites;
        tddCases += slice.tddCases;
        tddFormulaOrStateSuites += slice.tddFormulaOrStateSuites;
        for (final tdd in slice.tddSuiteList) {
          workTddSuites.add((
            suite: tdd.suite,
            cases: tdd.cases,
            featureCode: fCode,
          ));
        }

        // 8. Impacts & ENF filtrés
        impactFindings += slice.impactFindings;
        enfCount += slice.enfCount;
        enfCriticalCount += slice.enfCriticalCount;
        for (final ext in slice.externalSystemEntries) {
          registerExternalSystem(
            id: ext.id,
            name: ext.name,
            featureCode: fCode,
          );
        }
        for (final finding in slice.matchedImpactFindings) {
          registerSiEntry(
            feature: f,
            finding: finding,
            matchScope: WbsSiImpactMatchScope.directDependency,
          );
        }
        for (final finding in slice.inheritedImpactFindings) {
          registerSiEntry(
            feature: f,
            finding: finding,
            matchScope: WbsSiImpactMatchScope.featureInherited,
          );
        }

        // Similitudes d'architecture rattachées aux domaines/actifs/objets du lot
        final sliceSiFindings = <ImpactFindingSpec>[
          ...slice.matchedImpactFindings,
          ...slice.inheritedImpactFindings,
        ];
        final sliceDomainIds = <String>{
          for (final mf in sliceSiFindings) ...[
            if (mf.targetDomainId.trim().isNotEmpty)
              mf.targetDomainId.trim().toLowerCase(),
            if (mf.targetKind == ImpactTargetKind.domain &&
                mf.targetId.trim().isNotEmpty)
              mf.targetId.trim().toLowerCase(),
          ],
        };
        final sliceTargetNames = <String>{
          for (final mf in sliceSiFindings) ...[
            _FeatureDependencySlice._normalizeNameKey(mf.targetName),
            _FeatureDependencySlice._normalizeNameKey(mf.targetDomainName),
          ],
          for (final bo in slice.objects) ...[
            _FeatureDependencySlice._normalizeNameKey(bo.name),
            _FeatureDependencySlice._normalizeNameKey(bo.technicalName),
          ],
        }..remove('');

        for (final sim in f.impactAnalysis.similarities) {
          if (sim.status == ImpactDecisionStatus.rejected) continue;
          final matchesDomain =
              sim.sourceDomainId.trim().isNotEmpty &&
              sliceDomainIds.contains(sim.sourceDomainId.trim().toLowerCase());
          final simNameKeys = <String>{
            _FeatureDependencySlice._normalizeNameKey(sim.sourceLabel),
            for (final elem in sim.reusableElements)
              _FeatureDependencySlice._normalizeNameKey(elem),
          }..remove('');
          final matchesAssetName = simNameKeys.any(sliceTargetNames.contains);
          if (matchesDomain || matchesAssetName) {
            registerSimilarity(feature: f, similarity: sim);
          }
        }

        // Risques SI de la feature si elle contribue des impacts ou systèmes externes
        if (sliceSiFindings.isNotEmpty ||
            slice.externalSystemEntries.isNotEmpty) {
          for (final risk in f.impactAnalysis.risks) {
            registerRisk(feature: f, risk: risk);
          }
        }
      }

      // Garanti que les objets directement rattachés au WBS sont comptés même
      // si la résolution canonique n'a pas retrouvé d'instance locale dans une feature.
      for (final entry in resolved.businessObjects) {
        final key = _canonicalObjKey(entry.object);
        uniqueObjs.putIfAbsent(key, () => entry.object);
      }
    }

    final String scopeLabel;
    if (anyFeatureUsedDependencyFilter) {
      final count = resolved.linkedArtifactCount;
      final depPart = '$count ${count > 1 ? 'dépendances' : 'dépendance'} WBS';
      scopeLabel = !rawProject.hasSingleDefaultFeature &&
              resolved.features.isNotEmpty
          ? '$depPart · $featureScopeLabel'
          : depPart;
    } else {
      scopeLabel = featureScopeLabel;
    }

    // Calcul des scores & niveaux des 8 axes
    final esScore =
        esSteps +
        esPolicies * 2 +
        externalSystems.length * 2 +
        esOpenHotspots * 2 +
        esBlockerHotspots * 3;
    final esLevel = esSteps == 0 && esDocs == 0
        ? WbsComplexityLevel.none
        : (esScore <= 6
              ? WbsComplexityLevel.low
              : (esScore <= 14
                    ? WbsComplexityLevel.moderate
                    : (esScore <= 26
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final rgCriticalHigh = rgs
        .where(
          (r) =>
              r.priority == BusinessRulePriority.critical ||
              r.priority == BusinessRulePriority.high,
        )
        .length;
    final rgCalc = rgs
        .where((r) => r.category == BusinessRuleCategory.calculation)
        .length;
    final rgTransition = rgs
        .where((r) => r.category == BusinessRuleCategory.stateTransition)
        .length;
    final rgPerm = rgs
        .where((r) => r.category == BusinessRuleCategory.permission)
        .length;
    final rgDetailed = rgs.where((r) => r.hasDetail).length;
    final rgScore =
        rgs.length + rgCalc * 2 + rgTransition * 2 + rgCriticalHigh + rgDetailed;
    final rgLevel = rgs.isEmpty
        ? WbsComplexityLevel.none
        : (rgScore <= 8
              ? WbsComplexityLevel.low
              : (rgScore <= 20
                    ? WbsComplexityLevel.moderate
                    : (rgScore <= 38
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final emEdgeCases = emBoundary + emError + emTransition + emPermission;
    final emScore =
        emNominal +
        emBoundary * 2 +
        emError * 2 +
        emTransition * 3 +
        emPermission * 2 +
        emOpenQuestions * 3;
    final emLevel = emStories == 0 && emExamples == 0
        ? WbsComplexityLevel.none
        : (emScore <= 10
              ? WbsComplexityLevel.low
              : (emScore <= 24
                    ? WbsComplexityLevel.moderate
                    : (emScore <= 45
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    var objAttrs = 0;
    var objRels = 0;
    var objStates = 0;
    var objTransitions = 0;
    var mutualObjCount = 0;
    for (final entry in uniqueObjs.entries) {
      final bo = entry.value;
      objAttrs += bo.totalAttributeCount;
      objRels += bo.relations.length;
      objStates += bo.lifecycleStates.length;
      objTransitions += bo.lifecycleTransitions.length;
      if (mutualizationReport?.findCanonicalObject(entry.key)?.isMutualized ==
          true) {
        mutualObjCount++;
      }
    }
    final objScore =
        uniqueObjs.length * 2 +
        (objAttrs ~/ 3) +
        objRels * 2 +
        objStates +
        objTransitions * 2;
    final objLevel = uniqueObjs.isEmpty
        ? WbsComplexityLevel.none
        : (objScore <= 12
              ? WbsComplexityLevel.low
              : (objScore <= 28
                    ? WbsComplexityLevel.moderate
                    : (objScore <= 55
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final uxScore = uxScreens * 3 + uxDocs * 2 + uxJourneys * 2 + uxActions;
    final uxLevel = uxScreens == 0 && uxJourneys == 0 && uxDocs == 0
        ? WbsComplexityLevel.none
        : (uxScore <= 10
              ? WbsComplexityLevel.low
              : (uxScore <= 24
                    ? WbsComplexityLevel.moderate
                    : (uxScore <= 48
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final bddScore = bddScenarios * 2 + bddFixtures;
    final bddLevel = bddFeatures == 0 && bddScenarios == 0
        ? WbsComplexityLevel.none
        : (bddScore <= 8
              ? WbsComplexityLevel.low
              : (bddScore <= 20
                    ? WbsComplexityLevel.moderate
                    : (bddScore <= 40
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final tddScore = tddCases + tddFormulaOrStateSuites * 3;
    final tddLevel = tddSuites == 0 && tddCases == 0
        ? WbsComplexityLevel.none
        : (tddScore <= 10
              ? WbsComplexityLevel.low
              : (tddScore <= 25
                    ? WbsComplexityLevel.moderate
                    : (tddScore <= 50
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final impactScore =
        impactFindings * 2 +
        externalSystems.length * 3 +
        enfCriticalCount * 2 +
        enfCount;
    final impactLevel =
        impactFindings == 0 && externalSystems.isEmpty && enfCount == 0
        ? WbsComplexityLevel.none
        : (impactScore <= 4
              ? WbsComplexityLevel.low
              : (impactScore <= 10
                    ? WbsComplexityLevel.moderate
                    : (impactScore <= 20
                          ? WbsComplexityLevel.high
                          : WbsComplexityLevel.veryHigh)));

    final cards = <WbsComplexityAxisCardData>[
      WbsComplexityAxisCardData(
        icon: Icons.bolt_rounded,
        title: 'Event Storming',
        headline: esSteps > 0
            ? '$esSteps étape(s) · $esDocs contexte(s)'
            : 'Aucun flux modélisé',
        detail: esSteps > 0
            ? '$esEvents événement(s) · $esPolicies politique(s) · ${externalSystems.length} syst. externe(s) · $esHotspots hotspot(s)${esOpenHotspots > 0 ? ' ($esOpenHotspots ouvert(s))' : ''}'
            : 'Aucun flux Event Storming lié à ce périmètre.',
        level: esLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.gavel_rounded,
        title: 'Règles de gestion (RG)',
        headline: rgs.isNotEmpty
            ? '${rgs.length} règle(s) RG'
            : 'Aucune règle RG',
        detail: rgs.isNotEmpty
            ? [
                if (rgCriticalHigh > 0) '$rgCriticalHigh critique(s)/élevée(s)',
                if (rgCalc > 0) '$rgCalc calcul(s)',
                if (rgTransition > 0) '$rgTransition transition(s)',
                if (rgPerm > 0) '$rgPerm habilitation(s)',
                if (rgDetailed > 0) '$rgDetailed détaillée(s)',
                if (rgCriticalHigh == 0 &&
                    rgCalc == 0 &&
                    rgTransition == 0 &&
                    rgPerm == 0)
                  'Validation & intégrité standard',
              ].join(' · ')
            : 'Aucune règle de gestion liée à ce périmètre.',
        level: rgLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.view_kanban_outlined,
        title: 'Difficulté Example Mapping',
        headline: emExamples > 0
            ? '$emExamples exemple(s) · $emStories story(ies)'
            : (emStories > 0
                  ? '$emStories story(ies) · $emRules règle(s)'
                  : 'Aucun Example Map'),
        detail: emExamples > 0 || emStories > 0
            ? '$emEdgeCases cas complexe(s) ($emBoundary borne(s), $emError erreur(s), $emTransition transition(s), $emPermission habilit.) · $emNominal nominal(aux)'
                  '${emOpenQuestions > 0 ? ' · $emOpenQuestions question(s) ouverte(s)' : ''}'
            : 'Aucun Example Mapping lié à ce périmètre.',
        level: emLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.data_object_rounded,
        title: 'Objets métiers & Données',
        headline: uniqueObjs.isNotEmpty
            ? '${uniqueObjs.length} objet(s) · $objAttrs attribut(s)'
            : 'Aucun objet métier',
        detail: uniqueObjs.isNotEmpty
            ? '$objRels relation(s) · $objStates état(s) · $objTransitions transition(s)'
                  '${mutualObjCount > 0 ? ' · $mutualObjCount mutualisé(s)' : ''}'
            : 'Aucun objet métier lié à ce périmètre.',
        level: objLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.web_outlined,
        title: 'UX & Interfaces',
        headline: uxScreens > 0 || uxDocs > 0
            ? '$uxScreens écran(s) · $uxJourneys parcours'
            : 'Aucun écran UX',
        detail: uxScreens > 0 || uxJourneys > 0 || uxDocs > 0
            ? '$uxRoutes route(s) · $uxActions action(s) écran${uxDocs > 0 ? ' · $uxDocs document(s) A4' : ''}'
            : 'Aucun écran ou parcours UX lié à ce périmètre.',
        level: uxLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.science_outlined,
        title: 'Tests BDD (Gherkin)',
        headline: bddScenarios > 0
            ? '$bddScenarios scénario(s) · $bddFeatures feature(s)'
            : 'Aucun scénario BDD',
        detail: bddScenarios > 0 || bddFixtures > 0
            ? '$bddFixtures jeu(x) d’essais (fixtures) associés'
            : 'Aucun scénario Gherkin BDD lié à ce périmètre.',
        level: bddLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.verified_outlined,
        title: 'Tests TDD (Unitaires)',
        headline: tddCases > 0
            ? '$tddCases cas · $tddSuites suite(s)'
            : 'Aucune suite TDD',
        detail: tddCases > 0
            ? (tddFormulaOrStateSuites > 0
                  ? 'Inclut $tddFormulaOrStateSuites suite(s) Calcul/Formule ou Cycle de vie'
                  : 'Couverture unitaire validation & contrats')
            : 'Aucune suite TDD liée à ce périmètre.',
        level: tddLevel,
      ),
      WbsComplexityAxisCardData(
        icon: Icons.hub_outlined,
        title: 'Impacts, ENF & Intégrations',
        headline:
            '${externalSystems.length} syst. ext. · $enfCount ENF · $impactFindings impact(s)',
        detail: enfCriticalCount > 0
            ? 'Dont $enfCriticalCount ENF structurante(s) (Sécurité / Scalabilité / Conformité)'
            : (impactFindings > 0 || externalSystems.isNotEmpty
                  ? 'Dépendances d’architecture & connecteurs externes recensés'
                  : 'Aucune exigence non fonctionnelle ni intégration externe critique'),
        level: impactLevel,
      ),
    ];

    final activeLevels = cards
        .map((c) => c.level)
        .where((l) => l != WbsComplexityLevel.none)
        .toList();
    final WbsComplexityLevel overall;
    if (activeLevels.isEmpty) {
      overall = WbsComplexityLevel.none;
    } else {
      final avg =
          activeLevels.fold<int>(0, (s, l) => s + l.weight) /
          activeLevels.length;
      final maxWeight = activeLevels.fold<int>(
        0,
        (m, l) => l.weight > m ? l.weight : m,
      );
      if (maxWeight >= 4 && avg >= 2.5) {
        overall = WbsComplexityLevel.veryHigh;
      } else if (avg >= 2.4 || maxWeight >= 4) {
        overall = WbsComplexityLevel.high;
      } else if (avg >= 1.5) {
        overall = WbsComplexityLevel.moderate;
      } else {
        overall = WbsComplexityLevel.low;
      }
    }

    // Consolidation des actifs SI impactés par clé canonique
    final siGroupedBuckets = <String, List<WbsSiImpactEntry>>{};
    for (final entry in siEntries) {
      final assetKey = ProjectSiImpactAggregator.assetKeyFor(entry.finding);
      siGroupedBuckets
          .putIfAbsent(assetKey, () => <WbsSiImpactEntry>[])
          .add(entry);
    }

    final siAssets = <WbsSiImpactedAsset>[];
    for (final bucket in siGroupedBuckets.entries) {
      final list = List<WbsSiImpactEntry>.from(bucket.value)
        ..sort((a, b) {
          final levelCmp = _siImpactLevelWeight(
            b.finding.impactLevel,
          ).compareTo(_siImpactLevelWeight(a.finding.impactLevel));
          if (levelCmp != 0) return levelCmp;
          final aAcc = a.finding.status == ImpactDecisionStatus.accepted ? 0 : 1;
          final bAcc = b.finding.status == ImpactDecisionStatus.accepted ? 0 : 1;
          if (aAcc != bAcc) return aAcc.compareTo(bAcc);
          return a.featureCode.toLowerCase().compareTo(
            b.featureCode.toLowerCase(),
          );
        });
      final primary = list.first.finding;
      var targetId = primary.targetId;
      var targetCode = primary.targetCode;
      var targetDomainName = primary.targetDomainName;
      for (final item in list) {
        if (targetId.isEmpty && item.finding.targetId.isNotEmpty) {
          targetId = item.finding.targetId;
        }
        if (targetCode.isEmpty && item.finding.targetCode.isNotEmpty) {
          targetCode = item.finding.targetCode;
        }
        if (targetDomainName.isEmpty &&
            item.finding.targetDomainName.isNotEmpty) {
          targetDomainName = item.finding.targetDomainName;
        }
      }
      siAssets.add(
        WbsSiImpactedAsset(
          assetKey: bucket.key,
          targetKind: primary.targetKind,
          targetId: targetId,
          targetCode: targetCode,
          targetName: primary.targetName,
          targetDomainName: targetDomainName,
          entries: list,
        ),
      );
    }

    siAssets.sort((a, b) {
      if (a.isDirectlyLinked != b.isDirectlyLinked) {
        return a.isDirectlyLinked ? -1 : 1;
      }
      final levelCmp = _siImpactLevelWeight(
        b.maxImpactLevel,
      ).compareTo(_siImpactLevelWeight(a.maxImpactLevel));
      if (levelCmp != 0) return levelCmp;
      if (a.hasAccepted != b.hasAccepted) {
        return a.hasAccepted ? -1 : 1;
      }
      final kindCmp = _siKindSortWeight(
        a.targetKind,
      ).compareTo(_siKindSortWeight(b.targetKind));
      if (kindCmp != 0) return kindCmp;
      return a.targetName.toLowerCase().compareTo(b.targetName.toLowerCase());
    });

    final siExternalSystems = <WbsExternalSystemImpact>[
      for (final ext in siExternalByNorm.values)
        WbsExternalSystemImpact(
          id: ext.id,
          name: ext.name,
          featureCodes: ext.featureCodes.toList()..sort(),
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    siSimilarities.sort((a, b) {
      final aAcc = a.similarity.status == ImpactDecisionStatus.accepted ? 0 : 1;
      final bAcc = b.similarity.status == ImpactDecisionStatus.accepted ? 0 : 1;
      if (aAcc != bAcc) return aAcc.compareTo(bAcc);
      return b.similarity.similarityScore.compareTo(
        a.similarity.similarityScore,
      );
    });

    final siImpact = WbsSiImpactSummary(
      scopeLabel: scopeLabel,
      isDependencyScoped: anyFeatureUsedDependencyFilter,
      assets: siAssets,
      externalSystems: siExternalSystems,
      similarities: siSimilarities,
      risks: siRisks,
    );

    final axes = WbsComplexityAxes(
      scopeLabel: scopeLabel,
      isDependencyScoped: anyFeatureUsedDependencyFilter,
      overallLevel: overall,
      cards: cards,
      esDocs: esDocs,
      esSteps: esSteps,
      rgCount: rgs.length,
      emStories: emStories,
      emExamples: emExamples,
      emLevel: emLevel,
      objectCount: uniqueObjs.length,
      uxScreenCount: uxScreens,
      bddFeatures: bddFeatures,
      bddScenarios: bddScenarios,
      tddSuites: tddSuites,
      tddCases: tddCases,
      impactFindings: impactFindings,
      enfCount: enfCount,
      externalSystemCount: externalSystems.length,
      siImpact: siImpact,
    );

    final workObjects =
        <({BusinessObjectSpec object, List<String> mutualizedFeatureCodes})>[
          for (final entry in uniqueObjs.entries)
            (
              object: entry.value,
              mutualizedFeatureCodes:
                  mutualizationReport
                      ?.findCanonicalObject(entry.key)
                      ?.featureCodes ??
                  const <String>[],
            ),
        ];

    return WbsWorkDossierContext(
      item: item,
      costSpec: costSpec,
      axes: axes,
      module: resolved.module,
      features: resolved.features.isNotEmpty ? resolved.features : scopeFeatures,
      functionalRequirements: workFuncReqs,
      nonFunctionalRequirements: workEnfs,
      eventStormFlows: workEsFlows,
      businessRules: workRules,
      exampleStories: workExampleStories,
      businessObjects: workObjects,
      uxScreens: workUxScreens,
      uxJourneys: workUxJourneys,
      uxDocuments: workUxDocuments,
      bddFeatures: workBddFeatures,
      tddSuites: workTddSuites,
      unresolvedRefs: resolved.unresolvedRefs,
    );
  }

  static String _canonicalObjKey(BusinessObjectSpec bo) =>
      (bo.technicalName.trim().isNotEmpty ? bo.technicalName : bo.id)
          .trim()
          .toLowerCase();

  static bool _isCriticalEnf(NonFunctionalRequirement enf) =>
      enf.category == NonFunctionalCategory.security ||
      enf.category == NonFunctionalCategory.scalability ||
      enf.category == NonFunctionalCategory.compliance;

  static bool _featureHasAnyRequirementCrossLinks(SpecFeatureSpec f) {
    if (f.exampleMappings.any((s) => s.requirementIds.isNotEmpty)) return true;
    if (f.uxSpec.screens.any((s) => s.requirementIds.isNotEmpty)) return true;
    if (f.uxSpec.journeys.any((j) => j.requirementIds.isNotEmpty)) return true;
    if (f.uxSpec.documents.any((d) => d.requirementIds.isNotEmpty)) return true;
    for (final gf in f.qaSpec.features) {
      if (gf.scenarios.any((sc) => sc.requirementIds.isNotEmpty)) return true;
    }
    for (final suite in f.qaSpec.tddSuites) {
      if (suite.cases.any((tc) => tc.requirementIds.isNotEmpty)) return true;
    }
    if (f.impactAnalysis.findings.any(
      (finding) =>
          finding.status != ImpactDecisionStatus.rejected &&
          finding.linkedRequirementIds.isNotEmpty,
    )) {
      return true;
    }
    return false;
  }
}

/// Tranche filtrée d'une [SpecFeatureSpec] calculée par fermeture transitive à
/// partir des dépendances directement rattachées au lot WBS.
class _FeatureDependencySlice {
  const _FeatureDependencySlice({
    required this.esDocs,
    required this.esSteps,
    required this.esEvents,
    required this.esPolicies,
    required this.esHotspots,
    required this.esOpenHotspots,
    required this.esBlockerHotspots,
    required this.externalSystems,
    required this.externalSystemEntries,
    required this.eventStormFlows,
    required this.rules,
    required this.emStories,
    required this.emRules,
    required this.emExamples,
    required this.emNominal,
    required this.emBoundary,
    required this.emError,
    required this.emTransition,
    required this.emPermission,
    required this.emOpenQuestions,
    required this.exampleStories,
    required this.objects,
    required this.uxJourneys,
    required this.uxRoutes,
    required this.uxScreens,
    required this.uxDocs,
    required this.uxActions,
    required this.uxScreenList,
    required this.uxJourneyList,
    required this.uxDocumentList,
    required this.bddFeatures,
    required this.bddScenarios,
    required this.bddFixtures,
    required this.bddFeatureList,
    required this.tddSuites,
    required this.tddCases,
    required this.tddFormulaOrStateSuites,
    required this.tddSuiteList,
    required this.impactFindings,
    required this.matchedImpactFindings,
    required this.inheritedImpactFindings,
    required this.enfCount,
    required this.enfCriticalCount,
    required this.isEmptyBeyondDirectReqs,
  });

  final int esDocs;
  final int esSteps;
  final int esEvents;
  final int esPolicies;
  final int esHotspots;
  final int esOpenHotspots;
  final int esBlockerHotspots;
  final Set<String> externalSystems;
  final List<({String id, String name})> externalSystemEntries;
  final List<({EventStormDocument doc, List<EventStormStep> steps})>
  eventStormFlows;
  final List<BusinessRuleSpec> rules;
  final int emStories;
  final int emRules;
  final int emExamples;
  final int emNominal;
  final int emBoundary;
  final int emError;
  final int emTransition;
  final int emPermission;
  final int emOpenQuestions;
  final List<
    ({
      ExampleMapStory story,
      List<ExampleMapRule> rules,
      List<ExampleMapQuestion> openQuestions,
    })
  >
  exampleStories;
  final List<BusinessObjectSpec> objects;
  final int uxJourneys;
  final int uxRoutes;
  final int uxScreens;
  final int uxDocs;
  final int uxActions;
  final List<UxScreenSpec> uxScreenList;
  final List<UxJourneySpec> uxJourneyList;
  final List<UxDocumentSpec> uxDocumentList;
  final int bddFeatures;
  final int bddScenarios;
  final int bddFixtures;
  final List<({GherkinFeatureSpec feature, List<GherkinScenarioSpec> scenarios})>
  bddFeatureList;
  final int tddSuites;
  final int tddCases;
  final int tddFormulaOrStateSuites;
  final List<({TddTestSuiteSpec suite, List<TddTestCaseSpec> cases})>
  tddSuiteList;
  final int impactFindings;
  final List<ImpactFindingSpec> matchedImpactFindings;
  final List<ImpactFindingSpec> inheritedImpactFindings;
  final int enfCount;
  final int enfCriticalCount;
  final bool isEmptyBeyondDirectReqs;

  static _FeatureDependencySlice compute({
    required SpecFeatureSpec feature,
    required _ResolvedWbsTraceability resolved,
    required bool hasExplicitReqs,
    required bool hasExplicitObjs,
    required bool hasExplicitScreens,
    required bool hasExplicitBdd,
    required bool hasExplicitTdd,
  }) {
    final featCode = feature.code.trim().isNotEmpty
        ? feature.code.trim()
        : feature.name.trim();
    final featSlug = SpecStorageSlug.slugify(
      featCode,
      fallback: 'feat',
      maxLength: 20,
    ).toLowerCase();

    bool ownsEntry(List<String> entryFeatureIds) =>
        entryFeatureIds.isEmpty || entryFeatureIds.contains(feature.id);

    String stripSlug(String id) {
      final norm = id.trim().toLowerCase();
      final suffix = '_$featSlug';
      if (featSlug.isNotEmpty && norm.endsWith(suffix)) {
        return norm.substring(0, norm.length - suffix.length);
      }
      return norm;
    }

    String stripFeatPrefix(String raw) =>
        _ResolvedWbsTraceability._stripFeaturePrefix(raw, feature);

    // 1. Graines directes sur cette feature
    final directFuncReqs = <FunctionalRequirement>[];
    final reqKeys = <String>{};
    void addFuncReq(FunctionalRequirement r) {
      reqKeys.add(r.id.trim().toLowerCase());
      if (r.code.trim().isNotEmpty) {
        reqKeys.add(r.code.trim().toLowerCase());
      }
    }

    for (final r in feature.cahierDesCharges.functionalRequirements) {
      final rId = r.id.trim().toLowerCase();
      final rCode = r.code.trim().toLowerCase();
      final matched = resolved.functionalRequirements.any((entry) {
        if (!ownsEntry(entry.featureIds)) return false;
        final eId = entry.req.id.trim().toLowerCase();
        final eCode = entry.req.code.trim().toLowerCase();
        return eId == rId ||
            stripSlug(eId) == rId ||
            (rCode.isNotEmpty &&
                (eCode == rCode || stripFeatPrefix(eCode) == rCode));
      });
      if (matched) {
        directFuncReqs.add(r);
        addFuncReq(r);
      }
    }

    final directEnfs = <NonFunctionalRequirement>[];
    for (final e in feature.cahierDesCharges.nonFunctionalRequirements) {
      final eId = e.id.trim().toLowerCase();
      final eCode = e.code.trim().toLowerCase();
      final matched = resolved.nonFunctionalRequirements.any((entry) {
        if (!ownsEntry(entry.featureIds)) return false;
        final tId = entry.enf.id.trim().toLowerCase();
        final tCode = entry.enf.code.trim().toLowerCase();
        return tId == eId ||
            stripSlug(tId) == eId ||
            (eCode.isNotEmpty &&
                (tCode == eCode || stripFeatPrefix(tCode) == eCode)) ||
            (entry.enf.category == e.category &&
                entry.enf.title.trim().toLowerCase() ==
                    e.title.trim().toLowerCase());
      });
      if (matched) {
        directEnfs.add(e);
        reqKeys.add(eId);
        if (eCode.isNotEmpty) reqKeys.add(eCode);
      }
    }

    final matchedObjectsById = <String, BusinessObjectSpec>{};
    final objKeys = <String>{};
    final objNameKeys = <String>{};

    void addObject(BusinessObjectSpec bo) {
      matchedObjectsById[bo.id] = bo;
      objKeys.add(bo.id.trim().toLowerCase());
      objNameKeys.add(_normalizeNameKey(bo.id));
      if (bo.technicalName.trim().isNotEmpty) {
        objKeys.add(bo.technicalName.trim().toLowerCase());
        objNameKeys.add(_normalizeNameKey(bo.technicalName));
      }
      if (bo.name.trim().isNotEmpty) {
        objKeys.add(bo.name.trim().toLowerCase());
        objNameKeys.add(_normalizeNameKey(bo.name));
      }
    }

    void addObjectByRef(String rawRef) {
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return;
      final normKey = _normalizeNameKey(rawRef);
      for (final bo in feature.businessObjects) {
        if (bo.id.trim().toLowerCase() == norm ||
            bo.technicalName.trim().toLowerCase() == norm ||
            bo.name.trim().toLowerCase() == norm ||
            (normKey.isNotEmpty &&
                (_normalizeNameKey(bo.technicalName) == normKey ||
                    _normalizeNameKey(bo.name) == normKey))) {
          addObject(bo);
          return;
        }
      }
    }

    bool matchesObjRef(String rawRef) {
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return false;
      if (objKeys.contains(norm)) return true;
      final normKey = _normalizeNameKey(rawRef);
      return normKey.isNotEmpty && objNameKeys.contains(normKey);
    }

    for (final bo in feature.businessObjects) {
      final boId = bo.id.trim().toLowerCase();
      final matched = resolved.businessObjects.any((entry) {
        if (!ownsEntry(entry.featureIds)) return false;
        if (_ResolvedWbsTraceability._objectsMatch(bo, entry.object)) {
          return true;
        }
        return entry.sourceObjectIds.any((s) => s.trim().toLowerCase() == boId);
      });
      if (matched) addObject(bo);
    }

    final matchedRulesById = <String, BusinessRuleSpec>{};
    final ruleKeys = <String>{};

    void addRule(BusinessRuleSpec rg) {
      matchedRulesById[rg.id] = rg;
      ruleKeys.add(rg.id.trim().toLowerCase());
      if (rg.code.trim().isNotEmpty) {
        ruleKeys.add(rg.code.trim().toLowerCase());
      }
      if (!hasExplicitObjs) {
        for (final target in rg.targetObjectIds) {
          addObjectByRef(target);
        }
      }
    }

    void addRuleByRef(String rawRef) {
      final norm = stripFeatPrefix(rawRef);
      if (norm.isEmpty) return;
      for (final rg in feature.businessRules) {
        if (rg.id.trim().toLowerCase() == norm ||
            (rg.code.trim().isNotEmpty &&
                rg.code.trim().toLowerCase() == norm)) {
          addRule(rg);
          return;
        }
      }
    }

    bool matchesReqRef(String rawRef) {
      if (reqKeys.isEmpty) return false;
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return false;
      return reqKeys.contains(norm) ||
          reqKeys.contains(stripFeatPrefix(norm)) ||
          reqKeys.contains(stripSlug(norm));
    }

    bool matchesRuleRef(String rawRef) {
      if (ruleKeys.isEmpty) return false;
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return false;
      return ruleKeys.contains(norm) || ruleKeys.contains(stripFeatPrefix(norm));
    }

    void addFuncReqByRef(String rawRef) {
      final norm = stripFeatPrefix(rawRef);
      if (norm.isEmpty) return;
      for (final r in feature.cahierDesCharges.functionalRequirements) {
        if (r.id.trim().toLowerCase() == norm ||
            (r.code.trim().isNotEmpty &&
                r.code.trim().toLowerCase() == norm)) {
          addFuncReq(r);
          return;
        }
      }
    }

    final matchedScreensById = <String, UxScreenSpec>{};
    final screenKeys = <String>{};
    final routeIds = <String>{};
    final esStepRefs = <String>{};

    void addScreen(UxScreenSpec scr) {
      if (matchedScreensById.containsKey(scr.id)) return;
      matchedScreensById[scr.id] = scr;
      screenKeys.add(scr.id.trim().toLowerCase());
      if (scr.code.trim().isNotEmpty) {
        screenKeys.add(scr.code.trim().toLowerCase());
      }
      if (scr.name.trim().isNotEmpty) {
        screenKeys.add(scr.name.trim().toLowerCase());
      }
      if (scr.routeId.trim().isNotEmpty) {
        routeIds.add(scr.routeId.trim().toLowerCase());
      }
      if (!hasExplicitObjs) {
        addObjectByRef(scr.primaryObjectId);
        for (final zone in scr.zones) {
          for (final slot in zone.slots) {
            addObjectByRef(slot.businessObjectId);
          }
        }
      }
      for (final act in scr.actions) {
        for (final rRef in act.businessRuleIds) {
          addRuleByRef(rRef);
        }
        if (act.eventStormStepRef.trim().isNotEmpty) {
          esStepRefs.add(act.eventStormStepRef.trim().toLowerCase());
        }
        if (act.targetRouteId.trim().isNotEmpty) {
          routeIds.add(act.targetRouteId.trim().toLowerCase());
        }
      }
      for (final rRef in scr.states.readOnlyRuleIds) {
        addRuleByRef(rRef);
      }
    }

    void addScreenByRef(String rawRef) {
      final norm = stripFeatPrefix(rawRef);
      if (norm.isEmpty) return;
      for (final scr in feature.uxSpec.screens) {
        if (scr.id.trim().toLowerCase() == norm ||
            (scr.code.trim().isNotEmpty &&
                scr.code.trim().toLowerCase() == norm) ||
            scr.name.trim().toLowerCase() == norm) {
          addScreen(scr);
          return;
        }
      }
    }

    bool matchesScreenRef(String rawRef) {
      if (screenKeys.isEmpty) return false;
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return false;
      return screenKeys.contains(norm) ||
          screenKeys.contains(stripFeatPrefix(norm));
    }

    final matchedJourneysById = <String, UxJourneySpec>{};
    final journeyKeys = <String>{};

    void addJourney(UxJourneySpec jrn) {
      if (matchedJourneysById.containsKey(jrn.id)) return;
      matchedJourneysById[jrn.id] = jrn;
      journeyKeys.add(jrn.id.trim().toLowerCase());
      if (jrn.code.trim().isNotEmpty) {
        journeyKeys.add(jrn.code.trim().toLowerCase());
      }
      for (final step in jrn.steps) {
        if (step.targetRouteId.trim().isNotEmpty) {
          routeIds.add(step.targetRouteId.trim().toLowerCase());
        }
      }
    }

    void addJourneyByRef(String rawRef) {
      final norm = stripFeatPrefix(rawRef);
      if (norm.isEmpty) return;
      for (final jrn in feature.uxSpec.journeys) {
        if (jrn.id.trim().toLowerCase() == norm ||
            (jrn.code.trim().isNotEmpty &&
                jrn.code.trim().toLowerCase() == norm) ||
            jrn.name.trim().toLowerCase() == norm) {
          addJourney(jrn);
          return;
        }
      }
    }

    bool matchesJourneyRef(String rawRef) {
      if (journeyKeys.isEmpty) return false;
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return false;
      return journeyKeys.contains(norm) ||
          journeyKeys.contains(stripFeatPrefix(norm));
    }

    final matchedFixturesById = <String, QaFixtureSpec>{};
    final fixtureKeys = <String>{};

    void addFixture(QaFixtureSpec fix) {
      if (matchedFixturesById.containsKey(fix.id)) return;
      matchedFixturesById[fix.id] = fix;
      fixtureKeys.add(fix.id.trim().toLowerCase());
      if (fix.code.trim().isNotEmpty) {
        fixtureKeys.add(fix.code.trim().toLowerCase());
      }
      if (!hasExplicitObjs) {
        addObjectByRef(fix.businessObjectId);
      }
      for (final rRef in fix.businessRuleIds) {
        addRuleByRef(rRef);
      }
    }

    void addFixtureByRef(String rawRef) {
      final norm = stripFeatPrefix(rawRef);
      if (norm.isEmpty) return;
      for (final fix in feature.qaSpec.fixtures) {
        if (fix.id.trim().toLowerCase() == norm ||
            stripSlug(rawRef) == fix.id.trim().toLowerCase() ||
            (fix.code.trim().isNotEmpty &&
                fix.code.trim().toLowerCase() == norm) ||
            fix.name.trim().toLowerCase() == norm) {
          addFixture(fix);
          return;
        }
      }
    }

    bool matchesFixtureRef(String rawRef) {
      if (fixtureKeys.isEmpty) return false;
      final norm = rawRef.trim().toLowerCase();
      if (norm.isEmpty) return false;
      return fixtureKeys.contains(norm) ||
          fixtureKeys.contains(stripFeatPrefix(norm)) ||
          fixtureKeys.contains(stripSlug(norm));
    }

    // Graines directes UX Screens
    for (final scr in feature.uxSpec.screens) {
      final sId = scr.id.trim().toLowerCase();
      final sCode = scr.code.trim().toLowerCase();
      final sName = scr.name.trim().toLowerCase();
      final matched = resolved.uxScreens.any((entry) {
        if (!ownsEntry(entry.featureIds)) return false;
        final tId = entry.screen.id.trim().toLowerCase();
        final tCode = entry.screen.code.trim().toLowerCase();
        return tId == sId ||
            stripSlug(tId) == sId ||
            (sCode.isNotEmpty &&
                (tCode == sCode || stripFeatPrefix(tCode) == sCode)) ||
            entry.screen.name.trim().toLowerCase() == sName;
      });
      if (matched) {
        addScreen(scr);
        if (!hasExplicitReqs) {
          for (final rRef in scr.requirementIds) {
            addFuncReqByRef(rRef);
          }
        }
      }
    }

    // Graines directes BDD Features
    final matchedBddFeatureIds = <String>{};
    final matchedBddScenarioKeys = <String>{};
    for (final gf in feature.qaSpec.features) {
      final gfId = gf.id.trim().toLowerCase();
      final gfCode = gf.code.trim().toLowerCase();
      final gfTitle = gf.title.trim().toLowerCase();
      final matched = resolved.qaFeatures.any((entry) {
        if (!ownsEntry(entry.featureIds)) return false;
        final tId = entry.feature.id.trim().toLowerCase();
        final tCode = entry.feature.code.trim().toLowerCase();
        return tId == gfId ||
            stripSlug(tId) == gfId ||
            (gfCode.isNotEmpty &&
                (tCode == gfCode || stripFeatPrefix(tCode) == gfCode)) ||
            entry.feature.title.trim().toLowerCase() == gfTitle;
      });
      if (matched) {
        matchedBddFeatureIds.add(gf.id);
        for (final sc in gf.scenarios) {
          matchedBddScenarioKeys.add('${gf.id}:${sc.id}');
          if (!hasExplicitReqs) {
            for (final rRef in sc.requirementIds) {
              addFuncReqByRef(rRef);
            }
          }
          for (final rRef in sc.businessRuleIds) {
            addRuleByRef(rRef);
          }
          if (!hasExplicitScreens) {
            for (final sRef in sc.screenIds) {
              addScreenByRef(sRef);
            }
          }
          for (final jRef in sc.journeyIds) {
            addJourneyByRef(jRef);
          }
          for (final fixRef in sc.fixtureIds) {
            addFixtureByRef(fixRef);
          }
        }
      }
    }

    // Graines directes TDD Suites
    final matchedTddSuiteIds = <String>{};
    final matchedTddCaseKeys = <String>{};
    for (final suite in feature.qaSpec.tddSuites) {
      final suId = suite.id.trim().toLowerCase();
      final suCode = suite.code.trim().toLowerCase();
      final suName = suite.name.trim().toLowerCase();
      final matched = resolved.tddSuites.any((entry) {
        if (!ownsEntry(entry.featureIds)) return false;
        final tId = entry.suite.id.trim().toLowerCase();
        final tCode = entry.suite.code.trim().toLowerCase();
        return tId == suId ||
            stripSlug(tId) == suId ||
            (suCode.isNotEmpty &&
                (tCode == suCode || stripFeatPrefix(tCode) == suCode)) ||
            entry.suite.name.trim().toLowerCase() == suName;
      });
      if (matched) {
        matchedTddSuiteIds.add(suite.id);
        if (!hasExplicitObjs) {
          addObjectByRef(suite.targetObjectId);
        }
        for (final tc in suite.cases) {
          matchedTddCaseKeys.add('${suite.id}:${tc.id}');
          if (!hasExplicitReqs) {
            for (final rRef in tc.requirementIds) {
              addFuncReqByRef(rRef);
            }
          }
          for (final rRef in tc.businessRuleIds) {
            addRuleByRef(rRef);
          }
          if (!hasExplicitScreens) {
            for (final sRef in tc.screenIds) {
              addScreenByRef(sRef);
            }
          }
          addFixtureByRef(tc.fixtureId);
        }
      }
    }

    // 2. Fermeture transitive en 2 passes sur les ateliers de la feature
    final matchedUxDocsById = <String, UxDocumentSpec>{};
    final matchedImpactIds = <String>{
      for (final entry in resolved.impactFindings)
        if (entry.feature.id == feature.id) entry.finding.id,
    };

    for (var pass = 0; pass < 2; pass++) {
      // Example Mapping -> objets, règles, fixtures
      for (final story in feature.exampleMappings) {
        final storyMatchesWhole =
            story.requirementIds.any(matchesReqRef) ||
            matchesObjRef(story.targetObjectId);
        for (final rule in story.rules) {
          final ruleMatches =
              storyMatchesWhole ||
              rule.targetObjectIds.any(matchesObjRef) ||
              matchesRuleRef(rule.linkedRuleId);
          if (!ruleMatches) continue;
          if (!hasExplicitObjs) {
            addObjectByRef(story.targetObjectId);
            for (final oRef in rule.targetObjectIds) {
              addObjectByRef(oRef);
            }
          }
          addRuleByRef(rule.linkedRuleId);
          for (final ex in rule.examples) {
            addFixtureByRef(ex.linkedFixtureId);
          }
        }
      }

      // UX Écrans (si non restreints explicitement par uxScreenIds)
      if (!hasExplicitScreens) {
        for (final scr in feature.uxSpec.screens) {
          final matches =
              scr.requirementIds.any(matchesReqRef) ||
              matchesObjRef(scr.primaryObjectId) ||
              scr.zones.any(
                (z) => z.slots.any((sl) => matchesObjRef(sl.businessObjectId)),
              ) ||
              scr.actions.any((a) => a.businessRuleIds.any(matchesRuleRef)) ||
              scr.states.readOnlyRuleIds.any(matchesRuleRef);
          if (matches) addScreen(scr);
        }
      }

      // UX Documents A4
      for (final doc in feature.uxSpec.documents) {
        final matches =
            doc.requirementIds.any(matchesReqRef) ||
            matchesObjRef(doc.primaryObjectId) ||
            doc.businessRuleIds.any(matchesRuleRef) ||
            (doc.routeId.trim().isNotEmpty &&
                routeIds.contains(doc.routeId.trim().toLowerCase()));
        if (matches) {
          matchedUxDocsById[doc.id] = doc;
          if (doc.routeId.trim().isNotEmpty) {
            routeIds.add(doc.routeId.trim().toLowerCase());
          }
          if (!hasExplicitObjs) addObjectByRef(doc.primaryObjectId);
          for (final rRef in doc.businessRuleIds) {
            addRuleByRef(rRef);
          }
        }
      }

      // UX Parcours
      for (final jrn in feature.uxSpec.journeys) {
        final matches =
            jrn.requirementIds.any(matchesReqRef) ||
            matchesJourneyRef(jrn.id) ||
            jrn.steps.any(
              (st) =>
                  st.targetRouteId.trim().isNotEmpty &&
                  routeIds.contains(st.targetRouteId.trim().toLowerCase()),
            );
        if (matches) addJourney(jrn);
      }

      // Règles de gestion
      for (final rg in feature.businessRules) {
        final attrTargetsObj = rg.targetAttributes.any((attr) {
          final dotIdx = attr.indexOf('.');
          return dotIdx > 0 && matchesObjRef(attr.substring(0, dotIdx));
        });
        if (matchesRuleRef(rg.id) ||
            matchesRuleRef(rg.code) ||
            rg.targetObjectIds.any(matchesObjRef) ||
            attrTargetsObj) {
          addRule(rg);
        }
      }

      // Fixtures QA (uniquement si le lot n'est pas déjà restreint à des features BDD précises)
      if (!hasExplicitBdd) {
        for (final fix in feature.qaSpec.fixtures) {
          if (matchesFixtureRef(fix.id) ||
              matchesFixtureRef(fix.code) ||
              matchesObjRef(fix.businessObjectId) ||
              fix.businessRuleIds.any(matchesRuleRef)) {
            addFixture(fix);
          }
        }
      }

      // BDD Scénarios (si non restreints explicitement par qaFeatureIds)
      if (!hasExplicitBdd) {
        for (final gf in feature.qaSpec.features) {
          for (final sc in gf.scenarios) {
            final matches =
                sc.requirementIds.any(matchesReqRef) ||
                sc.businessRuleIds.any(matchesRuleRef) ||
                sc.screenIds.any(matchesScreenRef) ||
                sc.journeyIds.any(matchesJourneyRef) ||
                sc.fixtureIds.any(matchesFixtureRef);
            if (!matches) continue;
            matchedBddFeatureIds.add(gf.id);
            matchedBddScenarioKeys.add('${gf.id}:${sc.id}');
            for (final rRef in sc.businessRuleIds) {
              addRuleByRef(rRef);
            }
            for (final fixRef in sc.fixtureIds) {
              addFixtureByRef(fixRef);
            }
            if (!hasExplicitScreens) {
              for (final sRef in sc.screenIds) {
                addScreenByRef(sRef);
              }
            }
            for (final jRef in sc.journeyIds) {
              addJourneyByRef(jRef);
            }
          }
        }
      }

      // TDD Suites & Cas (si non restreints explicitement par tddSuiteIds)
      if (!hasExplicitTdd) {
        for (final suite in feature.qaSpec.tddSuites) {
          final suiteMatchesObj = matchesObjRef(suite.targetObjectId);
          for (final tc in suite.cases) {
            final matches =
                suiteMatchesObj ||
                tc.requirementIds.any(matchesReqRef) ||
                tc.businessRuleIds.any(matchesRuleRef) ||
                tc.screenIds.any(matchesScreenRef) ||
                matchesFixtureRef(tc.fixtureId);
            if (!matches) continue;
            matchedTddSuiteIds.add(suite.id);
            matchedTddCaseKeys.add('${suite.id}:${tc.id}');
            if (!hasExplicitObjs) addObjectByRef(suite.targetObjectId);
            for (final rRef in tc.businessRuleIds) {
              addRuleByRef(rRef);
            }
            addFixtureByRef(tc.fixtureId);
          }
          if (suiteMatchesObj && suite.cases.isEmpty) {
            matchedTddSuiteIds.add(suite.id);
          }
        }
      }

      // Analyse d'impact
      for (final finding in feature.impactAnalysis.findings) {
        if (finding.status == ImpactDecisionStatus.rejected) continue;
        final matchesByReq = finding.linkedRequirementIds.any(
          (ref) => matchesReqRef(ref) || matchesObjRef(ref),
        );
        final matchesByObj =
            finding.targetKind == ImpactTargetKind.businessObject &&
            (matchesObjRef(finding.targetId) ||
                matchesObjRef(finding.targetCode) ||
                matchesObjRef(finding.targetName));
        if (matchesByReq || matchesByObj) {
          matchedImpactIds.add(finding.id);
          if (!hasExplicitObjs &&
              finding.targetKind == ImpactTargetKind.businessObject) {
            addObjectByRef(finding.targetId);
            addObjectByRef(finding.targetName);
          }
        }
      }
    }

    // 3. Comptage final Example Mapping sur les stories/règles correspondantes
    var emStories = 0;
    var emRules = 0;
    var emExamples = 0;
    var emNominal = 0;
    var emBoundary = 0;
    var emError = 0;
    var emTransition = 0;
    var emPermission = 0;
    var emOpenQuestions = 0;
    final matchedExampleStories =
        <
          ({
            ExampleMapStory story,
            List<ExampleMapRule> rules,
            List<ExampleMapQuestion> openQuestions,
          })
        >[];

    for (final story in feature.exampleMappings) {
      final storyMatchesWhole =
          story.requirementIds.any(matchesReqRef) ||
          matchesObjRef(story.targetObjectId);
      final matchedStoryRules = storyMatchesWhole
          ? story.rules
          : [
              for (final rule in story.rules)
                if (rule.targetObjectIds.any(matchesObjRef) ||
                    matchesRuleRef(rule.linkedRuleId))
                  rule,
            ];
      if (!storyMatchesWhole && matchedStoryRules.isEmpty) continue;

      emStories++;
      emRules += matchedStoryRules.length;
      final openQs = storyMatchesWhole
          ? <ExampleMapQuestion>[
              for (final q in story.questions)
                if (!q.resolved) q,
            ]
          : <ExampleMapQuestion>[
              for (final q in story.questions)
                if (!q.resolved &&
                    (q.linkedObjectId.trim().isEmpty ||
                        matchesObjRef(q.linkedObjectId)))
                  q,
            ];
      emOpenQuestions += openQs.length;
      matchedExampleStories.add((
        story: story,
        rules: matchedStoryRules,
        openQuestions: openQs,
      ));
      for (final rule in matchedStoryRules) {
        for (final ex in rule.examples) {
          emExamples++;
          switch (ex.kind) {
            case ExampleMapExampleKind.nominal:
              emNominal++;
            case ExampleMapExampleKind.boundary:
              emBoundary++;
            case ExampleMapExampleKind.error:
              emError++;
            case ExampleMapExampleKind.stateTransition:
              emTransition++;
            case ExampleMapExampleKind.permission:
              emPermission++;
          }
        }
      }
    }

    // 4. Comptage final Event Storming filtré par agrégats, références écran ou backlog
    var esDocs = 0;
    var esSteps = 0;
    var esEvents = 0;
    var esPolicies = 0;
    var esHotspots = 0;
    var esOpenHotspots = 0;
    var esBlockerHotspots = 0;
    final externalSystems = <String>{};
    final externalSystemByNorm = <String, ({String id, String name})>{};
    final matchedEsRefs = <String>{};
    final matchedEventStormFlows =
        <({EventStormDocument doc, List<EventStormStep> steps})>[];

    void recordExternalSystem(String id, String name) {
      final cleanName = name.trim();
      if (cleanName.isEmpty) return;
      final norm = cleanName.toLowerCase();
      externalSystems.add(norm);
      externalSystemByNorm.putIfAbsent(
        norm,
        () => (id: id.trim(), name: cleanName),
      );
    }

    bool stepMatches(EventStormDocument doc, EventStormStep step) {
      final docKey = doc.id.trim().toLowerCase();
      if (esStepRefs.contains('$docKey#${step.step}') ||
          esStepRefs.contains('${docKey}_$featSlug#${step.step}')) {
        return true;
      }
      if (step.aggregate.trim().isNotEmpty) {
        final aggItem = doc.catalog.findAggregate(step.aggregate);
        final aggName = aggItem?.name ?? step.aggregate;
        if (matchesObjRef(step.aggregate) || matchesObjRef(aggName)) {
          return true;
        }
      }
      final backlog = step.backlog;
      if (backlog != null &&
          (matchesReqRef(backlog.story) || matchesReqRef(backlog.epic))) {
        return true;
      }
      return false;
    }

    for (final doc in feature.eventStorming.documents) {
      final matchedDocSteps = <EventStormStep>[];
      for (final step in doc.flow) {
        if (!stepMatches(doc, step)) continue;
        matchedDocSteps.add(step);
        esSteps++;
        esEvents += step.emittedEvents.length;
        for (final ev in step.emittedEvents) {
          if (ev.id.trim().isNotEmpty) {
            matchedEsRefs.add(ev.id.trim().toLowerCase());
          }
        }
        if (step.aggregate.trim().isNotEmpty) {
          final aggItem = doc.catalog.findAggregate(step.aggregate);
          if (aggItem != null && aggItem.id.trim().isNotEmpty) {
            matchedEsRefs.add(aggItem.id.trim().toLowerCase());
          }
          matchedEsRefs.add(step.aggregate.trim().toLowerCase());
        }
        if (step.policy != null) esPolicies++;
        esHotspots += step.hotspots.length;
        esOpenHotspots += step.openHotspotCount;
        for (final h in step.hotspots) {
          if (h.severity == EventStormHotspotSeverity.blocker && h.isOpen) {
            esBlockerHotspots++;
          }
        }
        if (step.externalSystem.trim().isNotEmpty) {
          final extItem = doc.catalog.findExternalSystem(step.externalSystem);
          if (extItem != null && extItem.id.trim().isNotEmpty) {
            matchedEsRefs.add(extItem.id.trim().toLowerCase());
          }
          matchedEsRefs.add(step.externalSystem.trim().toLowerCase());
          recordExternalSystem(
            extItem?.id ?? '',
            extItem?.name ?? step.externalSystem,
          );
        }
      }
      if (matchedDocSteps.isNotEmpty) {
        esDocs++;
        matchedEventStormFlows.add((doc: doc, steps: matchedDocSteps));
      }
    }

    // Si le lot couvre 100 % des exigences fonctionnelles de la feature (sans
    // restriction par objet/écran/BDD/TDD) et que l'Event Storming de la feature
    // n'est relié à aucun agrégat d'objet métier, on inclut les flux de cette feature.
    final coversAllFeatureFuncReqs =
        hasExplicitReqs &&
        !hasExplicitObjs &&
        !hasExplicitScreens &&
        !hasExplicitBdd &&
        !hasExplicitTdd &&
        feature.cahierDesCharges.functionalRequirements.isNotEmpty &&
        directFuncReqs.length ==
            feature.cahierDesCharges.functionalRequirements.length;
    if (coversAllFeatureFuncReqs &&
        esSteps == 0 &&
        feature.eventStorming.totalStepCount > 0 &&
        !_eventStormingHasObjectLinkedAggregates(feature)) {
      final es = feature.eventStorming;
      esDocs = es.documents.length;
      esSteps = es.totalStepCount;
      esEvents = es.totalEventCount;
      esPolicies = es.totalPolicyCount;
      esHotspots = es.totalHotspotCount;
      esOpenHotspots = es.openHotspotCount;
      for (final doc in es.documents) {
        if (doc.flow.isNotEmpty) {
          matchedEventStormFlows.add((doc: doc, steps: doc.flow));
        }
        for (final ext in doc.catalog.externalSystems) {
          if (ext.name.trim().isNotEmpty) {
            recordExternalSystem(ext.id, ext.name);
            if (ext.id.trim().isNotEmpty) {
              matchedEsRefs.add(ext.id.trim().toLowerCase());
            }
          }
        }
        for (final h in doc.allHotspots) {
          if (h.hotspot.severity == EventStormHotspotSeverity.blocker &&
              h.hotspot.isOpen) {
            esBlockerHotspots++;
          }
        }
      }
    }

    // Rattache également les constats d'impact référençant un agrégat, événement
    // ou système externe Event Storming effectivement mobilisé par ce lot.
    if (matchedEsRefs.isNotEmpty) {
      for (final finding in feature.impactAnalysis.findings) {
        if (finding.status == ImpactDecisionStatus.rejected) continue;
        if (matchedImpactIds.contains(finding.id)) continue;
        final matchesEsRef = finding.linkedRequirementIds.any((ref) {
          final norm = ref.trim().toLowerCase();
          return norm.isNotEmpty &&
              (matchedEsRefs.contains(norm) ||
                  matchedEsRefs.contains(stripFeatPrefix(norm)));
        });
        if (matchesEsRef) {
          matchedImpactIds.add(finding.id);
        }
      }
    }

    final matchedImpactFindings = <ImpactFindingSpec>[];
    final inheritedImpactFindings = <ImpactFindingSpec>[];
    for (final finding in feature.impactAnalysis.findings) {
      if (finding.status == ImpactDecisionStatus.rejected) continue;
      if (matchedImpactIds.contains(finding.id)) {
        matchedImpactFindings.add(finding);
      } else if (finding.linkedRequirementIds.isEmpty &&
          finding.targetKind != ImpactTargetKind.businessObject) {
        inheritedImpactFindings.add(finding);
      }
    }

    // 5. Comptage final UX Routes & Actions
    var uxActions = 0;
    for (final scr in matchedScreensById.values) {
      uxActions += scr.actions.length;
    }
    final uxRoutes = feature.uxSpec.navigation.routes
        .where((r) => routeIds.contains(r.id.trim().toLowerCase()))
        .length;

    // 6. Comptage final TDD couches critiques
    var tddFormulaOrStateSuites = 0;
    for (final suite in feature.qaSpec.tddSuites) {
      if (!matchedTddSuiteIds.contains(suite.id)) continue;
      if (suite.layer == TddTargetLayer.calculationFormula ||
          suite.layer == TddTargetLayer.stateMachine) {
        tddFormulaOrStateSuites++;
      }
    }

    final enfCriticalCount = directEnfs
        .where(WbsComplexityAxes._isCriticalEnf)
        .length;

    final isEmptyBeyondDirectReqs =
        esSteps == 0 &&
        matchedRulesById.isEmpty &&
        emStories == 0 &&
        matchedObjectsById.isEmpty &&
        matchedScreensById.isEmpty &&
        matchedJourneysById.isEmpty &&
        matchedUxDocsById.isEmpty &&
        matchedBddScenarioKeys.isEmpty &&
        matchedBddFeatureIds.isEmpty &&
        matchedTddSuiteIds.isEmpty &&
        matchedTddCaseKeys.isEmpty &&
        matchedImpactIds.isEmpty;

    final bddFeatureList =
        <({GherkinFeatureSpec feature, List<GherkinScenarioSpec> scenarios})>[
          for (final gf in feature.qaSpec.features)
            if (matchedBddFeatureIds.contains(gf.id))
              (
                feature: gf,
                scenarios: [
                  for (final sc in gf.scenarios)
                    if (matchedBddScenarioKeys.contains('${gf.id}:${sc.id}'))
                      sc,
                ],
              ),
        ];

    final tddSuiteList =
        <({TddTestSuiteSpec suite, List<TddTestCaseSpec> cases})>[
          for (final suite in feature.qaSpec.tddSuites)
            if (matchedTddSuiteIds.contains(suite.id))
              (
                suite: suite,
                cases: [
                  for (final tc in suite.cases)
                    if (matchedTddCaseKeys.contains('${suite.id}:${tc.id}')) tc,
                ],
              ),
        ];

    return _FeatureDependencySlice(
      esDocs: esDocs,
      esSteps: esSteps,
      esEvents: esEvents,
      esPolicies: esPolicies,
      esHotspots: esHotspots,
      esOpenHotspots: esOpenHotspots,
      esBlockerHotspots: esBlockerHotspots,
      externalSystems: externalSystems,
      externalSystemEntries: externalSystemByNorm.values.toList(
        growable: false,
      ),
      eventStormFlows: matchedEventStormFlows,
      rules: matchedRulesById.values.toList(growable: false),
      emStories: emStories,
      emRules: emRules,
      emExamples: emExamples,
      emNominal: emNominal,
      emBoundary: emBoundary,
      emError: emError,
      emTransition: emTransition,
      emPermission: emPermission,
      emOpenQuestions: emOpenQuestions,
      exampleStories: matchedExampleStories,
      objects: matchedObjectsById.values.toList(growable: false),
      uxJourneys: matchedJourneysById.length,
      uxRoutes: uxRoutes,
      uxScreens: matchedScreensById.length,
      uxDocs: matchedUxDocsById.length,
      uxActions: uxActions,
      uxScreenList: matchedScreensById.values.toList(growable: false),
      uxJourneyList: matchedJourneysById.values.toList(growable: false),
      uxDocumentList: matchedUxDocsById.values.toList(growable: false),
      bddFeatures: matchedBddFeatureIds.length,
      bddScenarios: matchedBddScenarioKeys.length,
      bddFixtures: matchedFixturesById.length,
      bddFeatureList: bddFeatureList,
      tddSuites: matchedTddSuiteIds.length,
      tddCases: matchedTddCaseKeys.length,
      tddFormulaOrStateSuites: tddFormulaOrStateSuites,
      tddSuiteList: tddSuiteList,
      impactFindings: matchedImpactIds.length,
      matchedImpactFindings: matchedImpactFindings,
      inheritedImpactFindings: inheritedImpactFindings,
      enfCount: directEnfs.length,
      enfCriticalCount: enfCriticalCount,
      isEmptyBeyondDirectReqs: isEmptyBeyondDirectReqs,
    );
  }

  static bool _eventStormingHasObjectLinkedAggregates(SpecFeatureSpec f) {
    if (f.businessObjects.isEmpty) return false;
    final allObjKeys = <String>{
      for (final bo in f.businessObjects) ...[
        _normalizeNameKey(bo.id),
        _normalizeNameKey(bo.technicalName),
        _normalizeNameKey(bo.name),
      ],
    }..remove('');
    if (allObjKeys.isEmpty) return false;
    for (final doc in f.eventStorming.documents) {
      for (final step in doc.flow) {
        if (step.aggregate.trim().isEmpty) continue;
        final aggName =
            doc.catalog.findAggregate(step.aggregate)?.name ?? step.aggregate;
        if (allObjKeys.contains(_normalizeNameKey(step.aggregate)) ||
            allObjKeys.contains(_normalizeNameKey(aggName))) {
          return true;
        }
      }
    }
    return false;
  }

  static String _normalizeNameKey(String raw) {
    final lower = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceFirst(RegExp(r'^(agg|obj)[_-]'), '');
    return lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}

class _ComplexityAxisTile extends StatelessWidget {
  const _ComplexityAxisTile({required this.card, required this.colors});

  final WbsComplexityAxisCardData card;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEmpty = card.level == WbsComplexityLevel.none;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isEmpty
            ? colors.surfaceContainerLow.withValues(alpha: 0.5)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: isEmpty ? 0.45 : 0.85),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                card.icon,
                size: 14,
                color: isEmpty ? colors.onSurfaceVariant : colors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  card.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isEmpty ? colors.onSurfaceVariant : colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _DifficultyBadge(level: card.level, colors: colors),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            card.headline,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: isEmpty ? colors.onSurfaceVariant : colors.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            card.detail,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: colors.onSurfaceVariant,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _DifficultyBadge extends StatelessWidget {
  const _DifficultyBadge({
    required this.level,
    required this.colors,
    this.prefix = '',
  });

  final WbsComplexityLevel level;
  final ColorScheme colors;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (level) {
      WbsComplexityLevel.none => (
        colors.surfaceContainerHighest.withValues(alpha: 0.7),
        colors.onSurfaceVariant,
      ),
      WbsComplexityLevel.low => (
        colors.secondaryContainer.withValues(alpha: 0.75),
        colors.onSecondaryContainer,
      ),
      WbsComplexityLevel.moderate => (
        colors.primaryContainer.withValues(alpha: 0.75),
        colors.onPrimaryContainer,
      ),
      WbsComplexityLevel.high => (
        colors.tertiaryContainer.withValues(alpha: 0.9),
        colors.onTertiaryContainer,
      ),
      WbsComplexityLevel.veryHigh => (
        colors.errorContainer.withValues(alpha: 0.9),
        colors.onErrorContainer,
      ),
    };
    return _Pill(label: '$prefix${level.label}', bg: bg, fg: fg, bold: true);
  }
}

class _WbsSiImpactSection extends StatelessWidget {
  const _WbsSiImpactSection({required this.siImpact, required this.colors});

  final WbsSiImpactSummary siImpact;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final greenBg = (isDark ? Colors.green.shade900 : Colors.green.shade100)
        .withValues(alpha: isDark ? 0.55 : 0.85);
    final greenFg = isDark ? Colors.green.shade200 : Colors.green.shade900;

    return _SectionCard(
      key: const ValueKey('cost-wbs-detail-si-impact'),
      icon: Icons.account_tree_outlined,
      title: 'Impact sur le SI (${siImpact.scopeLabel})',
      colors: colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  siImpact.isEmpty
                      ? 'Aucun impact sur le SI (domaine applicatif, applicatif, capacité, objet métier existant ou système externe) n’est recensé sur ce périmètre.'
                      : siImpact.isDependencyScoped
                      ? 'Actifs du SI, connecteurs externes et points d’architecture impactés par les dépendances de ce lot WBS :'
                      : 'Actifs du SI, connecteurs externes et points d’architecture impactés sur ${siImpact.scopeLabel} :',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _SiImpactLevelBadge(
                level: siImpact.maxImpactLevel,
                prefix: 'Impact SI : ',
                colors: colors,
              ),
            ],
          ),
          if (!siImpact.isEmpty) ...[
            if (siImpact.assets.isNotEmpty ||
                siImpact.externalSystems.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final kind in ImpactTargetKind.values)
                    if (siImpact.countAssetsByKind(kind) > 0)
                      _Pill(
                        icon: _iconForImpactTargetKind(kind),
                        label:
                            '${siImpact.countAssetsByKind(kind)} ${siImpact.countAssetsByKind(kind) > 1 ? kind.pluralLabel : kind.label}',
                        bg: colors.secondaryContainer.withValues(alpha: 0.75),
                        fg: colors.onSecondaryContainer,
                      ),
                  if (siImpact.highImpactAssetCount > 0)
                    _Pill(
                      icon: Icons.priority_high_rounded,
                      label:
                          '${siImpact.highImpactAssetCount} impact(s) fort(s)',
                      bg: colors.errorContainer.withValues(alpha: 0.9),
                      fg: colors.onErrorContainer,
                      bold: true,
                    ),
                  if (siImpact.acceptedFindingsCount > 0)
                    _Pill(
                      icon: Icons.check_circle_outline_rounded,
                      label: '${siImpact.acceptedFindingsCount} validé(s)',
                      bg: greenBg,
                      fg: greenFg,
                    ),
                  if (siImpact.proposedFindingsCount > 0)
                    _Pill(
                      icon: Icons.pending_outlined,
                      label: '${siImpact.proposedFindingsCount} proposé(s)',
                      bg: colors.primaryContainer.withValues(alpha: 0.7),
                      fg: colors.onPrimaryContainer,
                    ),
                  if (siImpact.externalSystems.isNotEmpty)
                    _Pill(
                      icon: Icons.cable_outlined,
                      label:
                          '${siImpact.externalSystems.length} syst. externe(s)',
                      bg: colors.tertiaryContainer.withValues(alpha: 0.75),
                      fg: colors.onTertiaryContainer,
                    ),
                ],
              ),
            ],
            if (siImpact.assets.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final asset in siImpact.assets)
                _SiImpactedAssetRow(asset: asset, colors: colors),
            ],
            if (siImpact.externalSystems.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                key: const ValueKey('cost-wbs-detail-si-external-systems'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.7),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.cable_outlined,
                          size: 14,
                          color: colors.tertiary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Systèmes externes & connecteurs Event Storming (${siImpact.externalSystems.length})',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final ext in siImpact.externalSystems)
                          _Pill(
                            icon: Icons.cloud_sync_outlined,
                            label: _formatExternalSystemLabel(ext),
                            bg: colors.tertiaryContainer.withValues(
                              alpha: 0.65,
                            ),
                            fg: colors.onTertiaryContainer,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (siImpact.similarities.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.architecture_rounded,
                    size: 14,
                    color: colors.secondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Similitudes d’architecture (${siImpact.similarities.length})',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final entry in siImpact.similarities)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            entry.similarity.title,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          _Pill(
                            label: entry.similarity.category.label,
                            bg: colors.surfaceContainerHighest,
                            fg: colors.onSurfaceVariant,
                          ),
                          if (entry.similarity.sourceLabel.trim().isNotEmpty)
                            _Pill(
                              label: entry.similarity.sourceLabel.trim(),
                              bg: colors.secondaryContainer.withValues(
                                alpha: 0.65,
                              ),
                              fg: colors.onSecondaryContainer,
                            ),
                        ],
                      ),
                      if (entry.similarity.designRecommendation
                              .trim()
                              .isNotEmpty ||
                          entry.similarity.similarityDescription
                              .trim()
                              .isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          entry.similarity.designRecommendation
                                  .trim()
                                  .isNotEmpty
                              ? entry.similarity.designRecommendation.trim()
                              : entry.similarity.similarityDescription.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
            if (siImpact.risks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.errorContainer.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.error.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 14,
                          color: colors.error,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Risques & points de vigilance SI (${siImpact.risks.length})',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.error,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    for (final item in siImpact.risks)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '• ',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.error,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                item.risk,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  static String _formatExternalSystemLabel(WbsExternalSystemImpact ext) {
    final base =
        ext.id.isNotEmpty && ext.id.toLowerCase() != ext.name.toLowerCase()
        ? '${ext.name} (${ext.id})'
        : ext.name;
    if (ext.featureCodes.length > 1) {
      return '$base · ${ext.featureCodes.take(3).join(', ')}';
    }
    return base;
  }
}

class _SiImpactedAssetRow extends StatelessWidget {
  const _SiImpactedAssetRow({required this.asset, required this.colors});

  final WbsSiImpactedAsset asset;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final greenBg = (isDark ? Colors.green.shade900 : Colors.green.shade100)
        .withValues(alpha: isDark ? 0.55 : 0.85);
    final greenFg = isDark ? Colors.green.shade200 : Colors.green.shade900;

    final detailParts = <String>[
      if (asset.primaryProposedChanges.isNotEmpty)
        'Action : ${asset.primaryProposedChanges}',
      if (asset.primaryRationale.isNotEmpty &&
          asset.primaryRationale != asset.primaryProposedChanges)
        asset.primaryRationale,
    ];

    return Container(
      key: ValueKey('cost-wbs-detail-si-asset-${asset.assetKey}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: asset.maxImpactLevel == ImpactLevel.high
              ? colors.error.withValues(alpha: 0.45)
              : colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                _iconForImpactTargetKind(asset.targetKind),
                size: 14,
                color: colors.primary,
              ),
              Text(
                asset.targetName,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (asset.targetCode.isNotEmpty &&
                  asset.targetCode.toLowerCase() !=
                      asset.targetName.toLowerCase())
                Text(
                  '(${asset.targetCode})',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              _Pill(
                label: asset.targetKind.label,
                bg: colors.surfaceContainerHighest,
                fg: colors.onSurfaceVariant,
              ),
              if (asset.targetDomainName.isNotEmpty &&
                  asset.targetKind != ImpactTargetKind.domain)
                _Pill(
                  label: asset.targetDomainName,
                  bg: colors.surfaceContainerHighest.withValues(alpha: 0.7),
                  fg: colors.onSurfaceVariant,
                ),
              _SiImpactLevelBadge(
                level: asset.maxImpactLevel,
                prefix: 'Impact ',
                colors: colors,
              ),
              for (final action in asset.actionTypes)
                _Pill(
                  label: action.label,
                  bg: colors.primaryContainer.withValues(alpha: 0.7),
                  fg: colors.onPrimaryContainer,
                ),
              _Pill(
                label: asset.hasAccepted ? 'Validé' : 'Proposé',
                bg: asset.hasAccepted
                    ? greenBg
                    : colors.surfaceContainerHighest.withValues(alpha: 0.75),
                fg: asset.hasAccepted ? greenFg : colors.onSurfaceVariant,
              ),
              if (!asset.isDirectlyLinked && asset.featureCodes.isNotEmpty)
                _Pill(
                  label: 'Périmètre ${asset.featureCodes.take(2).join(', ')}',
                  bg: colors.secondaryContainer.withValues(alpha: 0.65),
                  fg: colors.onSecondaryContainer,
                )
              else if (asset.featureCodes.length > 1)
                _Pill(
                  label: asset.featureCodes.take(3).join(', '),
                  bg: colors.secondaryContainer.withValues(alpha: 0.65),
                  fg: colors.onSecondaryContainer,
                ),
            ],
          ),
          if (detailParts.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              detailParts.join(' · '),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SiImpactLevelBadge extends StatelessWidget {
  const _SiImpactLevelBadge({
    required this.level,
    required this.colors,
    this.prefix = '',
  });

  final ImpactLevel? level;
  final ColorScheme colors;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (level) {
      null => (
        'Aucun impact',
        colors.surfaceContainerHighest.withValues(alpha: 0.7),
        colors.onSurfaceVariant,
      ),
      ImpactLevel.low => (
        '$prefix${ImpactLevel.low.label}',
        colors.secondaryContainer.withValues(alpha: 0.8),
        colors.onSecondaryContainer,
      ),
      ImpactLevel.medium => (
        '$prefix${ImpactLevel.medium.label}',
        colors.tertiaryContainer.withValues(alpha: 0.9),
        colors.onTertiaryContainer,
      ),
      ImpactLevel.high => (
        '$prefix${ImpactLevel.high.label}',
        colors.errorContainer.withValues(alpha: 0.9),
        colors.onErrorContainer,
      ),
    };
    return _Pill(label: label, bg: bg, fg: fg, bold: true);
  }
}

IconData _iconForImpactTargetKind(ImpactTargetKind kind) => switch (kind) {
  ImpactTargetKind.domain => Icons.domain_rounded,
  ImpactTargetKind.service => Icons.dns_outlined,
  ImpactTargetKind.capability => Icons.extension_outlined,
  ImpactTargetKind.businessObject => Icons.hub_outlined,
};

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.bg,
    required this.fg,
    this.icon,
    this.bold = false,
  });

  final String label;
  final Color bg;
  final Color fg;
  final IconData? icon;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
