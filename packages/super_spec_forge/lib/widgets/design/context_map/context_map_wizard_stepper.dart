/// Barre de navigation horizontale des 5 étapes de l'atelier d'urbanisme
/// (sur le modèle de [SpecWizardStepper]) et générateur d'actions rapides
/// contextualisées pour le chat IA Architecte ([ContextMapWizardStage],
/// [ContextMapWizardStepper], [buildContextMapStageQuickActions]).
library;

import 'package:material_ui/material_ui.dart';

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
  final hasCaps = catalog.enterpriseCapabilities.isNotEmpty;
  final hasFunctionsOrProducts =
      catalog.businessFunctions.isNotEmpty || catalog.products.isNotEmpty;
  final hasStreamsOrProcesses =
      catalog.valueStreams.isNotEmpty || catalog.businessProcesses.isNotEmpty;
  final hasBcs = catalog.boundedContexts.isNotEmpty;
  final hasRels = catalog.contextMapRelations.isNotEmpty;
  final hasC4 = catalog.c4Architecture.containers.isNotEmpty;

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
        label: 'Relier aux Bounded Contexts',
        tooltip:
            'Associer Capabilities, Fonctions, Produits, Value Streams et Processus aux Bounded Contexts qui les réalisent',
        icon: Icons.link_rounded,
        onPressed: () => onSendPrompt(
          'Relie chaque capability, fonction métier, produit, chaîne de valeur et processus de $domainScope aux Bounded Contexts correspondants et signale tout élément orphelin ou porté par plusieurs contextes.',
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
    ],
  };
}
