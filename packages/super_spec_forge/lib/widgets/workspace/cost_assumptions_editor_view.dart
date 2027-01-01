/// Atelier de l'étape Coûts 1 : Équipe, Grille TJM, Abaques T-shirt PERT et Accélération IA ([CostAssumptionsEditorView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/cost/cost_forge_spec.dart';
import '../../models/cost/cost_forge_stage.dart';
import '../../models/cost/cost_wbs_item_spec.dart';
import '../../models/enterprise_rate_card.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/cost_calculator.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/spec_forge_controller.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../commit_on_release_slider.dart';
import '../spec_forge_prism_scope.dart';
import 'cost_calculation_help_dialog.dart';

/// Éditeur de l'étape 1 du wizard d'estimation de coût IT : devise, mode de delivery,
/// grille des profils TJM, abaques T-shirt PERT, ratios transverses et simulateur d'accélération IA.
class CostAssumptionsEditorView extends StatefulWidget {
  /// Crée la vue d'édition des hypothèses et de la grille TJM du projet.
  const CostAssumptionsEditorView({
    required this.controller,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  static String _formatPresetDays(double value) =>
      value == value.roundToDouble()
          ? value.toStringAsFixed(1)
          : value.toString();

  @override
  State<CostAssumptionsEditorView> createState() =>
      _CostAssumptionsEditorViewState();
}

class _CostAssumptionsEditorViewState extends State<CostAssumptionsEditorView> {
  bool _onlyPendingModeration = false;

  SpecForgeController get controller => widget.controller;

  bool get _canEdit => SpecForgePrismScope.of(context).canEdit;

  ValueChanged<T>? _edit<T>(ValueChanged<T> action) =>
      _canEdit ? action : null;

  @override
  Widget build(BuildContext context) {
    final rawProject = controller.project;
    final project = controller.effectiveCostProject;
    if (rawProject == null || project == null) return const SizedBox.shrink();
    final moderation = projectPrunedModeration(rawProject);
    final effectiveOnlyPending =
        _onlyPendingModeration &&
        moderation.pendingCountForKinds(
              ProjectWizardModerationTracker.costProfilesKinds,
            ) >
            0;

    final spec = project.costSpec;
    final summary = CostCalculator.compute(spec);
    final avgRate = EnterpriseRateCard(
      currency: spec.currency,
      hoursPerDay: spec.hoursPerDay,
      defaultDeliveryMode: spec.deliveryMode,
      profiles: spec.profiles,
      tshirtPresets: spec.tshirtPresets,
      transverseRatios: spec.transverseRatios,
      aiProductivity: spec.aiProductivity,
    ).averageDailyRate(spec.deliveryMode);

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canEdit = _canEdit;

    return SingleChildScrollView(
      key: const ValueKey('cost-assumptions-editor-view'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Équipe, Grille TJM & Hypothèses FinOps',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  const CostCalculationHelpButton(
                    stage: CostForgeStage.rateCardAssumptions,
                  ),
                  if (canEdit) OutlinedButton.icon(
                    key: const ValueKey('cost-import-enterprise-rates-btn'),
                    onPressed: () async {
                      final changed =
                          await controller.applyEnterpriseRateCardToProject();
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(
                          content: Text(
                            changed
                                ? 'Grille TJM d’entreprise appliquée au projet / évolution.'
                                : 'Le projet / évolution utilise déjà la grille TJM d’entreprise.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: const Text('Importer Grille Entreprise'),
                  ),
                  if (canEdit) FilledButton.tonalIcon(
                    key: const ValueKey('cost-promote-enterprise-rates-btn'),
                    onPressed: () async {
                      await controller.promoteProjectRateCardToEnterprise();
                      if (!context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Grille du projet / évolution enregistrée comme standard Entreprise.',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.upload_rounded, size: 16),
                    label: const Text('Sauver en Grille Entreprise'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricBadgeCard(
                label: 'TJM moyen (${spec.deliveryMode.label})',
                value: CostCalculator.formatAmount(avgRate, spec.currency),
                subtitle: '${spec.profiles.length} profils · ${spec.hoursPerDay} h/j',
                icon: Icons.badge_outlined,
                colors: colors,
              ),
              _MetricBadgeCard(
                label: 'Charge Build Cible',
                value: CostCalculator.formatDays(
                  summary.fullLot.effectiveTotalDays,
                ),
                subtitle: CostCalculator.formatAmount(
                  summary.fullLot.effectiveTotalCost,
                  spec.currency,
                ),
                icon: Icons.work_outline_rounded,
                colors: colors,
              ),
              _MetricBadgeCard(
                label: 'Gain Accélération IA',
                value: spec.aiProductivity.enabled
                    ? '-${CostCalculator.formatDays(summary.fullLot.aiSavedDays)}'
                    : 'Désactivé',
                subtitle: spec.aiProductivity.enabled
                    ? 'Économie : ${CostCalculator.formatAmount(summary.fullLot.aiSavedCost, spec.currency)}'
                    : 'Mode ingénierie classique',
                icon: Icons.bolt_rounded,
                colors: colors,
                highlight: spec.aiProductivity.enabled &&
                    summary.fullLot.aiSavedCost > 0,
              ),
            ],
          ),
          const SizedBox(height: 18),
          _buildGeneralSettingsCard(context, spec, theme, colors),
          const SizedBox(height: 16),
          _buildAiProductivityCard(context, spec, theme, colors),
          const SizedBox(height: 16),
          _buildProfilesCard(
            context,
            spec,
            theme,
            colors,
            moderation,
            effectiveOnlyPending,
          ),
          const SizedBox(height: 16),
          _buildPresetsAndRatiosCard(context, spec, theme, colors),
        ],
      ),
    );
  }

  Widget _buildGeneralSettingsCard(
    BuildContext context,
    CostForgeSpec spec,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Paramètres contractuels & volumétrie',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<CostCurrency>(
                    key: const ValueKey('cost-currency-dropdown'),
                    initialValue: spec.currency,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Devise',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final c in CostCurrency.values)
                        DropdownMenuItem(
                          value: c,
                          child: Text(
                            c.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _edit((CostCurrency? next) {
                      if (next != null) {
                        controller.updateCostSpec(spec.copyWith(currency: next));
                      }
                    }),
                  ),
                ),
                SizedBox(
                  width: 250,
                  child: DropdownButtonFormField<CostDeliveryMode>(
                    key: const ValueKey('cost-delivery-mode-dropdown'),
                    initialValue: spec.deliveryMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Mode de réalisation',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final m in CostDeliveryMode.values)
                        DropdownMenuItem(
                          value: m,
                          child: Text(
                            m.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _edit((CostDeliveryMode? next) {
                      if (next != null) {
                        controller.updateCostSpec(
                          spec.copyWith(deliveryMode: next),
                        );
                      }
                    }),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Heures/jour :', style: theme.textTheme.bodyMedium),
                    for (final h in const <double>[7.0, 7.5, 8.0])
                      ChoiceChip(
                        label: Text('${h.toStringAsFixed(1)} h'),
                        selected: (spec.hoursPerDay - h).abs() < 0.05,
                        onSelected: _edit((_) => controller.updateCostSpec(
                          spec.copyWith(hoursPerDay: h),
                        )),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Cible utilisateurs :', style: theme.textTheme.bodyMedium),
                    for (final u in const <int>[100, 1000, 10000, 50000])
                      ChoiceChip(
                        label: Text('$u'),
                        selected: spec.targetUsersCount == u,
                        onSelected: _edit((_) => controller.updateCostSpec(
                          spec.copyWith(targetUsersCount: u),
                        )),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiProductivityCard(
    BuildContext context,
    CostForgeSpec spec,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final ai = spec.aiProductivity;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Simulateur d’accélération d’ingénierie assistée par IA',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Switch(
                  key: const ValueKey('cost-ai-boost-switch'),
                  value: ai.enabled,
                  onChanged: _edit((val) => controller.updateCostSpec(
                    spec.copyWith(aiProductivity: ai.copyWith(enabled: val)),
                  )),
                ),
              ],
            ),
            if (ai.enabled) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _GainSliderTile(
                    label: 'Backend & Métier',
                    value: ai.backendGainPct,
                    onChanged: _edit((v) => controller.updateCostSpec(
                      spec.copyWith(
                        aiProductivity: ai.copyWith(backendGainPct: v),
                      ),
                    )),
                  ),
                  _GainSliderTile(
                    label: 'Frontend & UX',
                    value: ai.frontendUxGainPct,
                    onChanged: _edit((v) => controller.updateCostSpec(
                      spec.copyWith(
                        aiProductivity: ai.copyWith(frontendUxGainPct: v),
                      ),
                    )),
                  ),
                  _GainSliderTile(
                    label: 'Data & Intégrations',
                    value: ai.dataIntegrationGainPct,
                    onChanged: _edit((v) => controller.updateCostSpec(
                      spec.copyWith(
                        aiProductivity: ai.copyWith(dataIntegrationGainPct: v),
                      ),
                    )),
                  ),
                  _GainSliderTile(
                    label: 'QA / BDD & Tests',
                    value: ai.qaTestingGainPct,
                    onChanged: _edit((v) => controller.updateCostSpec(
                      spec.copyWith(
                        aiProductivity: ai.copyWith(qaTestingGainPct: v),
                      ),
                    )),
                  ),
                  _GainSliderTile(
                    label: 'DevSecOps & Cloud',
                    value: ai.devSecOpsGainPct,
                    onChanged: _edit((v) => controller.updateCostSpec(
                      spec.copyWith(
                        aiProductivity: ai.copyWith(devSecOpsGainPct: v),
                      ),
                    )),
                  ),
                  _GainSliderTile(
                    label: 'Pilotage & Specs',
                    value: ai.pmSpecsGainPct,
                    onChanged: _edit((v) => controller.updateCostSpec(
                      spec.copyWith(
                        aiProductivity: ai.copyWith(pmSpecsGainPct: v),
                      ),
                    )),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProfilesCard(
    BuildContext context,
    CostForgeSpec spec,
    ThemeData theme,
    ColorScheme colors,
    ReverseSpecModerationRegistry moderation,
    bool effectiveOnlyPending,
  ) {
    final canEdit = _canEdit;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Grille des profils & TJM (${spec.profiles.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (canEdit) FilledButton.tonalIcon(
                  key: const ValueKey('cost-add-profile-btn'),
                  onPressed: () => _showProfileDialog(context, spec),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Ajouter un profil'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ProjectModerationBanner(
              bannerKey: const ValueKey('cost-profiles-moderation-banner'),
              controller: controller,
              kinds: ProjectWizardModerationTracker.costProfilesKinds,
              onlyPendingFilter: effectiveOnlyPending,
              onToggleOnlyPending: (v) =>
                  setState(() => _onlyPendingModeration = v),
              padding: const EdgeInsets.only(bottom: 10),
            ),
            for (final profile in spec.profiles)
              if (!effectiveOnlyPending ||
                  moderation.hasPendingFor(
                    ReverseSpecArtifactKind.costProfile,
                    profile.id,
                  ))
                Builder(
                  builder: (context) {
                    final modStyle = moderationCardDecoration(
                      moderation.entryFor(
                        ReverseSpecArtifactKind.costProfile,
                        profile.id,
                      ),
                      colors,
                    );
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: modStyle.cardBorder != null
                          ? BoxDecoration(
                              color: modStyle.cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: modStyle.cardBorder!,
                                width: modStyle.borderWidth,
                              ),
                            )
                          : null,
                      child: ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                        ),
                        leading: Chip(
                          label: Text(profile.code),
                          visualDensity: VisualDensity.compact,
                        ),
                        title: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SpecChatFocusToggle(itemId: profile.id),
                            Text(
                              '${profile.name} (${profile.seniority})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            ProjectModerationBadge(
                              controller: controller,
                              kind: ReverseSpecArtifactKind.costProfile,
                              artifactId: profile.id,
                              registry: moderation,
                            ),
                          ],
                        ),
                        subtitle: Text(
                          '${profile.discipline.label} · Interne : ${CostCalculator.formatAmount(profile.internalDailyRate, spec.currency)} · ESN : ${CostCalculator.formatAmount(profile.externalDailyRate, spec.currency)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Actif : ${CostCalculator.formatAmount(profile.effectiveDailyRate(spec.deliveryMode), spec.currency)}/j',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (canEdit) IconButton(
                              tooltip: 'Modifier le profil',
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _showProfileDialog(
                                context,
                                spec,
                                existing: profile,
                              ),
                            ),
                            if (canEdit && spec.profiles.length > 1)
                              IconButton(
                                tooltip: 'Supprimer le profil',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                                onPressed: () {
                                  final next = spec.profiles
                                      .where((p) => p.id != profile.id)
                                      .toList();
                                  controller.updateCostSpec(
                                    spec.copyWith(profiles: next),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildPresetsAndRatiosCard(
    BuildContext context,
    CostForgeSpec spec,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final canEdit = _canEdit;
    final r = spec.transverseRatios;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ratios transverses & Abaques T-shirt (jours/homme PERT)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                _GainSliderTile(
                  label: 'Pilotage / Chefferie',
                  value: r.projectManagementPct,
                  max: 50,
                  onChanged: _edit((v) => controller.updateCostSpec(
                    spec.copyWith(
                      transverseRatios: r.copyWith(projectManagementPct: v),
                    ),
                  )),
                ),
                _GainSliderTile(
                  label: 'Architecture & DevOps',
                  value: r.architectureDevOpsPct,
                  max: 50,
                  onChanged: _edit((v) => controller.updateCostSpec(
                    spec.copyWith(
                      transverseRatios: r.copyWith(architectureDevOpsPct: v),
                    ),
                  )),
                ),
                _GainSliderTile(
                  label: 'Recette & QA transverse',
                  value: r.transverseQaPct,
                  max: 50,
                  onChanged: _edit((v) => controller.updateCostSpec(
                    spec.copyWith(
                      transverseRatios: r.copyWith(transverseQaPct: v),
                    ),
                  )),
                ),
                _GainSliderTile(
                  label: 'Contingence / Aléas',
                  value: r.contingencyPct,
                  max: 50,
                  onChanged: _edit((v) => controller.updateCostSpec(
                    spec.copyWith(
                      transverseRatios: r.copyWith(contingencyPct: v),
                    ),
                  )),
                ),
              ],
            ),
            const Divider(height: 24),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final size in CostTShirtSize.standardSizes)
                  () {
                    final preset = spec.presetFor(size);
                    return Tooltip(
                      message:
                          '${canEdit ? 'Modifier les bornes' : 'Bornes'} PERT (O / M / P) de la taille ${preset.size.code}',
                      child: Material(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          key: ValueKey(
                            'cost-tshirt-preset-chip-${preset.size.name}',
                          ),
                          borderRadius: BorderRadius.circular(8),
                          onTap: canEdit
                              ? () => _showTShirtPresetDialog(context, spec, preset)
                              : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${preset.size.code} : ${CostAssumptionsEditorView._formatPresetDays(preset.optimisticDays)}/${CostAssumptionsEditorView._formatPresetDays(preset.mostLikelyDays)}/${CostAssumptionsEditorView._formatPresetDays(preset.pessimisticDays)} j/h '
                                  '(PERT ${CostCalculator.formatDays(preset.expectedDays)})',
                                  style: theme.textTheme.bodySmall,
                                ),
                                if (canEdit) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 14,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTShirtPresetDialog(
    BuildContext context,
    CostForgeSpec spec,
    TShirtEffortPreset preset,
  ) async {
    final matchingWbsCount = spec.wbsItems
        .where((w) => w.tshirtSize == preset.size)
        .length;

    final result = await showDialog<
      ({TShirtEffortPreset preset, bool applyToWbs})
    >(
      context: context,
      builder: (_) => _TShirtPresetEditDialog(
        preset: preset,
        matchingWbsCount: matchingWbsCount,
      ),
    );

    if (result == null) return;
    final updatedPreset = result.preset;
    final nextPresets = <TShirtEffortPreset>[
      for (final size in CostTShirtSize.standardSizes)
        size == updatedPreset.size ? updatedPreset : spec.presetFor(size),
    ];
    final nextWbs = result.applyToWbs
        ? <CostWbsItemSpec>[
            for (final item in spec.wbsItems)
              item.tshirtSize == updatedPreset.size
                  ? item.withTShirtPreset(updatedPreset)
                  : item,
          ]
        : spec.wbsItems;
    await controller.updateCostSpec(
      spec.copyWith(tshirtPresets: nextPresets, wbsItems: nextWbs),
    );
  }

  Future<void> _showProfileDialog(
    BuildContext context,
    CostForgeSpec spec, {
    CostProfileRate? existing,
  }) async {
    final codeCtrl = TextEditingController(
      text: existing?.code ?? 'PRF-${spec.profiles.length + 1}',
    );
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final senCtrl = TextEditingController(
      text: existing?.seniority ?? 'Senior',
    );
    final intCtrl = TextEditingController(
      text: (existing?.internalDailyRate ?? 520).toStringAsFixed(0),
    );
    final extCtrl = TextEditingController(
      text: (existing?.externalDailyRate ?? 750).toStringAsFixed(0),
    );
    var discipline = existing?.discipline ?? CostDiscipline.backend;

    final saved = await showDialog<CostProfileRate>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(
            existing == null ? 'Nouveau profil TJM' : 'Modifier ${existing.code}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: codeCtrl,
                    decoration: const InputDecoration(labelText: 'Code (ex. PRF-BACK)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Intitulé du profil'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: senCtrl,
                    decoration: const InputDecoration(labelText: 'Séniorité'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<CostDiscipline>(
                    initialValue: discipline,
                    decoration: const InputDecoration(labelText: 'Discipline'),
                    items: [
                      for (final d in CostDiscipline.values)
                        DropdownMenuItem(value: d, child: Text(d.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) setModal(() => discipline = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: intCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'TJM Interne (${spec.currency.symbol})',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: extCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'TJM ESN (${spec.currency.symbol})',
                          ),
                        ),
                      ),
                    ],
                  ),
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
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final internal =
                    (double.tryParse(intCtrl.text.replaceAll(',', '.')) ?? 500)
                        .clamp(0.0, 100000.0);
                final external =
                    (double.tryParse(extCtrl.text.replaceAll(',', '.')) ?? 700)
                        .clamp(0.0, 100000.0);
                Navigator.of(ctx).pop(
                  CostProfileRate(
                    id: existing?.id ?? 'prof_${shortid.generate()}',
                    code: codeCtrl.text.trim().isEmpty
                        ? 'PRF-NEW'
                        : codeCtrl.text.trim(),
                    name: name,
                    seniority: senCtrl.text.trim().isEmpty
                        ? 'Confirmé'
                        : senCtrl.text.trim(),
                    discipline: discipline,
                    internalDailyRate: internal,
                    externalDailyRate: external,
                  ),
                );
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final nextProfiles = List<CostProfileRate>.from(spec.profiles);
    final idx = nextProfiles.indexWhere((p) => p.id == saved.id);
    if (idx >= 0) {
      nextProfiles[idx] = saved;
    } else {
      nextProfiles.add(saved);
    }
    await controller.updateCostSpec(spec.copyWith(profiles: nextProfiles));
  }
}

class _TShirtPresetEditDialog extends StatefulWidget {
  const _TShirtPresetEditDialog({
    required this.preset,
    required this.matchingWbsCount,
  });

  final TShirtEffortPreset preset;
  final int matchingWbsCount;

  @override
  State<_TShirtPresetEditDialog> createState() =>
      _TShirtPresetEditDialogState();
}

class _TShirtPresetEditDialogState extends State<_TShirtPresetEditDialog> {
  late final TextEditingController _optCtrl;
  late final TextEditingController _mostCtrl;
  late final TextEditingController _pessCtrl;
  bool _applyToExistingWbs = true;

  @override
  void initState() {
    super.initState();
    _optCtrl = TextEditingController(
      text: CostAssumptionsEditorView._formatPresetDays(
        widget.preset.optimisticDays,
      ),
    );
    _mostCtrl = TextEditingController(
      text: CostAssumptionsEditorView._formatPresetDays(
        widget.preset.mostLikelyDays,
      ),
    );
    _pessCtrl = TextEditingController(
      text: CostAssumptionsEditorView._formatPresetDays(
        widget.preset.pessimisticDays,
      ),
    );
  }

  @override
  void dispose() {
    _optCtrl.dispose();
    _mostCtrl.dispose();
    _pessCtrl.dispose();
    super.dispose();
  }

  TShirtEffortPreset _buildCandidate() {
    final rawO =
        (double.tryParse(_optCtrl.text.replaceAll(',', '.')) ??
                widget.preset.optimisticDays)
            .clamp(0.0, 10000.0);
    final rawM =
        (double.tryParse(_mostCtrl.text.replaceAll(',', '.')) ??
                widget.preset.mostLikelyDays)
            .clamp(0.0, 10000.0);
    final rawP =
        (double.tryParse(_pessCtrl.text.replaceAll(',', '.')) ??
                widget.preset.pessimisticDays)
            .clamp(0.0, 10000.0);
    final sorted = <double>[rawO, rawM, rawP]..sort();
    return TShirtEffortPreset(
      size: widget.preset.size,
      optimisticDays: sorted[0],
      mostLikelyDays: sorted[1],
      pessimisticDays: sorted[2],
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _buildCandidate();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final defaultPreset = TShirtEffortPreset.defaults.firstWhere(
      (p) => p.size == widget.preset.size,
      orElse: () => widget.preset,
    );

    return AlertDialog(
      key: ValueKey('cost-tshirt-preset-dialog-${widget.preset.size.name}'),
      title: Text(
        'Modifier l’abaque ${widget.preset.size.code} (${widget.preset.size.label})',
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('cost-tshirt-dialog-o'),
                    controller: _optCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Optimiste O (j/h)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('cost-tshirt-dialog-m'),
                    controller: _mostCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Probable M (j/h)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const ValueKey('cost-tshirt-dialog-p'),
                    controller: _pessCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Pessimiste P (j/h)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                'Charge espérée PERT : ${CostCalculator.formatDays(preview.expectedDays)} '
                '(O=${CostAssumptionsEditorView._formatPresetDays(preview.optimisticDays)}, '
                'M=${CostAssumptionsEditorView._formatPresetDays(preview.mostLikelyDays)}, '
                'P=${CostAssumptionsEditorView._formatPresetDays(preview.pessimisticDays)})',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (widget.matchingWbsCount > 0) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _applyToExistingWbs,
                onChanged: (v) =>
                    setState(() => _applyToExistingWbs = v ?? true),
                title: Text(
                  'Répercuter sur les ${widget.matchingWbsCount} ${widget.matchingWbsCount <= 1 ? 'lot WBS existant' : 'lots WBS existants'} de taille ${widget.preset.size.code}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _optCtrl.text = CostAssumptionsEditorView._formatPresetDays(
              defaultPreset.optimisticDays,
            );
            _mostCtrl.text = CostAssumptionsEditorView._formatPresetDays(
              defaultPreset.mostLikelyDays,
            );
            _pessCtrl.text = CostAssumptionsEditorView._formatPresetDays(
              defaultPreset.pessimisticDays,
            );
            setState(() {});
          },
          child: const Text('Défaut'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('cost-tshirt-dialog-save-btn'),
          onPressed: () => Navigator.of(context).pop((
            preset: _buildCandidate(),
            applyToWbs: _applyToExistingWbs,
          )),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _MetricBadgeCard extends StatelessWidget {
  const _MetricBadgeCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.colors,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final ColorScheme colors;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 245,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight
            ? colors.primaryContainer.withValues(alpha: 0.45)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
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

class _GainSliderTile extends StatelessWidget {
  const _GainSliderTile({
    required this.label,
    required this.value,
    required this.onChanged,
    this.max = AiProductivitySettings.maxGainPct,
  });

  final String label;
  final double value;
  final ValueChanged<double>? onChanged;
  final double max;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: CommitOnReleaseSlider(
        value: value,
        min: 0.0,
        max: max,
        divisions: max.round(),
        onCommitted: onChanged,
        builder: (context, value, slider) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Text(
                  '${value.round()} %',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            slider,
          ],
        ),
      ),
    );
  }
}
