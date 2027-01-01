/// Stepper horizontal 3 étapes et vues d'import assisté par IA du wizard
/// Reverse Engineering ([ReverseEngineeringWizardStep],
/// [ReverseEngineeringWizardStepper], [ReverseEngineeringImportSelectionStep],
/// [ReverseEngineeringProjectMappingStep]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/reverse_spec_bundle.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../services/reverse_spec_project_importer.dart';
import '../spec_wizard_stepper.dart' show WizardStepBadge;
import '../wizard_dialog_widgets.dart';

/// Étapes ordonnées du wizard de reverse engineering.
enum ReverseEngineeringWizardStep {
  /// Étape 1 : préparation et copie du prompt d'audit IA multi-fichiers.
  prompt(
    stepNumber: 1,
    shortLabel: 'Prompt d’audit IA',
    subtitle: 'Périmètre, dossier de sortie & contrats JSON',
    icon: Icons.manage_search_rounded,
  ),

  /// Étape 2 : chargement de `index.json` et sélection des Bounded Contexts.
  importSelection(
    stepNumber: 2,
    shortLabel: 'Import & Bounded Contexts',
    subtitle: 'Charger les JSON d’audit et choisir les contextes',
    icon: Icons.folder_open_rounded,
  ),

  /// Étape 3 : création Projet / Initiatives / Features assistée par IA et import.
  projectMapping(
    stepNumber: 3,
    shortLabel: 'Projet, Initiatives & Import',
    subtitle: 'Structuration IA et initialisation des wizards',
    icon: Icons.auto_awesome_rounded,
  );

  /// Construit une étape du wizard reverse engineering.
  const ReverseEngineeringWizardStep({
    required this.stepNumber,
    required this.shortLabel,
    required this.subtitle,
    required this.icon,
  });

  /// Numéro d'ordre affiché (1 à 3).
  final int stepNumber;

  /// Libellé court dans le stepper.
  final String shortLabel;

  /// Sous-titre explicatif court.
  final String subtitle;

  /// Icône représentative de l'étape.
  final IconData icon;
}

/// Barre horizontale pleine largeur du wizard Reverse Engineering, alignée
/// visuellement sur [SpecWizardStepper] et [ContextMapWizardStepper].
class ReverseEngineeringWizardStepper extends StatelessWidget {
  /// Crée le stepper horizontal des 3 étapes Reverse Engineering.
  const ReverseEngineeringWizardStepper({
    required this.currentStep,
    required this.onSelectStep,
    required this.itemCountForStep,
    this.disabled = false,
    super.key,
  });

  /// Étape courante.
  final ReverseEngineeringWizardStep currentStep;

  /// Callback de sélection d'une étape.
  final ValueChanged<ReverseEngineeringWizardStep> onSelectStep;

  /// Compteur affiché dans le badge de chaque étape.
  final int Function(ReverseEngineeringWizardStep step) itemCountForStep;

  /// Désactive les clics pendant un chargement ou appel IA.
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const steps = ReverseEngineeringWizardStep.values;

    return Container(
      key: const ValueKey('reverse-engineering-wizard-stepper'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: _ReverseStepTile(
                step: steps[i],
                itemCount: itemCountForStep(steps[i]),
                isActive: currentStep == steps[i],
                onTap: disabled ? null : () => onSelectStep(steps[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReverseStepTile extends StatelessWidget {
  const _ReverseStepTile({
    required this.step,
    required this.itemCount,
    required this.isActive,
    required this.onTap,
  });

  final ReverseEngineeringWizardStep step;
  final int itemCount;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isPopulated = itemCount > 0;
    final isDark = theme.brightness == Brightness.dark;
    final populatedBorderColor = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;

    final Color bgColor;
    final Color borderColor;
    final Color fgColor;
    if (isActive) {
      bgColor = colors.primaryContainer;
      borderColor = isPopulated ? populatedBorderColor : colors.primary;
      fgColor = colors.onPrimaryContainer;
    } else if (isPopulated) {
      bgColor = colors.secondaryContainer.withValues(alpha: 0.6);
      borderColor = populatedBorderColor;
      fgColor = colors.onSecondaryContainer;
    } else {
      bgColor = colors.surface;
      borderColor = colors.outlineVariant;
      fgColor = colors.onSurfaceVariant;
    }
    final borderWidth = isPopulated
        ? (isActive ? 2.0 : 1.5)
        : (isActive ? 1.5 : 1.0);

    return WizardStepBadge(
      badgeKey: ValueKey('reverse-engineering-step-badge-${step.name}'),
      count: itemCount,
      isActive: isActive,
      child: InkWell(
        key: ValueKey('reverse-engineering-step-tile-${step.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: isActive
                    ? colors.primary
                    : (isPopulated
                          ? colors.secondary
                          : colors.surfaceContainerHighest),
                child: isPopulated
                    ? Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: isActive ? colors.onPrimary : colors.onSecondary,
                      )
                    : Text(
                        '${step.stepNumber}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      step.shortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                    Text(
                      step.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: fgColor.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Étape 2 : chargement du dossier ou des fichiers JSON d'audit et choix des
/// Bounded Contexts à importer.
class ReverseEngineeringImportSelectionStep extends StatelessWidget {
  /// Crée l'étape de chargement et de sélection des Bounded Contexts.
  const ReverseEngineeringImportSelectionStep({
    required this.pathController,
    required this.loading,
    required this.loadError,
    required this.bundle,
    required this.selectedBcIds,
    required this.onBrowseDirectory,
    required this.onPickJsonFiles,
    required this.onLoadFromPath,
    required this.onToggleBc,
    required this.onSelectAll,
    required this.onClearSelection,
    super.key,
  });

  /// Contrôleur du champ chemin du dossier `reverse-spec` ou `index.json`.
  final TextEditingController pathController;

  /// Chargement disque en cours.
  final bool loading;

  /// Dernière erreur de chargement éventuelle.
  final String? loadError;

  /// Bundle chargé, ou `null` avant chargement.
  final ReverseSpecBundle? bundle;

  /// Identifiants des Bounded Contexts sélectionnés.
  final Set<String> selectedBcIds;

  /// Ouvre le sélecteur natif de dossier.
  final VoidCallback onBrowseDirectory;

  /// Ouvre le sélecteur multi-fichiers JSON.
  final VoidCallback onPickJsonFiles;

  /// Charge le dossier ou fichier saisi dans [pathController].
  final VoidCallback onLoadFromPath;

  /// Bascule la sélection d'un Bounded Context.
  final ValueChanged<String> onToggleBc;

  /// Sélectionne tous les Bounded Contexts.
  final VoidCallback onSelectAll;

  /// Désélectionne tous les Bounded Contexts.
  final VoidCallback onClearSelection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (bundle == null)
          const Text(
            'Chargez le dossier généré par l’IA (contenant index.json, '
            'bounded-contexts/*.json et bdd/*.json) ou sélectionnez directement '
            'vos fichiers JSON, puis choisissez les Bounded Contexts à importer '
            'dans SuperSpecForge.',
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('reverse-engineering-import-path'),
                controller: pathController,
                enabled: !loading,
                decoration: const InputDecoration(
                  labelText: 'Dossier d’audit ou fichier index.json',
                  hintText: r'Ex. C:\dev\mon-projet\reverse-spec',
                  helperText: 'Charge automatiquement index.json, bounded-contexts/*.json et bdd/*.json.',
                ),
                onSubmitted: (_) => onLoadFromPath(),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton.icon(
                key: const ValueKey('reverse-engineering-browse-dir'),
                onPressed: loading ? null : onBrowseDirectory,
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Parcourir…'),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: FilledButton.icon(
                key: const ValueKey('reverse-engineering-load-bundle'),
                onPressed: loading ? null : onLoadFromPath,
                icon: loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_done_rounded, size: 18),
                label: const Text('Charger'),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('reverse-engineering-pick-json-files'),
            onPressed: loading ? null : onPickJsonFiles,
            icon: const Icon(Icons.upload_file_rounded, size: 18),
            label: const Text(
              'Ou sélectionner directement des fichiers JSON (index.json, contextes, BDD)…',
            ),
          ),
        ),
        if (loadError != null)
          Container(
            key: const ValueKey('reverse-engineering-load-error'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    loadError!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (bundle != null) ...[
          _buildAuditSummaryCard(context, bundle!),
          if (bundle!.missingNeighborBcIdsFor(selectedBcIds).isNotEmpty)
            _buildMissingNeighborsAlert(context, bundle!),
          if (bundle!.warnings.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.tertiaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    'Avertissements de chargement (${bundle!.warnings.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final w in bundle!.warnings)
                    Text('• $w', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bounded Contexts découverts (${selectedBcIds.length}/${bundle!.boundedContexts.length} sélectionné(s))',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey('reverse-engineering-select-all-bcs'),
                onPressed: onSelectAll,
                child: const Text('Tout sélectionner'),
              ),
              TextButton(
                key: const ValueKey('reverse-engineering-clear-bcs'),
                onPressed: onClearSelection,
                child: const Text('Aucun'),
              ),
            ],
          ),
          WizardCardGrid(
            minCardWidth: 400,
            children: [
              for (final bc in bundle!.boundedContexts)
                _buildBoundedContextCard(context, bundle!, bc),
            ],
          ),
          if (bundle!.coverage.isNotEmpty || bundle!.audit.nextSteps.isNotEmpty)
            _buildCoverageExpansion(context, bundle!),
          if (bundle!.boundedContexts.any((bc) => bc.exposedApis.isNotEmpty))
            _buildExposedApisExpansion(context, bundle!),
          if (bundle!.crossContextFlows.isNotEmpty)
            _buildCrossContextFlowsExpansion(context, bundle!),
        ],
      ],
    );
  }

  Widget _buildAuditSummaryCard(BuildContext context, ReverseSpecBundle b) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const ValueKey('reverse-engineering-audit-summary'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  b.audit.repository.isNotEmpty
                      ? 'Audit chargé : ${b.audit.repository}'
                      : 'Audit chargé : ${b.sourceLocation}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Chip(
                label: Text('Statut : ${b.audit.status}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (b.audit.summary.isNotEmpty)
            Text(b.audit.summary, style: theme.textTheme.bodySmall),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _miniStatChip(
                context,
                '${b.boundedContexts.length} Bounded Context(s)',
              ),
              _miniStatChip(
                context,
                '${b.contextFilesByBcId.length} fichier(s) contexte',
              ),
              _miniStatChip(
                context,
                '${b.bddFilesByBcId.length} fichier(s) BDD',
              ),
              _miniStatChip(
                context,
                '${b.glossaryTerms.length} terme(s) glossaire',
              ),
              if (b.stepCatalogCount > 0)
                _miniStatChip(
                  context,
                  '${b.stepCatalogCount} étape(s) BDD catalogue',
                ),
              if (b.totalOpenQuestionsCount > 0)
                _miniStatChip(
                  context,
                  '${b.totalOpenQuestionsCount} question(s) ouverte(s)',
                ),
              if (b.evidenceById.isNotEmpty)
                _miniStatChip(
                  context,
                  '${b.evidenceById.length} preuve(s) source',
                ),
              if (b.contextMapRelations.isNotEmpty)
                _miniStatChip(
                  context,
                  '${b.contextMapRelations.length} relation(s) DDD',
                ),
              if (b.boundedContexts.any((bc) => bc.exposedApis.isNotEmpty))
                _miniStatChip(
                  context,
                  '${b.boundedContexts.fold<int>(0, (s, bc) => s + bc.exposedApis.length)} API exposée(s)',
                ),
              if (b.crossContextFlows.isNotEmpty)
                _miniStatChip(
                  context,
                  '${b.crossContextFlows.length} flux inter-contextes',
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExposedApisExpansion(BuildContext context, ReverseSpecBundle b) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final totalApis = b.boundedContexts.fold<int>(
      0,
      (sum, bc) => sum + bc.exposedApis.length,
    );
    return Material(
      key: const ValueKey('reverse-engineering-exposed-apis-section'),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(
          'Routes API & contrats exposés ($totalApis)',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final bc in b.boundedContexts)
            if (bc.exposedApis.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Text(
                  '${bc.name} (${bc.exposedApis.length})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final api in bc.exposedApis)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '• [${api.protocol}] ${api.endpoint.isNotEmpty ? api.endpoint : api.name}'
                    '${api.endpoint.isNotEmpty && api.name.isNotEmpty ? ' — ${api.name}' : ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
        ],
      ),
    );
  }

  Widget _buildCrossContextFlowsExpansion(
    BuildContext context,
    ReverseSpecBundle b,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      key: const ValueKey('reverse-engineering-cross-context-flows-section'),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(
          'Flux inter-contextes (${b.crossContextFlows.length})',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final flow in b.crossContextFlows)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '• ${flow.name} '
                '(${b.boundedContextById(flow.sourceContextId)?.name ?? flow.sourceContextId} → '
                '${b.boundedContextById(flow.targetContextId)?.name ?? flow.targetContextId})'
                '${flow.targetCommand.isNotEmpty ? ' · Commande : ${flow.targetCommand}' : ''}'
                '${flow.policy.isNotEmpty ? ' · Politique : ${flow.policy}' : ''}',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCoverageExpansion(BuildContext context, ReverseSpecBundle b) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inspected = b.coverage.where((c) => c.status == 'inspected').length;
    final notInspected = b.coverage
        .where((c) => c.status == 'notInspected')
        .length;
    final excluded = b.coverage.where((c) => c.status == 'excluded').length;
    return Material(
      key: const ValueKey('reverse-engineering-coverage-section'),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(
          'Couverture d’audit ($inspected inspectée(s), $notInspected non inspectée(s), $excluded exclue(s))'
          '${b.audit.nextSteps.isNotEmpty ? ' · ${b.audit.nextSteps.length} suite(s)' : ''}',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final cov in b.coverage)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• [${cov.status}] ${cov.path}${cov.reason.isNotEmpty ? ' — ${cov.reason}' : ''}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (b.audit.nextSteps.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Prochaines étapes recommandées :',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final step in b.audit.nextSteps)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('→ $step', style: theme.textTheme.bodySmall),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildMissingNeighborsAlert(
    BuildContext context,
    ReverseSpecBundle b,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final missingIds = b.missingNeighborBcIdsFor(selectedBcIds);
    return Container(
      key: const ValueKey('reverse-engineering-missing-neighbors'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(
            'Dépendances inter-contextes détectées (${missingIds.length} contexte(s) voisin(s) non sélectionné(s)) :',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in missingIds)
                ActionChip(
                  key: ValueKey('reverse-engineering-add-neighbor-$id'),
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: Text(b.boundedContextById(id)?.name ?? id),
                  onPressed: () => onToggleBc(id),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBoundedContextCard(
    BuildContext context,
    ReverseSpecBundle b,
    ReverseSpecBoundedContext bc,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = selectedBcIds.contains(bc.id);
    final ctxFile = b.contextFilesByBcId[bc.id];
    final bddFile = b.bddFilesByBcId[bc.id];
    final domainName = b.primaryDomainNameFor(bc);

    return Semantics(
      button: true,
      selected: selected,
      child: WizardCard(
        key: ValueKey('reverse-engineering-bc-tile-${bc.id}'),
        isSelected: selected,
        onTap: () => onToggleBc(bc.id),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WizardIconBadge(
              icon: selected ? Icons.check_rounded : Icons.hexagon_outlined,
              background: selected ? colors.primary : colors.secondaryContainer,
              foreground: selected
                  ? colors.onPrimary
                  : colors.onSecondaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        bc.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (bc.strategicType.isNotEmpty)
                        Chip(
                          label: Text(bc.strategicType.toUpperCase()),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (domainName.isNotEmpty)
                        Text(
                          'Domaine : $domainName',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      if (bc.ownerTeam.isNotEmpty)
                        Text(
                          'Équipe : ${bc.ownerTeam}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  if (bc.description.isNotEmpty)
                    Text(
                      bc.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if ((ctxFile?.features.length ?? 0) > 0)
                        _miniStatChip(
                          context,
                          '${ctxFile?.features.length ?? 0} feature(s)',
                        ),
                      if ((ctxFile?.businessObjects.length ?? 0) > 0)
                        _miniStatChip(
                          context,
                          '${ctxFile?.businessObjects.length ?? 0} objet(s)',
                        ),
                      if ((ctxFile?.businessRules.length ?? 0) > 0)
                        _miniStatChip(
                          context,
                          '${ctxFile?.businessRules.length ?? 0} RG',
                        ),
                      if ((ctxFile?.eventStormFlows.length ?? 0) > 0)
                        _miniStatChip(
                          context,
                          '${ctxFile?.eventStormFlows.length ?? 0} flux ES',
                        ),
                      if ((bddFile?.requirementsCount ?? 0) > 0)
                        _miniStatChip(
                          context,
                          '${bddFile?.requirementsCount ?? 0} exigence(s) BDD',
                        ),
                      if ((bddFile?.scenariosCount ?? 0) > 0)
                        _miniStatChip(
                          context,
                          '${bddFile?.scenariosCount ?? 0} scénario(s) BDD',
                        ),
                      if (bddFile != null && bddFile.tddCasesCount > 0)
                        _miniStatChip(
                          context,
                          '${bddFile.tddCasesCount} cas TDD',
                        ),
                      if (bc.exposedApis.isNotEmpty)
                        _miniStatChip(context, '${bc.exposedApis.length} API'),
                      if (bc.publishedEventIds.isNotEmpty)
                        _miniStatChip(
                          context,
                          '${bc.publishedEventIds.length} Event(s)',
                        ),
                      if (b.openQuestionsCountForBc(bc.id) > 0)
                        _miniStatChip(
                          context,
                          '${b.openQuestionsCountForBc(bc.id)} question(s)',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStatChip(BuildContext context, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}

/// Bilan chiffré de ce que l'import va créer.
class ReverseEngineeringImportSummary extends StatelessWidget {
  /// Crée le bilan de [plan].
  const ReverseEngineeringImportSummary({
    required this.bundle,
    required this.plan,
    required this.options,
    this.blockingErrorsCount = 0,
    super.key,
  });

  /// Audit chargé.
  final ReverseSpecBundle bundle;

  /// Plan à importer.
  final ReverseSpecImportPlan plan;

  /// Ateliers à remplir : ce qui n'est pas repris n'est pas compté.
  final ReverseSpecImportOptions options;

  /// Erreurs relevées par le contrôle avant import.
  final int blockingErrorsCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    var objects = 0;
    var rules = 0;
    for (final id in plan.selectedBoundedContextIds) {
      final file = bundle.contextFilesByBcId[id];
      if (options.importBusinessObjects) {
        objects += file?.businessObjects.length ?? 0;
      }
      if (options.importBusinessRules) {
        rules += file?.businessRules.length ?? 0;
      }
    }
    final metrics = [
      (plan.initiatives.length, 'initiative', 'initiatives', colors.primary),
      (plan.totalFeaturesCount, 'feature', 'features', colors.primary),
      (objects, 'objet métier', 'objets métier', colors.tertiary),
      (rules, 'règle de gestion', 'règles de gestion', colors.secondary),
      (
        blockingErrorsCount,
        'erreur bloquante',
        'erreurs bloquantes',
        colors.error,
      ),
    ];
    return Column(
      key: const ValueKey('reverse-engineering-import-summary'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Text(
          options.createNewProject
              ? 'Ce qui sera créé'
              : 'Ce qui sera ajouté au projet',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (value, one, many, color) in metrics)
              if (value > 0)
                SizedBox(
                  width: 166,
                  child: WizardMetric(
                    value: value,
                    label: value == 1 ? one : many,
                    color: color,
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

/// Étape 3 : structuration Projet / Initiatives / Features assistée par IA,
/// sélection des ateliers d'initialisation et exécution de l'import.
class ReverseEngineeringProjectMappingStep extends StatelessWidget {
  /// Crée l'étape de structuration et d'import dans le projet.
  const ReverseEngineeringProjectMappingStep({
    required this.bundle,
    required this.plan,
    required this.planVersion,
    required this.options,
    required this.activeProject,
    required this.canUseAi,
    required this.canPersistImport,
    required this.aiGuidanceController,
    required this.runningAi,
    required this.aiLiveMessage,
    required this.aiError,
    required this.importing,
    required this.openInitiativesAfterImport,
    required this.onOptionsChanged,
    required this.onPlanChanged,
    required this.onRunAiStructuring,
    required this.onResetAutoPlan,
    required this.onOpenInitiativesChanged,
    super.key,
  });

  /// Bundle d'audit chargé.
  final ReverseSpecBundle bundle;

  /// Plan éditable Projet → Initiatives → Features.
  final ReverseSpecImportPlan plan;

  /// Version incrémentée uniquement lors d'une régénération auto ou IA (évite
  /// la perte de focus lors de la saisie manuelle).
  final int planVersion;

  /// Options des ateliers à alimenter.
  final ReverseSpecImportOptions options;

  /// Projet actuellement ouvert dans SuperSpecForge (optionnel).
  final SpecForgeProject? activeProject;

  /// Indique si le contrôleur IA est disponible.
  final bool canUseAi;

  /// Indique si la persistance projet via contrôleur est disponible.
  final bool canPersistImport;

  /// Consigne libre transmise à l'assistant IA.
  final TextEditingController aiGuidanceController;

  /// Appel IA en cours.
  final bool runningAi;

  /// Texte streamé en direct par l'IA.
  final String aiLiveMessage;

  /// Erreur IA éventuelle.
  final String? aiError;

  /// Persistance d'import en cours.
  final bool importing;

  /// Ouvre la vue Initiatives & Features après l'import (sinon Wizard Spec).
  final bool openInitiativesAfterImport;

  /// Callback de mise à jour des options d'import.
  final ValueChanged<ReverseSpecImportOptions> onOptionsChanged;

  /// Callback de mise à jour du plan éditable.
  final ValueChanged<ReverseSpecImportPlan> onPlanChanged;

  /// Déclenche la structuration assistée par IA.
  final VoidCallback onRunAiStructuring;

  /// Régénère le plan déterministe par défaut.
  final VoidCallback onResetAutoPlan;

  /// Modifie la vue ouverte après import.
  final ValueChanged<bool> onOpenInitiativesChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selectedBcs = bundle.boundedContexts
        .where((bc) => plan.selectedBoundedContextIds.contains(bc.id))
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (!canPersistImport)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.tertiaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: const Text(
              'Ouvrez ce wizard depuis SuperSpecForge (Spec → Reverse spec ou '
              'Design → Applicatifs) pour créer ou enrichir directement un projet.',
            ),
          ),

        // 1. Destination Projet
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Destination :',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            SegmentedButton<bool>(
              key: const ValueKey('reverse-engineering-target-mode'),
              segments: [
                const ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.add_box_outlined, size: 16),
                  label: Text('Créer un nouveau projet'),
                ),
                ButtonSegment<bool>(
                  value: false,
                  enabled: activeProject != null,
                  icon: const Icon(Icons.merge_type_rounded, size: 16),
                  label: Text(
                    activeProject != null
                        ? 'Enrichir « ${activeProject!.name} »'
                        : 'Enrichir projet actif (aucun)',
                  ),
                ),
              ],
              selected: <bool>{options.createNewProject},
              onSelectionChanged: (sel) => onOptionsChanged(
                options.copyWith(createNewProject: sel.first),
              ),
            ),
          ],
        ),

        if (options.createNewProject) ...[
          TextFormField(
            key: ValueKey('reverse-engineering-project-name-v$planVersion'),
            initialValue: plan.projectName,
            decoration: const InputDecoration(
              labelText: 'Nom du nouveau projet',
            ),
            onChanged: (value) =>
                onPlanChanged(plan.copyWith(projectName: value)),
          ),
          TextFormField(
            key: ValueKey('reverse-engineering-project-summary-v$planVersion'),
            initialValue: plan.projectSummary,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Synthèse / idée initiale du projet',
            ),
            onChanged: (value) =>
                onPlanChanged(plan.copyWith(projectSummary: value)),
          ),
        ],

        // 2. Ateliers d'initialisation à alimenter
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              'Ateliers d’initialisation à pré-remplir dans le projet',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('1. Vision & Acteurs'),
                  selected: options.importVision,
                  onSelected: (v) =>
                      onOptionsChanged(options.copyWith(importVision: v)),
                ),
                FilterChip(
                  label: const Text('2. Lexique métier'),
                  selected: options.importLexicon,
                  onSelected: (v) =>
                      onOptionsChanged(options.copyWith(importLexicon: v)),
                ),
                FilterChip(
                  label: const Text('3. Cahier des charges'),
                  selected: options.importSpecifications,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(importSpecifications: v),
                  ),
                ),
                FilterChip(
                  label: const Text('4. Event Storming'),
                  selected: options.importEventStorming,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(importEventStorming: v),
                  ),
                ),
                FilterChip(
                  label: const Text('5. Analyse d’impact'),
                  selected: options.importImpactAnalysis,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(importImpactAnalysis: v),
                  ),
                ),
                FilterChip(
                  label: const Text('6. Objets métier'),
                  selected: options.importBusinessObjects,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(importBusinessObjects: v),
                  ),
                ),
                FilterChip(
                  label: const Text('7. Example Mapping (Règles & Questions)'),
                  selected: options.importOpenQuestions,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(importOpenQuestions: v),
                  ),
                ),
                FilterChip(
                  label: const Text('8. Règles de gestion'),
                  selected: options.importBusinessRules,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(importBusinessRules: v),
                  ),
                ),
                FilterChip(
                  label: const Text('QA · Fixtures (FIX)'),
                  selected: options.importQaFixtures,
                  onSelected: (v) =>
                      onOptionsChanged(options.copyWith(importQaFixtures: v)),
                ),
                FilterChip(
                  label: const Text('QA · BDD / Gherkin'),
                  selected: options.importBddGherkin,
                  onSelected: (v) =>
                      onOptionsChanged(options.copyWith(importBddGherkin: v)),
                ),
                FilterChip(
                  key: const ValueKey('reverse-engineering-opt-tdd-suites'),
                  label: const Text('QA · Suites TDD'),
                  selected: options.importTddSuites,
                  onSelected: (v) =>
                      onOptionsChanged(options.copyWith(importTddSuites: v)),
                ),
                FilterChip(
                  key: const ValueKey('reverse-engineering-opt-design-catalog'),
                  label: const Text(
                    'Design · Urbanisme (Capability Map, Context Map, Applicatifs & Fonctions, C4)',
                  ),
                  selected: options.importDesignCatalog,
                  onSelected: (v) => onOptionsChanged(
                    options.copyWith(
                      importDesignCatalog: v,
                      importInboundEndpoints: v
                          ? options.importInboundEndpoints
                          : false,
                    ),
                  ),
                ),
                FilterChip(
                  key: const ValueKey(
                    'reverse-engineering-opt-inbound-endpoints',
                  ),
                  tooltip: 'Pré-remplit l’éditeur Endpoints entrants avec les routes REST détectées dans exposedApis (sans écraser les routes existantes).',
                  label: const Text(
                    'Design · Endpoints entrants (routes REST)',
                  ),
                  selected:
                      options.importDesignCatalog &&
                      options.importInboundEndpoints,
                  onSelected: options.importDesignCatalog
                      ? (v) => onOptionsChanged(
                          options.copyWith(importInboundEndpoints: v),
                        )
                      : null,
                ),
              ],
            ),
          ],
        ),

        // 3. Assistance IA de découpage Projet / Initiatives / Features
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.secondaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: colors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Structuration Projet, Initiatives & Features assistée par IA',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: runningAi || importing ? null : onResetAutoPlan,
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                    label: const Text('Auto'),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('reverse-engineering-ai-guidance'),
                      controller: aiGuidanceController,
                      enabled: canUseAi && !runningAi && !importing,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Consigne pour l’IA (optionnel)',
                        hintText: 'Ex. Découper en MVP vs Lot 2, regrouper par parcours client…',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('reverse-engineering-ai-assist-btn'),
                      onPressed: canUseAi && !runningAi && !importing
                          ? onRunAiStructuring
                          : null,
                      icon: runningAi
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        runningAi ? 'Structuration…' : 'Structurer avec l’IA',
                      ),
                    ),
                  ),
                ],
              ),
              if (aiLiveMessage.trim().isNotEmpty)
                Text(
                  aiLiveMessage,
                  key: const ValueKey('reverse-engineering-ai-summary'),
                  style: theme.textTheme.bodySmall,
                )
              else if (plan.aiSummary.trim().isNotEmpty)
                Text(
                  plan.aiSummary,
                  key: const ValueKey('reverse-engineering-ai-summary'),
                  style: theme.textTheme.bodySmall,
                ),
              if (aiError != null)
                Text(
                  aiError!,
                  key: const ValueKey('reverse-engineering-ai-error'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
            ],
          ),
        ),

        // 4. Plan Initiatives & Features éditable
        Row(
          children: [
            Expanded(
              child: Text(
                'Plan d’import : ${plan.initiatives.length} initiative(s) · '
                '${plan.totalFeaturesCount} feature(s)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            OutlinedButton.icon(
              key: const ValueKey('reverse-engineering-add-initiative'),
              onPressed: importing
                  ? null
                  : () {
                      final nextNum = plan.initiatives.length + 1;
                      final nextFeatNum = plan.totalFeaturesCount + 1;
                      final defaultBcs = plan.selectedBoundedContextIds
                          .toList();
                      final created = ReverseSpecInitiativePlan(
                        id: 'plan_init_custom_$nextNum',
                        code: 'INIT-${nextNum.toString().padLeft(2, '0')}',
                        name: 'Nouvelle initiative $nextNum',
                        boundedContextIds: defaultBcs,
                        features: <ReverseSpecFeaturePlan>[
                          ReverseSpecFeaturePlan(
                            id: 'plan_feat_custom_$nextFeatNum',
                            code:
                                'FEAT-${nextFeatNum.toString().padLeft(2, '0')}',
                            name: 'Nouvelle feature $nextFeatNum',
                            boundedContextIds: defaultBcs,
                          ),
                        ],
                      );
                      onPlanChanged(
                        plan.copyWith(
                          initiatives: <ReverseSpecInitiativePlan>[
                            ...plan.initiatives,
                            created,
                          ],
                        ),
                      );
                    },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Ajouter une initiative'),
            ),
          ],
        ),

        for (var i = 0; i < plan.initiatives.length; i++)
          _buildInitiativeEditorCard(
            context,
            initiativeIndex: i,
            initiative: plan.initiatives[i],
            selectedBcs: selectedBcs,
          ),

        // 5. Ouverture post-import
        Row(
          children: [
            Checkbox(
              value: openInitiativesAfterImport,
              onChanged: importing
                  ? null
                  : (v) => onOpenInitiativesChanged(v ?? true),
            ),
            const Expanded(
              child: Text(
                'Ouvrir la vue Initiatives & Features après l’import '
                '(sinon ouvre directement le Wizard Spec à l’étape 1 Vision).',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInitiativeEditorCard(
    BuildContext context, {
    required int initiativeIndex,
    required ReverseSpecInitiativePlan initiative,
    required List<ReverseSpecBoundedContext> selectedBcs,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    void replaceInitiative(ReverseSpecInitiativePlan next) {
      final list = List<ReverseSpecInitiativePlan>.from(plan.initiatives);
      list[initiativeIndex] = next;
      onPlanChanged(plan.copyWith(initiatives: list));
    }

    return Container(
      key: ValueKey('reverse-engineering-init-card-${initiative.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Chip(
                label: Text(initiative.code),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: ValueKey('init-name-${initiative.id}-v$planVersion'),
                  initialValue: initiative.name,
                  decoration: const InputDecoration(
                    labelText: 'Intitulé de l’initiative',
                    isDense: true,
                  ),
                  onChanged: (v) =>
                      replaceInitiative(initiative.copyWith(name: v)),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<RequirementPriority>(
                value: initiative.priority,
                onChanged: (p) {
                  if (p != null) {
                    replaceInitiative(initiative.copyWith(priority: p));
                  }
                },
                items: [
                  for (final p in RequirementPriority.values)
                    DropdownMenuItem(value: p, child: Text(p.code)),
                ],
              ),
              IconButton(
                tooltip: 'Supprimer cette initiative',
                onPressed: plan.initiatives.length <= 1 || importing
                    ? null
                    : () {
                        final list = List<ReverseSpecInitiativePlan>.from(
                          plan.initiatives,
                        )..removeAt(initiativeIndex);
                        onPlanChanged(plan.copyWith(initiatives: list));
                      },
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ],
          ),
          TextFormField(
            key: ValueKey('init-desc-${initiative.id}-v$planVersion'),
            initialValue: initiative.description,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Objectif produit / description de l’initiative',
              isDense: true,
            ),
            onChanged: (v) =>
                replaceInitiative(initiative.copyWith(description: v)),
          ),
          for (var fIdx = 0; fIdx < initiative.features.length; fIdx++)
            _buildFeatureRow(
              context,
              initiative: initiative,
              featureIndex: fIdx,
              feature: initiative.features[fIdx],
              selectedBcs: selectedBcs,
              onUpdateInitiative: replaceInitiative,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: importing
                  ? null
                  : () {
                      final nextFeatNum = plan.totalFeaturesCount + 1;
                      final nextFeat = ReverseSpecFeaturePlan(
                        id: 'plan_feat_${initiative.id}_$nextFeatNum',
                        code: 'FEAT-${nextFeatNum.toString().padLeft(2, '0')}',
                        name: 'Nouvelle feature $nextFeatNum',
                        boundedContextIds:
                            initiative.boundedContextIds.isNotEmpty
                            ? initiative.boundedContextIds
                            : plan.selectedBoundedContextIds.toList(),
                      );
                      replaceInitiative(
                        initiative.copyWith(
                          features: <ReverseSpecFeaturePlan>[
                            ...initiative.features,
                            nextFeat,
                          ],
                        ),
                      );
                    },
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Ajouter une feature'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureRow(
    BuildContext context, {
    required ReverseSpecInitiativePlan initiative,
    required int featureIndex,
    required ReverseSpecFeaturePlan feature,
    required List<ReverseSpecBoundedContext> selectedBcs,
    required ValueChanged<ReverseSpecInitiativePlan> onUpdateInitiative,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final counts = ReverseSpecProjectImporter.previewCountsForFeature(
      bundle,
      feature,
    );

    void replaceFeature(ReverseSpecFeaturePlan next) {
      final list = List<ReverseSpecFeaturePlan>.from(initiative.features);
      list[featureIndex] = next;
      onUpdateInitiative(initiative.copyWith(features: list));
    }

    return Container(
      key: ValueKey('reverse-engineering-feat-row-${feature.id}'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Text(
                feature.code,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: ValueKey('feat-name-${feature.id}-v$planVersion'),
                  initialValue: feature.name,
                  decoration: const InputDecoration(
                    labelText: 'Nom de la feature',
                    isDense: true,
                  ),
                  onChanged: (v) => replaceFeature(feature.copyWith(name: v)),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 110,
                child: TextFormField(
                  key: ValueKey('feat-rel-${feature.id}-v$planVersion'),
                  initialValue: feature.targetRelease,
                  decoration: const InputDecoration(
                    labelText: 'Jalon',
                    isDense: true,
                  ),
                  onChanged: (v) =>
                      replaceFeature(feature.copyWith(targetRelease: v)),
                ),
              ),
              IconButton(
                tooltip: 'Supprimer cette feature',
                onPressed: initiative.features.length <= 1 || importing
                    ? null
                    : () {
                        final list = List<ReverseSpecFeaturePlan>.from(
                          initiative.features,
                        )..removeAt(featureIndex);
                        onUpdateInitiative(initiative.copyWith(features: list));
                      },
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          TextFormField(
            key: ValueKey('feat-desc-${feature.id}-v$planVersion'),
            initialValue: feature.description,
            minLines: 1,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Description fonctionnelle (alimente Vision)',
              isDense: true,
            ),
            onChanged: (v) => replaceFeature(feature.copyWith(description: v)),
          ),
          if (selectedBcs.length > 1)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final bc in selectedBcs)
                  FilterChip(
                    label: Text(bc.name),
                    visualDensity: VisualDensity.compact,
                    selected: feature.boundedContextIds.contains(bc.id),
                    onSelected: (selected) {
                      final nextIds = List<String>.from(
                        feature.boundedContextIds,
                      );
                      if (selected) {
                        if (!nextIds.contains(bc.id)) nextIds.add(bc.id);
                      } else if (nextIds.length > 1) {
                        nextIds.remove(bc.id);
                      }
                      replaceFeature(
                        feature.copyWith(boundedContextIds: nextIds),
                      );
                    },
                  ),
              ],
            ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _previewTag(context, '${counts.objects} objet(s)'),
              _previewTag(context, '${counts.rules} RG'),
              _previewTag(context, '${counts.flows} flux ES'),
              _previewTag(context, '${counts.bddRequirements} exigence(s)'),
              _previewTag(context, '${counts.bddScenarios} scénario(s) BDD'),
              if (counts.tddCases > 0)
                _previewTag(context, '${counts.tddCases} cas TDD'),
              if (counts.openQuestions > 0)
                _previewTag(context, '${counts.openQuestions} question(s)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _previewTag(BuildContext context, String label) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}
