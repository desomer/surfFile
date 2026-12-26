/// Barre de navigation horizontale des 5 étapes de l'atelier d'urbanisme
/// (sur le modèle de [SpecWizardStepper]) et générateur d'actions rapides
/// contextualisées pour le chat IA Architecte ([ContextMapWizardStage],
/// [ContextMapWizardStepper], [buildContextMapStageQuickActions]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../services/context_map_moderation_tracker.dart';
import '../../spec_forge_prism_scope.dart';
import '../../spec_stage_quick_actions.dart';
import '../../spec_wizard_stepper.dart' show WizardStepBadge;

/// Étapes ordonnées du continuum d'architecture dans l'atelier Context Map.
enum ContextMapWizardStage {
  /// Étape 1 : Business Capabilities L1/L2 (Strategy), Business Functions, Produits, Value Streams & Processus.
  capabilityMap(
    stepNumber: 1,
    shortLabel: 'Capability Map',
    agentTitle: 'Business Architect',
    subtitle: 'Business Capabilities L1/L2, Business Functions, Produits & Value Streams',
    icon: Icons.grid_view_rounded,
  ),

  /// Étape 2 : Bounded Contexts (Owner Team, Core/Supporting/Generic, APIs, Events).
  boundedContexts(
    stepNumber: 2,
    shortLabel: 'Bounded Contexts',
    agentTitle: 'DDD Strategist',
    subtitle: 'Owner Team, Core/Supporting/Generic, APIs exposées & Events publiés',
    icon: Icons.workspaces_outline,
  ),

  /// Étape 3 : Context Map DDD (Relations stratégiques & Dépendances).
  contextMap(
    stepNumber: 3,
    shortLabel: 'Context Map',
    agentTitle: 'Context Mapper',
    subtitle: 'Relations DDD (OHS/PL, ACL, CS, SK…) & dépendances inter-systèmes',
    icon: Icons.account_tree_rounded,
  ),

  /// Étape 4 : Applicatifs (Application Components) & Fonctions applicatives (Application Functions).
  applications(
    stepNumber: 4,
    shortLabel: 'Applicatifs',
    agentTitle: 'Urbaniste SI',
    subtitle: 'Application Components & Application Functions (Fronts, BFF, Services, Apps)',
    icon: Icons.apps_rounded,
  ),

  /// Étape 5 : Modèle C4 (System Context L1 & Container Diagram L2).
  c4Model(
    stepNumber: 5,
    shortLabel: 'Modèle C4',
    agentTitle: 'C4 Architect',
    subtitle: 'Diagrammes C4 System Context (L1) & Container (L2)',
    icon: Icons.view_in_ar_outlined,
  );

  /// Construit une étape du wizard Context Map.
  const ContextMapWizardStage({
    required this.stepNumber,
    required this.shortLabel,
    required this.agentTitle,
    required this.subtitle,
    required this.icon,
  });

  /// Numéro d'ordre (1 à 5).
  final int stepNumber;

  /// Libellé court affiché dans la tuile du stepper.
  final String shortLabel;

  /// Rôle d'architecte IA affiché sous le titre dans le stepper et le chat.
  final String agentTitle;

  /// Description synthétique affichée dans l'en-tête du chat IA.
  final String subtitle;

  /// Icône représentative de l'étape.
  final IconData icon;

  /// Retourne l'étape suivante, ou `null` pour la dernière étape.
  ContextMapWizardStage? get next =>
      index + 1 < values.length ? values[index + 1] : null;
}

/// Barre horizontale pleine largeur des 5 étapes de l'atelier Context Map,
/// alignée visuellement sur [SpecWizardStepper].
class ContextMapWizardStepper extends StatelessWidget {
  /// Crée le stepper connecté au [catalog] et à l'étape [currentStage].
  const ContextMapWizardStepper({
    required this.catalog,
    required this.currentStage,
    required this.onSelectStage,
    this.disabled = false,
    super.key,
  });

  /// Catalogue de domaines courant (sert aux compteurs de badges).
  final DomainCatalog catalog;

  /// Étape actuellement sélectionnée.
  final ContextMapWizardStage currentStage;

  /// Callback appelé lors du clic sur une étape.
  final ValueChanged<ContextMapWizardStage> onSelectStage;

  /// Désactive le changement d'étape si souhaité.
  final bool disabled;

  /// Calcule le nombre d'éléments recensés pour [stage] dans [catalog].
  static int itemCountForStage(
    DomainCatalog catalog,
    ContextMapWizardStage stage,
  ) => switch (stage) {
    ContextMapWizardStage.capabilityMap =>
      catalog.enterpriseCapabilities.length,
    ContextMapWizardStage.boundedContexts => catalog.boundedContexts.length,
    ContextMapWizardStage.contextMap =>
      catalog.contextMapRelations.length + catalog.contextDependencies.length,
    ContextMapWizardStage.applications => catalog.microservices.length,
    ContextMapWizardStage.c4Model => catalog.c4Architecture.containers.length,
  };

  /// Retourne l'ensemble des catégories d'artefacts modérables pour [stage].
  static Set<ReverseSpecArtifactKind> artifactKindsForStage(
    ContextMapWizardStage stage,
  ) => switch (stage) {
    ContextMapWizardStage.capabilityMap =>
      ContextMapModerationTracker.capabilityMapKinds,
    ContextMapWizardStage.boundedContexts =>
      ContextMapModerationTracker.boundedContextsKinds,
    ContextMapWizardStage.contextMap =>
      ContextMapModerationTracker.contextMapKinds,
    ContextMapWizardStage.applications =>
      ContextMapModerationTracker.applicationsKinds,
    ContextMapWizardStage.c4Model => ContextMapModerationTracker.c4ModelKinds,
  };

  /// Compte les éléments ajoutés ou modifiés (IA / Reverse Spec / Reverse
  /// Design) en attente de validation pour [stage] dans [catalog].
  static int pendingModerationCountForStage(
    DomainCatalog catalog,
    ContextMapWizardStage stage, {
    ReverseSpecModerationRegistry? prunedRegistry,
  }) {
    final reg =
        prunedRegistry ?? ContextMapModerationTracker.pruneToExisting(catalog);
    return reg.pendingCountForKinds(artifactKindsForStage(stage));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final prunedModeration = ContextMapModerationTracker.pruneToExisting(
      catalog,
    );
    final stages = ContextMapWizardStage.values.where((stage) {
      final notionId = ContextMapWizardNotions.forStageName(stage.name);
      if (notionId == null) return true;
      return SpecForgePageVisibilityScope.isNotionVisible(
        context,
        descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
        notionId: notionId,
      );
    }).toList();
    if (stages.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      key: const ValueKey('context-map-wizard-stepper'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < stages.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: _ContextMapStepTile(
                stage: stages[i],
                stepNumber: i + 1,
                itemCount: itemCountForStage(catalog, stages[i]),
                pendingModerationCount: pendingModerationCountForStage(
                  catalog,
                  stages[i],
                  prunedRegistry: prunedModeration,
                ),
                isActive: currentStage == stages[i],
                onTap: disabled ? null : () => onSelectStage(stages[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContextMapStepTile extends StatelessWidget {
  const _ContextMapStepTile({
    required this.stage,
    required this.stepNumber,
    required this.itemCount,
    required this.pendingModerationCount,
    required this.isActive,
    required this.onTap,
  });

  final ContextMapWizardStage stage;
  final int stepNumber;
  final int itemCount;
  final int pendingModerationCount;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final showAgentSubtitle =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.stepperAgentSubtitle,
        );
    final showCounts =
        !isLight &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.stepperCounts,
        );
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
      badgeKey: ValueKey('context-map-step-badge-${stage.name}'),
      count: showCounts ? itemCount : 0,
      isActive: isActive,
      child: InkWell(
        key: ValueKey('context-map-step-tile-${stage.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          key: ValueKey('context-map-step-card-${stage.name}'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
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
                        color: isActive
                            ? colors.onPrimary
                            : colors.onSecondary,
                      )
                    : Text(
                        '$stepNumber',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stage.shortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                    if (showAgentSubtitle)
                      Text(
                        stage.agentTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: fgColor.withValues(alpha: 0.8),
                        ),
                      ),
                    if (isExpert)
                      Text(
                        '${stage.name} · $itemCount',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: fgColor.withValues(alpha: 0.65),
                        ),
                      ),
                  ],
                ),
              ),
              if (pendingModerationCount > 0) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message:
                      '$pendingModerationCount élément(s) ajouté(s) ou modifié(s) à valider sur cette étape',
                  child: Container(
                    key: ValueKey('context-map-step-pending-${stage.name}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF4A3208)
                          : const Color(0xFFFFF3CD),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (isDark
                                ? const Color(0xFFFFD54F)
                                : const Color(0xFF8A5300))
                            .withValues(alpha: 0.55),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 3,
                      children: [
                        Icon(
                          Icons.rate_review_outlined,
                          size: 11,
                          color: isDark
                              ? const Color(0xFFFFD54F)
                              : const Color(0xFF8A5300),
                        ),
                        Text(
                          '$pendingModerationCount',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? const Color(0xFFFFD54F)
                                : const Color(0xFF8A5300),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Construit les actions rapides contextuelles proposées au-dessus de la zone de
/// saisie du chat IA selon l'étape [stage], le [catalog], le domaine filtré
/// ([focusedDomain]) et le Bounded Context sélectionné ([selectedBoundedContext]).
List<SpecChatQuickAction> buildContextMapStageQuickActions({
  required ContextMapWizardStage stage,
  required DomainCatalog catalog,
  required ValueChanged<String> onSendPrompt,
  FunctionalDomain? focusedDomain,
  BoundedContext? selectedBoundedContext,
}) {
  final domainScope = focusedDomain == null
      ? 'l’ensemble du workspace'
      : 'le domaine applicatif « ${focusedDomain.name} » (${focusedDomain.domainCode})';
  final scopedBcs = focusedDomain == null
      ? catalog.boundedContexts
      : catalog.boundedContextsForDomain(focusedDomain.id);
  final scopedServices = focusedDomain == null
      ? catalog.microservices
      : catalog.microservices
            .where((s) => s.domainId == focusedDomain.id)
            .toList();
  final scopedBcIds = <String>{for (final bc in scopedBcs) bc.id};
  final scopedCaps = catalog.enterpriseCapabilities.where((c) {
    if (!c.isActive) return false;
    if (focusedDomain == null) return true;
    return c.linkedDomainIds.contains(focusedDomain.id) ||
        c.linkedBoundedContextIds.any(scopedBcIds.contains) ||
        (c.linkedDomainIds.isEmpty && c.linkedBoundedContextIds.isEmpty);
  }).toList();

  final hasCaps = scopedCaps.isNotEmpty;
  final hasFunctionsOrProducts =
      catalog.businessFunctions.isNotEmpty || catalog.products.isNotEmpty;
  final hasStreamsOrProcesses =
      catalog.valueStreams.isNotEmpty || catalog.businessProcesses.isNotEmpty;
  final hasBcs = scopedBcs.isNotEmpty;
  final hasRels = catalog.contextMapRelations.isNotEmpty;
  final hasDeps = catalog.contextDependencies.isNotEmpty;
  final hasC4 = catalog.c4Architecture.containers.isNotEmpty;
  final hasServiceFunctions = scopedServices.any(
    (s) => s.capabilities.isNotEmpty,
  );

  final capsWithoutBcCount = scopedCaps
      .where((c) => c.linkedBoundedContextIds.isEmpty)
      .length;
  final capsWithoutFunctionsCount = scopedCaps
      .where((c) => c.linkedSystemCapabilityIds.isEmpty)
      .length;
  final bcsWithoutUbiquitousCount = scopedBcs
      .where((bc) => bc.ubiquitousLanguageSummary.trim().isEmpty)
      .length;
  final bcsWithoutLinksCount = scopedBcs
      .where((bc) => bc.capabilityIds.isEmpty || bc.systemIds.isEmpty)
      .length;
  final bcsWithApisOrEventsCount = scopedBcs
      .where(
        (bc) => bc.exposedApis.isNotEmpty || bc.publishedEvents.isNotEmpty,
      )
      .length;
  final orphanInternalApps = scopedServices
      .where(
        (s) =>
            !s.kind.isExternal &&
            catalog.boundedContextsForService(s.id).isEmpty,
      )
      .toList();
  final c4ComponentsCount = catalog.c4Architecture.components.length;
  final c4IncompleteTechCount =
      catalog.c4Architecture.containers
          .where((c) => c.technology.trim().isEmpty)
          .length +
      catalog.c4Architecture.relations
          .where((r) => r.technology.trim().isEmpty)
          .length;

  return switch (stage) {
    ContextMapWizardStage.capabilityMap => <SpecChatQuickAction>[
      SpecChatQuickAction(
        id: 'cm-qa-cap-discover',
        label: hasCaps
            ? 'Enrichir la cartographie métier'
            : 'Cartographie métier complète',
        tooltip:
            'Proposer ou enrichir la Capability Map (L1/L2), les Fonctions Métier, Chaînes de Valeur, Produits et Processus Métier',
        icon: Icons.grid_view_rounded,
        isPrimary: true,
        onPressed: () => onSendPrompt(
          'Analyse $domainScope et propose la cartographie métier complète : Capability Map (L1/L2), Fonctions Métier, Chaînes de Valeur (Value Streams), Produits et Processus Métier (avec Owner Team, maturité, classification Core / Supporting / Generic et liens entre couches).',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-cap-functions-products',
        label: hasFunctionsOrProducts
            ? 'Enrichir Fonctions & Produits'
            : 'Fonctions & Produits',
        tooltip:
            'Qualifier les Fonctions Métier et Produits (Owner Team / Product Owner, classification, maturité) et les relier aux Capabilities et Bounded Contexts',
        icon: Icons.inventory_2_outlined,
        onPressed: () => onSendPrompt(
          'Qualifie les Fonctions Métier (`upsertBusinessFunctions`) et les Produits (`upsertProducts`) sur $domainScope (Owner Team / Product Owner, maturité, classification Core / Supporting / Generic) en les reliant aux Capabilities L1/L2, Domaines, Bounded Contexts et applicatifs.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-cap-value-streams',
        label: hasStreamsOrProcesses
            ? 'Enrichir Value Streams & Processus'
            : 'Value Streams & Processus',
        tooltip:
            'Modéliser les Chaînes de Valeur (segment client, étapes, outcomes) et les Processus Métier reliés aux Capabilities et Bounded Contexts',
        icon: Icons.route_outlined,
        onPressed: () => onSendPrompt(
          'Modélise les Chaînes de Valeur (`upsertValueStreams` : segment client, étapes ordonnées et outcomes) et les Processus Métier (`upsertBusinessProcesses` : déclencheur, étapes, résultat) sur $domainScope en les reliant aux Capabilities L1/L2, Bounded Contexts et applicatifs.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-cap-classify',
        label: 'Arbitrer Core / Supporting / Generic',
        tooltip:
            'Challenger la classification stratégique DDD des capabilities pour orienter build vs buy',
        icon: Icons.tune_rounded,
        onPressed: () => onSendPrompt(
          'Audite la classification Core / Supporting / Generic de nos capabilities et produits sur $domainScope : signale les capacités génériques à acheter/mutualiser et les cœurs métier à investir.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-cap-align-bc',
        label: capsWithoutBcCount > 0
            ? 'Relier aux BC ($capsWithoutBcCount sans BC)'
            : 'Relier aux Bounded Contexts',
        tooltip:
            'Associer Capabilities, Fonctions, Produits, Value Streams et Processus aux Bounded Contexts qui les réalisent',
        icon: Icons.link_rounded,
        onPressed: () => onSendPrompt(
          'Relie chaque capability, fonction métier, produit, chaîne de valeur et processus de $domainScope aux Bounded Contexts correspondants et signale tout élément orphelin ou porté par plusieurs contextes.',
        ),
      ),
      if (hasCaps || hasServiceFunctions)
        SpecChatQuickAction(
          id: 'cm-qa-cap-align-syscaps',
          label: hasCaps && capsWithoutFunctionsCount > 0
              ? 'Relier aux fonctions ($capsWithoutFunctionsCount)'
              : 'Relier aux Fonctions applicatives',
          tooltip:
              'Inspecter les fonctions applicatives des applicatifs et compléter les liens ArchiMate Realization (`linkedSystemCapabilityIds`)',
          icon: Icons.extension_outlined,
          onPressed: () => onSendPrompt(
            'Consulte les applicatifs et leurs fonctions applicatives (`list_domain_systems_and_capabilities`) sur $domainScope, puis relie chaque Business Capability L1/L2 aux fonctions applicatives qui la réalisent (`linkedSystemCapabilityIds` dans `upsertCapabilities`) et signale les fonctions orphelines ou trop génériques.',
          ),
        ),
      if (hasCaps)
        SpecChatQuickAction(
          id: 'cm-qa-cap-audit-hierarchy',
          label: 'Auditer doublons & L1/L2',
          tooltip:
              'Vérifier la séparation Business Capability vs Application Function, fusionner les doublons et compléter les sous-capabilities L2',
          icon: Icons.account_tree_outlined,
          onPressed: () => onSendPrompt(
            'Audite la Capability Map de $domainScope : détecte les doublons, signale ou retire toute pseudo-capability qui relève d’une fonction technique ou d’un écran, et propose un découpage L1 → L2 cohérent et métier (`upsertCapabilities` / `removeCapabilityIds`).',
          ),
        ),
      if (hasCaps)
        SpecChatQuickAction(
          id: 'cm-qa-cap-maturity',
          label: 'Maturité & roadmap',
          tooltip:
              'Qualifier la maturité (Existante, En évolution, Cible, À décommissionner) et repérer les trous de couverture',
          icon: Icons.timeline_rounded,
          onPressed: () => onSendPrompt(
            'Évalue et mets à jour la maturité (`existing`, `evolving`, `target`, `decommissioning`) des Business Capabilities sur $domainScope, puis identifie les capacités sans couverture applicative ou en recouvrement redondant.',
          ),
        ),
    ],
    ContextMapWizardStage.boundedContexts => <SpecChatQuickAction>[
      SpecChatQuickAction(
        id: 'cm-qa-bc-slice',
        label: hasBcs
            ? 'Affiner le découpage BC'
            : 'Découper en Bounded Contexts',
        tooltip:
            'Proposer les Bounded Contexts DDD avec Owner Team, Core/Supporting/Generic et langage ubiquitaire',
        icon: Icons.workspaces_outline,
        isPrimary: true,
        onPressed: () => onSendPrompt(
          'Propose un découpage en Bounded Contexts DDD pour $domainScope avec pour chacun : Owner Team, classification Core / Supporting / Generic, langage ubiquitaire et applicatifs rattachés.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-bc-apis-events',
        label: selectedBoundedContext != null
            ? 'Compléter APIs & Events (${selectedBoundedContext.code})'
            : 'Recenser APIs exposées & Events publiés',
        tooltip:
            'Compléter les APIs synchrones exposées (protocole, endpoint, SLA) et les événements métier publiés',
        icon: Icons.api_rounded,
        onPressed: () => onSendPrompt(
          selectedBoundedContext != null
              ? 'Complète le Bounded Context « ${selectedBoundedContext.name} » (${selectedBoundedContext.code}) : Owner Team, APIs exposées (protocole, endpoint, SLA) et Events publiés (canal, payload clé).'
              : 'Recense et complète les APIs exposées (protocole, endpoint, SLA) et les Events publiés (canal, payload clé) pour chaque Bounded Context sur $domainScope.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-bc-teams',
        label: 'Aligner Owner Teams',
        tooltip:
            'Vérifier la cohérence Team Topologies entre équipes propriétaires et frontières de Bounded Contexts',
        icon: Icons.groups_outlined,
        onPressed: () => onSendPrompt(
          'Vérifie l’alignement Owner Team ↔ Bounded Contexts sur $domainScope (principes Team Topologies / loi de Conway inversée) et propose les équipes propriétaires manquantes.',
        ),
      ),
      if (hasBcs)
        SpecChatQuickAction(
          id: 'cm-qa-bc-ubiquitous',
          label: selectedBoundedContext != null
              ? 'Langage ubiquitaire (${selectedBoundedContext.code})'
              : (bcsWithoutUbiquitousCount > 0
                    ? 'Langage ubiquitaire ($bcsWithoutUbiquitousCount)'
                    : 'Langage ubiquitaire'),
          tooltip:
              'Formaliser le langage ubiquitaire (`ubiquitousLanguageSummary`) et détecter les homonymes ambigus entre contextes',
          icon: Icons.menu_book_outlined,
          onPressed: () => onSendPrompt(
            selectedBoundedContext != null
                ? 'Formalise le langage ubiquitaire (`ubiquitousLanguageSummary`) du Bounded Context « ${selectedBoundedContext.name} » (${selectedBoundedContext.code}) en croisant le glossaire et les contrats du domaine, et signale les termes homonymes ambigus avec les autres contextes.'
                : 'Formalise et complète `ubiquitousLanguageSummary` pour chaque Bounded Context de $domainScope en croisant le glossaire et les contrats métier, et signale les homonymes ambigus entre contextes.',
          ),
        ),
      if (scopedBcs.length >= 2)
        SpecChatQuickAction(
          id: 'cm-qa-bc-boundaries',
          label: 'Auditer périmètres & doublons',
          tooltip:
              'Repérer les God Contexts, nano-contextes et chevauchements de responsabilités entre Bounded Contexts',
          icon: Icons.balance_outlined,
          onPressed: () => onSendPrompt(
            'Audite les frontières des Bounded Contexts sur $domainScope : détecte les God Contexts, nano-contextes et responsabilités chevauchantes, puis propose les scissions ou fusions pertinentes.',
          ),
        ),
      if (hasBcs && (hasCaps || scopedServices.isNotEmpty))
        SpecChatQuickAction(
          id: 'cm-qa-bc-align-caps-apps',
          label: bcsWithoutLinksCount > 0
              ? 'Relier Capabilities & Apps ($bcsWithoutLinksCount)'
              : 'Relier Capabilities & Apps',
          tooltip:
              'Aligner `capabilityIds` et `systemIds` de chaque Bounded Context avec la Capability Map et les applicatifs existants',
          icon: Icons.link_rounded,
          onPressed: () => onSendPrompt(
            'Aligne `capabilityIds` et `systemIds` de chaque Bounded Context de $domainScope avec les Business Capabilities et les applicatifs existants (`upsertBoundedContexts`), et signale tout BC sans capability ou sans applicatif.',
          ),
        ),
    ],
    ContextMapWizardStage.contextMap => <SpecChatQuickAction>[
      SpecChatQuickAction(
        id: 'cm-qa-rel-propose',
        label: hasRels
            ? 'Compléter relations DDD'
            : 'Générer le Context Map DDD',
        tooltip:
            'Proposer les relations Upstream/Downstream (OHS/PL, ACL, Customer-Supplier, Conformist, Shared Kernel…)',
        icon: Icons.account_tree_rounded,
        isPrimary: true,
        onPressed: () => onSendPrompt(
          'Construis le Context Map DDD sur $domainScope : définis les relations Upstream/Downstream (OHS/PL, ACL, Customer-Supplier, Conformist, Shared Kernel, Partnership) avec modes sync/async et contrats/events consommés.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-rel-deps',
        label: 'Cartographier dépendances externes',
        tooltip:
            'Identifier les dépendances critiques vers les systèmes tiers, outils OSS et autres contextes',
        icon: Icons.hub_outlined,
        onPressed: () => onSendPrompt(
          'Recense les dépendances techniques et externes critiques sur $domainScope (APIs tierces, brokers, bases partagées, batchs) avec criticité, protocole et contrat.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-rel-audit',
        label: 'Auditer couplage & ACL',
        tooltip:
            'Détecter les anti-patterns (Shared DB, Conformist risqué, Big Ball of Mud, cycles de dépendances)',
        icon: Icons.health_and_safety_outlined,
        onPressed: () => onSendPrompt(
          'Audite le Context Map de $domainScope : détecte les couplages forts (bases partagées, dépendances circulaires, Conformist sur systèmes externes) et recommande où poser des Anti-Corruption Layers (ACL).',
        ),
      ),
      if (hasBcs)
        SpecChatQuickAction(
          id: 'cm-qa-rel-from-apis',
          label: bcsWithApisOrEventsCount > 0
              ? 'Déduire flux des APIs & Events'
              : 'Déduire flux des contrats',
          tooltip:
              'Croiser les APIs exposées, événements publiés et contrats du domaine pour générer les relations DDD et dépendances manquantes',
          icon: Icons.sync_alt_rounded,
          onPressed: () => onSendPrompt(
            'Croise les `exposedApis`, `publishedEvents` des Bounded Contexts et les contrats entrants/sortants sur $domainScope (via tes outils) pour déduire et créer les relations DDD (`upsertRelations`) et dépendances techniques (`upsertDependencies`) manquantes.',
          ),
        ),
      if (hasRels || hasDeps)
        SpecChatQuickAction(
          id: 'cm-qa-rel-risks',
          label: 'Analyser impacts & SPOF',
          tooltip:
              'Repérer les goulots d’étranglement, dépendances critiques synchrones et proposer des découplages asynchrones',
          icon: Icons.shield_outlined,
          onPressed: () => onSendPrompt(
            'Analyse la résilience et les risques du Context Map sur $domainScope : identifie les SPOF, chaînes synchrones critiques et points de forte centralité, puis propose les découplages asynchrones (events, outbox, ACL) et niveaux de criticité adaptés.',
          ),
        ),
      if (hasRels)
        SpecChatQuickAction(
          id: 'cm-qa-rel-rationale',
          label: 'Justifier patterns DDD',
          tooltip:
              'Compléter la justification, le mode sync/async et le contrat échangé sur chaque relation stratégique DDD',
          icon: Icons.gavel_outlined,
          onPressed: () => onSendPrompt(
            'Enrichis et justifie chaque relation DDD du Context Map sur $domainScope (`upsertRelations` : rationale du pattern OHS/PL, ACL, CS, Shared Kernel…, mode sync/async et contrat/événement échangé) et signale les relations sous-documentées.',
          ),
        ),
    ],
    ContextMapWizardStage.applications => <SpecChatQuickAction>[
      SpecChatQuickAction(
        id: 'cm-qa-app-map',
        label: 'Mapper Applicatifs ↔ BC',
        tooltip:
            'Rattacher chaque Front, BFF, Microservice et Monolithe à son Bounded Context propriétaire',
        icon: Icons.apps_rounded,
        isPrimary: true,
        onPressed: () => onSendPrompt(
          'Aligne les applicatifs existants (Fronts, BFF, Microservices, Monolithes) avec les Bounded Contexts de $domainScope en mettant à jour leurs `systemIds` et en signalant les services orphelins ou chevauchants.',
        ),
      ),
      if (orphanInternalApps.isNotEmpty)
        SpecChatQuickAction(
          id: 'cm-qa-app-orphans',
          label:
              'Rattacher ${orphanInternalApps.length} orphelin${orphanInternalApps.length > 1 ? 's' : ''}',
          tooltip:
              'Rattacher les applicatifs internes sans Bounded Context (${orphanInternalApps.map((s) => s.name).take(4).join(', ')}${orphanInternalApps.length > 4 ? '…' : ''})',
          icon: Icons.link_off_rounded,
          onPressed: () => onSendPrompt(
            'Les ${orphanInternalApps.length} applicatif(s) interne(s) suivant(s) ne sont rattachés à aucun Bounded Context sur $domainScope : ${orphanInternalApps.map((s) => '« ${s.name} » (${s.id})').join(', ')}. Rattache-les aux Bounded Contexts existants (`upsertBoundedContexts`) ou propose un nouveau Bounded Context pertinent.',
          ),
        ),
      if (scopedServices.length >= 2)
        SpecChatQuickAction(
          id: 'cm-qa-app-merge-dups',
          label: 'Fusionner doublons',
          tooltip:
              'Détecter les applicatifs redondants ou alias et les fusionner proprement via `mergeSystems`',
          icon: Icons.merge_type_rounded,
          onPressed: () => onSendPrompt(
            'Audite la liste des applicatifs sur $domainScope pour détecter les doublons, alias ou entrées génériques redondantes (ex. applicatif générique vs API/CLI), et propose leur fusion propre via `mergeSystems` (avec remappage des BC, dépendances, fonctions applicatives et C4).',
          ),
        ),
      if (hasCaps && scopedServices.isNotEmpty)
        SpecChatQuickAction(
          id: 'cm-qa-app-cap-matrix',
          label: 'Couvrir matrice Cap. × Apps',
          tooltip:
              'Analyser la couverture Capabilities × Applicatifs, repérer trous/doublons et compléter les liens ArchiMate',
          icon: Icons.grid_on_rounded,
          onPressed: () => onSendPrompt(
            'Analyse la matrice Business Capabilities × Applicatifs sur $domainScope (via `list_domain_systems_and_capabilities`) : identifie les trous de couverture et doublons fonctionnels entre applicatifs, puis complète `linkedSystemCapabilityIds` sur `upsertCapabilities`.',
          ),
        ),
      SpecChatQuickAction(
        id: 'cm-qa-app-external-oss',
        label: 'Qualifier externes & OSS',
        tooltip:
            'Recenser et qualifier les applications externes (fournisseur/éditeur) et outils open-source du SI',
        icon: Icons.cloud_outlined,
        onPressed: () => onSendPrompt(
          'Recense et qualifie les applications externes (`externalApp` avec éditeur/fournisseur `vendor`) et outils open-source (`openSourceTool`) sur $domainScope via `upsertSystems`, et complète leurs dépendances critiques (`upsertDependencies`).',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-app-boundaries',
        label: 'Vérifier granularité services',
        tooltip:
            'Analyser si la granularité des applicatifs est cohérente avec les frontières des Bounded Contexts',
        icon: Icons.compare_arrows_rounded,
        onPressed: () => onSendPrompt(
          'Évalue la granularité des applicatifs sur $domainScope par rapport aux Bounded Contexts (monolithe distribué, services trop couplés, BFF manquant) sans inventer de système inexistant.',
        ),
      ),
    ],
    ContextMapWizardStage.c4Model => <SpecChatQuickAction>[
      SpecChatQuickAction(
        id: 'cm-qa-c4-generate',
        label: hasC4
            ? 'Enrichir C4 Context & Container'
            : 'Générer le Modèle C4',
        tooltip:
            'Construire les acteurs, conteneurs (Web, BFF, API, DB, Broker) et flux C4 depuis les Bounded Contexts et applicatifs',
        icon: Icons.view_in_ar_outlined,
        isPrimary: true,
        onPressed: () => onSendPrompt(
          'Construis et complète le Modèle C4 (Niveau 1 System Context et Niveau 2 Container Diagram) pour $domainScope : acteurs, conteneurs rattachés aux Bounded Contexts et flux protocolaires.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-c4-infra',
        label: 'Ajouter BDD, Brokers & Caches',
        tooltip:
            'Compléter les conteneurs d’infrastructure (bases de données par BC, message broker, cache) dans les System Boundaries',
        icon: Icons.storage_rounded,
        onPressed: () => onSendPrompt(
          'Complète les conteneurs d’infrastructure manquants dans le C4 Container Diagram de $domainScope (bases de données dédiées par Bounded Context, bus d’événements, caches) et leurs flux de lecture/écriture.',
        ),
      ),
      SpecChatQuickAction(
        id: 'cm-qa-c4-coherence',
        label: 'Vérifier cohérence Context Map ↔ C4',
        tooltip:
            'Contrôler que chaque relation DDD et dépendance du Context Map est cohérente avec les flux C4',
        icon: Icons.fact_check_outlined,
        onPressed: () => onSendPrompt(
          'Vérifie la cohérence entre le Context Map (relations DDD & dépendances) et le Modèle C4 sur $domainScope, puis corrige ou complète les flux C4 manquants.',
        ),
      ),
      if (hasC4)
        SpecChatQuickAction(
          id: 'cm-qa-c4-l3-components',
          label: c4ComponentsCount > 0
              ? 'Enrichir Composants C4 L3 ($c4ComponentsCount)'
              : 'Détailler Composants C4 L3',
          tooltip:
              'Générer ou enrichir les composants internes C4 Niveau 3 (`upsertComponents` : Controllers, Use Cases, Repositories, Adapters)',
          icon: Icons.widgets_outlined,
          onPressed: () => onSendPrompt(
            'Détaille les composants internes C4 Niveau 3 (`c4Architecture.upsertComponents` : Controllers, Use Cases, Repositories, Adapters, Workers) pour les conteneurs clés / Core de $domainScope.',
          ),
        ),
      if (hasC4)
        SpecChatQuickAction(
          id: 'cm-qa-c4-tech-security',
          label: c4IncompleteTechCount > 0
              ? 'Protocoles & sécurité ($c4IncompleteTechCount)'
              : 'Protocoles & sécurité',
          tooltip:
              'Compléter `technology`, protocoles (REST/HTTPS, gRPC, Kafka/PubSub, OIDC/OAuth2) et sécurité sur les conteneurs et relations C4',
          icon: Icons.security_outlined,
          onPressed: () => onSendPrompt(
            'Complète les technologies, protocoles (REST/HTTPS, gRPC, Kafka/PubSub, SQL/NoSQL) et mécanismes d’authentification/sécurité (OIDC/OAuth2, mTLS, IAM) sur les conteneurs et relations C4 incomplets de $domainScope.',
          ),
        ),
      SpecChatQuickAction(
        id: 'cm-qa-c4-actors-ext',
        label: 'Acteurs & externes (C4 L1)',
        tooltip:
            'Vérifier l’exhaustivité des personas (`Person` / `Person_Ext`) et systèmes tiers en bordure du SI',
        icon: Icons.people_outline_rounded,
        onPressed: () => onSendPrompt(
          'Vérifie et complète le diagramme C4 Niveau 1 (System Context) sur $domainScope : personas métier (`upsertActors` internes et externes), systèmes tiers (`externalSystem`) et interactions principales.',
        ),
      ),
    ],
  };
}

/// Icône associée à chaque [ContextMapFocusKind] dans les puces et boutons de
/// focus prioritaire IA.
IconData iconForContextMapFocusKind(ContextMapFocusKind kind) => switch (kind) {
  ContextMapFocusKind.capability => Icons.grid_view_rounded,
  ContextMapFocusKind.businessFunction => Icons.account_balance_outlined,
  ContextMapFocusKind.product => Icons.inventory_2_outlined,
  ContextMapFocusKind.valueStream => Icons.route_outlined,
  ContextMapFocusKind.businessProcess => Icons.timeline_rounded,
  ContextMapFocusKind.boundedContext => Icons.workspaces_outline,
  ContextMapFocusKind.relation => Icons.account_tree_rounded,
  ContextMapFocusKind.dependency => Icons.hub_outlined,
  ContextMapFocusKind.application => Icons.apps_rounded,
  ContextMapFocusKind.c4Actor => Icons.person_outline_rounded,
  ContextMapFocusKind.c4Container => Icons.view_in_ar_outlined,
  ContextMapFocusKind.c4Relation => Icons.sync_alt_rounded,
};

/// Bouton compact partagé permettant d'ajouter ou de retirer un élément des
/// 5 étapes du wizard Urbanisation & Context Map dans le focus prioritaire IA.
class ContextMapFocusToggleButton extends StatelessWidget {
  /// Crée un bouton de ciblage focus IA pour [item].
  const ContextMapFocusToggleButton({
    required this.item,
    required this.isFocused,
    required this.onToggle,
    this.iconSize = 15,
    super.key,
  });

  /// Artefact ciblé.
  final ContextMapFocusItem item;

  /// Indique si [item] fait actuellement partie du scope prioritaire IA.
  final bool isFocused;

  /// Callback basculant l'état de focus.
  final VoidCallback onToggle;

  /// Taille de l'icône.
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      key: ValueKey('cm-focus-btn-${item.focusKey}'),
      tooltip: isFocused
          ? 'Retirer « ${item.label} » du focus IA'
          : 'Cibler « ${item.label} » dans le focus IA',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      iconSize: iconSize,
      color: isFocused ? colors.primary : colors.onSurfaceVariant,
      onPressed: onToggle,
      icon: Icon(
        isFocused
            ? Icons.center_focus_strong_rounded
            : Icons.center_focus_weak_outlined,
      ),
    );
  }
}
