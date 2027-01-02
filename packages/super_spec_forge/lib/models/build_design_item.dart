/// Modèles immuables de projection des items de design porteurs des indicateurs
/// d'avancement ([ContractStage] / [ContractStatus]) et des métadonnées
/// d'évolution inter-itérations (`badge_only`) pour Construire, agrégés par
/// domaine fonctionnel ([BuildDomainDesignItems]).
library;

import 'package:flutter/foundation.dart';

import '../services/contract_delivery_tracker.dart';
import '../services/design_evolution_analyzer.dart';
import 'domain_catalog.dart';
import 'domain_contracts.dart';
import 'domain_iteration_snapshot.dart';
import 'frontend_design_spec.dart';
import 'usecase_orchestration_spec.dart';
import 'value_object_spec.dart';

/// Catégorie d'élément de conception suivi dans l'espace Build.
enum BuildDesignItemKind {
  /// Value Object atomique ou composite ([ValueObjectSpec], Domaine ou Shared Kernel).
  valueObject(
    sectionTitle: 'Value Objects',
    shortLabel: 'Value Object',
    pluralLabel: 'Value Objects',
  ),

  /// Entrée issue du catalogue `Modèles & Contrats` ([DomainContracts]).
  model(
    sectionTitle: 'Modèles & Contrats',
    shortLabel: 'Modèle',
    pluralLabel: 'Modèles',
  ),

  /// Cas d'usage applicatif CQRS ([ApplicationUseCaseSpec]).
  useCase(
    sectionTitle: 'Cas d’usage',
    shortLabel: 'Use Case',
    pluralLabel: 'Use Cases',
  ),

  /// Saga orchestrée ou chorégraphiée ([OrchestrationSagaSpec]).
  saga(sectionTitle: 'Sagas', shortLabel: 'Saga', pluralLabel: 'Sagas'),

  /// Composant UI réutilisable du Design System Frontend ([FrontendUiComponentSpec]).
  uiComponent(
    sectionTitle: 'Composants UI',
    shortLabel: 'Composant UI',
    pluralLabel: 'Composants UI',
  ),

  /// Écran ou vue Frontend ([FrontendScreenDesignSpec]).
  frontScreen(
    sectionTitle: 'Écrans & Vues',
    shortLabel: 'Écran Front',
    pluralLabel: 'Écrans Front',
  ),

  /// Route typée Frontend ([FrontendRouteSpec]).
  frontRoute(
    sectionTitle: 'Routes Front',
    shortLabel: 'Route Front',
    pluralLabel: 'Routes Front',
  ),

  /// Guard de navigation Frontend ([FrontendRouteGuardSpec]).
  frontGuard(
    sectionTitle: 'Guards Navigation',
    shortLabel: 'Guard',
    pluralLabel: 'Guards',
  );

  const BuildDesignItemKind({
    required this.sectionTitle,
    required this.shortLabel,
    required this.pluralLabel,
  });

  /// Titre de la section repliable dans la vue Build.
  final String sectionTitle;

  /// Libellé court utilisé dans les filtres et infobulles.
  final String shortLabel;

  /// Libellé pluriel court utilisé dans les puces de filtre rapide.
  final String pluralLabel;
}

/// Condition de filtrage applicable individuellement à une étape ([ContractStage]).
enum BuildStageFlagFilter {
  /// Étape à l'état « À faire » ([ContractStatus.pending]).
  pending(label: 'À faire', shortLabel: 'À faire'),

  /// Étape à l'état « En cours » ([ContractStatus.inProgress]).
  inProgress(label: 'En cours', shortLabel: 'En cours'),

  /// Étape à l'état « Terminé » ([ContractStatus.done]).
  done(label: 'Terminé', shortLabel: 'Terminé'),

  /// Étape non encore terminée (`À faire` ou `En cours`, soit `!= done`).
  notDone(label: 'Non terminé', shortLabel: '≠ Terminé');

  const BuildStageFlagFilter({required this.label, required this.shortLabel});

  /// Libellé complet affiché dans le menu du flag d'étape.
  final String label;

  /// Libellé compact affiché sur la puce active du flag d'étape.
  final String shortLabel;

  /// Indique si le statut réel [status] satisfait cette condition.
  bool matches(ContractStatus status) => switch (this) {
    BuildStageFlagFilter.pending => status == ContractStatus.pending,
    BuildStageFlagFilter.inProgress => status == ContractStatus.inProgress,
    BuildStageFlagFilter.done => status == ContractStatus.done,
    BuildStageFlagFilter.notDone => status != ContractStatus.done,
  };
}

/// Élément de conception d'un domaine muni des 4 indicateurs d'avancement
/// (`Conception`, `Validation`, `Code`, `Livraison`) et d'un rapport optionnel
/// d'évolution vis-à-vis du jalon actif (politique non-intrusive `badge_only`).
@immutable
class BuildDesignItem {
  /// Crée un item de suivi Build.
  BuildDesignItem({
    required this.domainId,
    required this.id,
    required this.kind,
    required this.name,
    this.subtitle = '',
    this.version = '0.0.1',
    this.primaryBadge = '',
    this.secondaryBadge = '',
    this.groupName = '',
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    this.valueObjectScope,
    this.evolution,
    this.serviceId,
    this.serviceName,
    this.isModifiedSinceDelivery = false,
  }) : states = Map<ContractStage, ContractStatus>.unmodifiable(states);

  /// Identifiant du domaine fonctionnel propriétaire.
  final String domainId;

  /// Identifiant stable de l'entrée dans son référentiel d'origine.
  final String id;

  /// Catégorie de l'item (`valueObject`, `model`, `useCase`, `saga`).
  final BuildDesignItemKind kind;

  /// Nom principal (nom technique du VO, nom DSL du contrat, nom du Use Case ou de la Saga).
  final String name;

  /// Titre fonctionnel optionnel affiché sous [name] lorsqu'il en diffère.
  final String subtitle;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// Badge principal (`composite` / type primitif, type DSL `model`/`dto`…, ou code `UC-xxx` / `SAGA-xxx`).
  final String primaryBadge;

  /// Badge secondaire (version `v0.0.1`, `Shared Kernel`, qualification `Command`/`Query` ou coordination).
  final String secondaryBadge;

  /// Rubrique ou contexte de rattachement (catégorie VO, rubrique DSL ou Bounded Context).
  final String groupName;

  /// États d'avancement par étape, reflétant strictement les états persistés
  /// sans rétrogradation automatique en cas d'évolution (`badge_only`).
  final Map<ContractStage, ContractStatus> states;

  /// Portée d'origine lorsque [kind] vaut [BuildDesignItemKind.valueObject] (`domain` ou `shared`).
  final ValueObjectScope? valueObjectScope;

  /// Rapport d'évolution et d'impact vis-à-vis du jalon d'itération actif.
  final ArtifactEvolutionReport? evolution;

  /// Identifiant optionnel du service ou applicatif propriétaire (`null` = Domaine global / partagé).
  final String? serviceId;

  /// Libellé lisible du service propriétaire (résolu depuis le catalogue lorsque disponible).
  final String? serviceName;

  /// Vrai pour un contrat modifié après sa livraison.
  final bool isModifiedSinceDelivery;

  /// État d'évolution de l'item par rapport au jalon actif ([ArtifactEvolutionState.noBaseline] par défaut).
  ArtifactEvolutionState get evolutionState =>
      evolution?.state ?? ArtifactEvolutionState.noBaseline;

  /// Indique si l'item requiert une attention d'implémentation suite à évolution (`added`, `modified` ou `impacted`).
  bool get isEvolved => evolutionState.isActionable;

  /// Version sémantique capturée dans le jalon de référence (`null` si nouveau ou sans jalon).
  String? get baselineVersion => evolution?.baselineVersion;

  /// Niveau d'incrément SemVer effectif détecté depuis le jalon ([SemVerBump.none] par défaut).
  SemVerBump get effectiveBump => evolution?.effectiveBump ?? SemVerBump.none;

  /// Retourne le statut de [stage] ([ContractStatus.pending] par défaut).
  ///
  /// Un contrat modifié après sa livraison est à livrer de nouveau : sa
  /// livraison est lue « En cours », sans que [states] soit modifié.
  ContractStatus statusOf(ContractStage stage) =>
      isModifiedSinceDelivery && stage == ContractStage.delivery
      ? ContractStatus.inProgress
      : states[stage] ?? ContractStatus.pending;

  /// Nombre d'étapes terminées ([ContractStatus.done]).
  int get doneStagesCount => ContractStage.values
      .where((stage) => statusOf(stage) == ContractStatus.done)
      .length;

  /// Nombre d'étapes en cours ([ContractStatus.inProgress]).
  int get inProgressStagesCount => ContractStage.values
      .where((stage) => statusOf(stage) == ContractStatus.inProgress)
      .length;

  /// Vérifie les invariants de l'item.
  void validate() {
    if (domainId.trim().isEmpty) {
      throw const FormatException('BuildDesignItem.domainId requis.');
    }
    if (id.trim().isEmpty) {
      throw const FormatException('BuildDesignItem.id requis.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('BuildDesignItem.name requis.');
    }
  }

  /// Indique si l'item correspond à la recherche libre [rawQuery].
  bool matchesQuery(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q) ||
        version.toLowerCase().contains(q) ||
        primaryBadge.toLowerCase().contains(q) ||
        secondaryBadge.toLowerCase().contains(q) ||
        groupName.toLowerCase().contains(q) ||
        kind.sectionTitle.toLowerCase().contains(q) ||
        kind.shortLabel.toLowerCase().contains(q) ||
        (valueObjectScope?.label.toLowerCase().contains(q) ?? false) ||
        (serviceName?.toLowerCase().contains(q) ?? false);
  }

  /// Indique si l'item est prêt pour l'implémentation Code
  /// (`Validation == Terminé` et `Code != Terminé`).
  bool get isCodeReady =>
      statusOf(ContractStage.validation) == ContractStatus.done &&
      statusOf(ContractStage.code) != ContractStatus.done;

  /// Indique si l'item satisfait le filtre combiné [stage] / [status].
  ///
  /// - Si [stage] et [status] sont fournis : l'étape [stage] doit valoir [status].
  /// - Si seul [status] est fourni : au moins une étape doit valoir [status].
  /// - Si seul [stage] est fourni : l'étape [stage] doit être démarrée ou terminée
  ///   (différente de [ContractStatus.pending]).
  bool matchesStageFilter({ContractStage? stage, ContractStatus? status}) {
    if (stage == null && status == null) return true;
    if (stage != null && status != null) {
      return statusOf(stage) == status;
    }
    if (status != null) {
      return ContractStage.values.any((s) => statusOf(s) == status);
    }
    return statusOf(stage!) != ContractStatus.pending;
  }

  /// Indique si l'item satisfait tous les flags par étape définis dans [stageFlags].
  bool matchesStageFlags(Map<ContractStage, BuildStageFlagFilter> stageFlags) {
    if (stageFlags.isEmpty) return true;
    for (final entry in stageFlags.entries) {
      if (!entry.value.matches(statusOf(entry.key))) {
        return false;
      }
    }
    return true;
  }

  /// Indique si l'item satisfait le filtre d'évolution [filter] ou [actionableOnly].
  bool matchesEvolutionFilter(
    ArtifactEvolutionState? filter, {
    bool actionableOnly = false,
  }) {
    if (actionableOnly) {
      return evolutionState.isActionable;
    }
    if (filter != null) {
      return evolutionState == filter;
    }
    return true;
  }

  /// Copie modifiée.
  BuildDesignItem copyWith({
    String? domainId,
    String? id,
    BuildDesignItemKind? kind,
    String? name,
    String? subtitle,
    String? version,
    String? primaryBadge,
    String? secondaryBadge,
    String? groupName,
    Map<ContractStage, ContractStatus>? states,
    ValueObjectScope? valueObjectScope,
    bool clearValueObjectScope = false,
    ArtifactEvolutionReport? evolution,
    bool clearEvolution = false,
    String? serviceId,
    bool clearServiceId = false,
    String? serviceName,
    bool clearServiceName = false,
  }) => BuildDesignItem(
    domainId: domainId ?? this.domainId,
    id: id ?? this.id,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    subtitle: subtitle ?? this.subtitle,
    version: version ?? this.version,
    primaryBadge: primaryBadge ?? this.primaryBadge,
    secondaryBadge: secondaryBadge ?? this.secondaryBadge,
    groupName: groupName ?? this.groupName,
    states: states ?? this.states,
    valueObjectScope: clearValueObjectScope
        ? null
        : (valueObjectScope ?? this.valueObjectScope),
    evolution: clearEvolution ? null : (evolution ?? this.evolution),
    serviceId: clearServiceId ? null : (serviceId ?? this.serviceId),
    serviceName: clearServiceName ? null : (serviceName ?? this.serviceName),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BuildDesignItem &&
          other.domainId == domainId &&
          other.id == id &&
          other.kind == kind &&
          other.name == name &&
          other.subtitle == subtitle &&
          other.version == version &&
          other.primaryBadge == primaryBadge &&
          other.secondaryBadge == secondaryBadge &&
          other.groupName == groupName &&
          other.valueObjectScope == valueObjectScope &&
          other.evolution == evolution &&
          other.serviceId == serviceId &&
          other.serviceName == serviceName &&
          other.isModifiedSinceDelivery == isModifiedSinceDelivery &&
          mapEquals(other.states, states);

  @override
  int get hashCode => Object.hash(
    domainId,
    id,
    kind,
    name,
    subtitle,
    version,
    primaryBadge,
    secondaryBadge,
    groupName,
    valueObjectScope,
    evolution,
    serviceId,
    serviceName,
    Object.hashAllUnordered([
      for (final e in states.entries) Object.hash(e.key, e.value),
    ]),
  );
}

/// Vue agrégée immuable des items de design d'un [FunctionalDomain] enrichie
/// des Value Objects visibles et de l'analyse d'évolution vis-à-vis du jalon actif.
@immutable
class BuildDomainDesignItems {
  /// Crée la projection Build d'un domaine.
  BuildDomainDesignItems({
    required this.domainId,
    required this.domainName,
    required this.domainCode,
    List<BuildDesignItem> valueObjects = const <BuildDesignItem>[],
    List<BuildDesignItem> models = const <BuildDesignItem>[],
    List<BuildDesignItem> useCases = const <BuildDesignItem>[],
    List<BuildDesignItem> sagas = const <BuildDesignItem>[],
    List<BuildDesignItem> uiComponents = const <BuildDesignItem>[],
    List<BuildDesignItem> frontScreens = const <BuildDesignItem>[],
    List<BuildDesignItem> frontRoutes = const <BuildDesignItem>[],
    List<BuildDesignItem> frontGuards = const <BuildDesignItem>[],
    this.baselineSnapshot,
    List<ArtifactEvolutionReport> removedArtifacts =
        const <ArtifactEvolutionReport>[],
  }) : valueObjects = List<BuildDesignItem>.unmodifiable(valueObjects),
       models = List<BuildDesignItem>.unmodifiable(models),
       useCases = List<BuildDesignItem>.unmodifiable(useCases),
       sagas = List<BuildDesignItem>.unmodifiable(sagas),
       uiComponents = List<BuildDesignItem>.unmodifiable(uiComponents),
       frontScreens = List<BuildDesignItem>.unmodifiable(frontScreens),
       frontRoutes = List<BuildDesignItem>.unmodifiable(frontRoutes),
       frontGuards = List<BuildDesignItem>.unmodifiable(frontGuards),
       removedArtifacts = List<ArtifactEvolutionReport>.unmodifiable(
         removedArtifacts,
       );

  /// Extrait tous les Value Objects (Domaine + Shared Kernel non masqués),
  /// modèles/contrats, cas d'usage, sagas, composants UI et écrans Frontend de
  /// [domain], en y attachant les rapports d'évolution sans jamais altérer les
  /// états d'avancement (`badge_only`).
  factory BuildDomainDesignItems.fromDomain(
    FunctionalDomain domain, {
    DomainCatalog? catalog,
    DomainIterationSnapshot? baselineOverride,
    DomainEvolutionReport? evolutionReport,
    String? targetApplicationId,
  }) {
    final effectiveEvolution =
        evolutionReport ??
        DesignEvolutionAnalyzer.analyzeDomain(
          domain: domain,
          catalog: catalog,
          baselineOverride: baselineOverride,
        );

    final resolvedTargetService = targetApplicationId == null
        ? null
        : catalog?.serviceById(targetApplicationId);
    final includeBackend =
        resolvedTargetService == null || resolvedTargetService.kind.isBackend;
    final includeFrontend =
        resolvedTargetService == null || resolvedTargetService.kind.isFrontend;
    String? resolveServiceName(String? id) => catalog?.serviceById(id)?.name;

    final resolvedVos = includeBackend
        ? _resolveVisibleValueObjects(domain, catalog)
        : const <ResolvedValueObject>[];
    final valueObjects = <BuildDesignItem>[
      for (final resolved in resolvedVos)
        if (resolved.scope == ValueObjectScope.shared ||
            resolved.spec.matchesService(targetApplicationId))
          () {
            final vo = resolved.spec;
            final scope = resolved.scope;
            final trimmedLabel = vo.name.trim();
            final category = vo.category.trim().isEmpty
                ? 'Domaine applicatif'
                : vo.category.trim();
            return BuildDesignItem(
              domainId: domain.id,
              id: vo.id,
              kind: BuildDesignItemKind.valueObject,
              name: vo.technicalName,
              subtitle:
                  trimmedLabel.isNotEmpty && trimmedLabel != vo.technicalName
                  ? trimmedLabel
                  : '',
              version: vo.version,
              primaryBadge: vo.isComposite
                  ? 'composite'
                  : vo.primitiveType.dslKeyword,
              secondaryBadge: scope == ValueObjectScope.shared
                  ? 'Shared Kernel · v${vo.version}'
                  : 'v${vo.version}',
              groupName: scope == ValueObjectScope.shared
                  ? 'Shared Kernel · $category'
                  : category,
              states: vo.states,
              valueObjectScope: scope,
              evolution: effectiveEvolution.valueObjects[vo.id],
              serviceId: scope == ValueObjectScope.shared ? null : vo.serviceId,
              serviceName: scope == ValueObjectScope.shared
                  ? null
                  : resolveServiceName(vo.serviceId),
            );
          }(),
    ];

    final contracts = domain.contracts;
    final models = <BuildDesignItem>[];
    if (includeBackend && contracts != null) {
      for (final group in contracts.groups) {
        for (final node in group.children) {
          final detail = contracts.details[node.id] ?? ContractDetails.defaults;
          if (!detail.matchesService(targetApplicationId)) continue;
          final trimmedTitle = detail.title.trim();
          models.add(
            BuildDesignItem(
              domainId: domain.id,
              id: node.id,
              kind: BuildDesignItemKind.model,
              name: node.name,
              subtitle: trimmedTitle == node.name ? '' : trimmedTitle,
              version: detail.version,
              primaryBadge: node.type,
              secondaryBadge: 'v${detail.version}',
              groupName: group.name,
              states: detail.states,
              isModifiedSinceDelivery: contracts.isModifiedSinceDelivery(
                node.id,
              ),
              evolution: effectiveEvolution.models[node.id],
              serviceId: detail.serviceId,
              serviceName: resolveServiceName(detail.serviceId),
            ),
          );
        }
      }
    }

    final orchestration = domain.useCaseOrchestration;
    final useCases = <BuildDesignItem>[
      if (includeBackend && orchestration != null)
        for (final uc in orchestration.useCases)
          if (uc.matchesService(targetApplicationId))
            BuildDesignItem(
              domainId: domain.id,
              id: uc.id,
              kind: BuildDesignItemKind.useCase,
              name: uc.name.trim().isNotEmpty
                  ? uc.name.trim()
                  : uc.title.trim(),
              subtitle:
                  uc.title.trim().isNotEmpty && uc.title.trim() != uc.name.trim()
                  ? uc.title.trim()
                  : '',
              version: uc.version,
              primaryBadge: uc.code,
              secondaryBadge: '${uc.cqrsType.label} · v${uc.version}',
              groupName: uc.boundedContext,
              states: uc.states,
              evolution: effectiveEvolution.useCases[uc.id],
              serviceId: uc.serviceId,
              serviceName: resolveServiceName(uc.serviceId),
            ),
    ];

    final sagas = <BuildDesignItem>[
      if (includeBackend && orchestration != null)
        for (final saga in orchestration.sagas)
          if (saga.matchesService(targetApplicationId))
            BuildDesignItem(
              domainId: domain.id,
              id: saga.id,
              kind: BuildDesignItemKind.saga,
              name: saga.name.trim().isNotEmpty
                  ? saga.name.trim()
                  : saga.title.trim(),
              subtitle:
                  saga.title.trim().isNotEmpty &&
                      saga.title.trim() != saga.name.trim()
                  ? saga.title.trim()
                  : '',
              version: saga.version,
              primaryBadge: saga.code,
              secondaryBadge:
                  '${saga.coordinationMode.label} · v${saga.version}',
              groupName: saga.boundedContexts.join(', '),
              states: saga.states,
              evolution: effectiveEvolution.sagas[saga.id],
              serviceId: saga.serviceId,
              serviceName: resolveServiceName(saga.serviceId),
            ),
    ];

    final frontendDesign = domain.frontendDesign;
    final uiComponents = <BuildDesignItem>[
      if (includeFrontend && frontendDesign != null)
        for (final comp in frontendDesign.componentsForApplication(
          targetApplicationId,
        ))
          BuildDesignItem(
            domainId: domain.id,
            id: comp.id,
            kind: BuildDesignItemKind.uiComponent,
            name: comp.technicalName,
            subtitle: comp.name,
            version: comp.version,
            primaryBadge: comp.atomicLevel.label,
            secondaryBadge: comp.figmaRef?.isNotEmpty == true
                ? 'Figma · ${comp.figmaRef!.status.label}'
                : 'v${comp.version}',
            groupName: 'Design System',
            states: comp.states,
            serviceId: comp.applicationId,
            serviceName: resolveServiceName(comp.applicationId),
          ),
    ];

    final frontScreens = <BuildDesignItem>[
      if (includeFrontend && frontendDesign != null)
        for (final scr in frontendDesign.screensForApplication(
          targetApplicationId,
        ))
          BuildDesignItem(
            domainId: domain.id,
            id: scr.id,
            kind: BuildDesignItemKind.frontScreen,
            name: scr.technicalName,
            subtitle: scr.name,
            version: scr.version,
            primaryBadge: scr.code.isNotEmpty ? scr.code : scr.pattern.label,
            secondaryBadge: scr.routePath,
            groupName: scr.pattern.label,
            states: scr.states,
            serviceId: scr.applicationId,
            serviceName: resolveServiceName(scr.applicationId),
          ),
    ];

    final frontRoutes = <BuildDesignItem>[
      if (includeFrontend && frontendDesign != null)
        for (final route in frontendDesign.navigation.routesForApplication(
          targetApplicationId,
        ))
          BuildDesignItem(
            domainId: domain.id,
            id: route.id,
            kind: BuildDesignItemKind.frontRoute,
            name: route.technicalName,
            subtitle: route.name,
            version: route.version,
            primaryBadge: route.isPublic ? 'Publique' : route.presentation.label,
            secondaryBadge: route.path,
            groupName:
                frontendDesign.navigation.shellById(route.shellId)?.name ??
                'Navigation',
            states: route.states,
            serviceId: route.applicationId,
            serviceName: resolveServiceName(route.applicationId),
          ),
    ];

    final frontGuards = <BuildDesignItem>[
      if (includeFrontend && frontendDesign != null)
        for (final guard in frontendDesign.navigation.guardsForApplication(
          targetApplicationId,
        ))
          BuildDesignItem(
            domainId: domain.id,
            id: guard.id,
            kind: BuildDesignItemKind.frontGuard,
            name: guard.technicalName,
            subtitle: guard.name,
            version: guard.version,
            primaryBadge: guard.kind.label,
            secondaryBadge: 'P${guard.priority} · ${guard.failureAction.label}',
            groupName: 'Navigation · Guards',
            states: guard.states,
            serviceId: guard.applicationId,
            serviceName: resolveServiceName(guard.applicationId),
          ),
    ];

    return BuildDomainDesignItems(
      domainId: domain.id,
      domainName: domain.name,
      domainCode: domain.domainCode,
      valueObjects: valueObjects,
      models: models,
      useCases: useCases,
      sagas: sagas,
      uiComponents: uiComponents,
      frontScreens: frontScreens,
      frontRoutes: frontRoutes,
      frontGuards: frontGuards,
      baselineSnapshot: effectiveEvolution.baseline,
      removedArtifacts: effectiveEvolution.removedArtifacts,
    );
  }

  static List<ResolvedValueObject> _resolveVisibleValueObjects(
    FunctionalDomain domain,
    DomainCatalog? catalog,
  ) {
    final resolved = <ResolvedValueObject>[];
    final seenTechNames = <String>{};
    for (final vo in domain.valueObjects) {
      seenTechNames.add(vo.technicalName.toLowerCase());
      resolved.add(
        ResolvedValueObject(
          spec: vo,
          scope: ValueObjectScope.domain,
          domainId: domain.id,
        ),
      );
    }
    if (catalog != null) {
      for (final vo in catalog.sharedValueObjects) {
        if (seenTechNames.add(vo.technicalName.toLowerCase())) {
          resolved.add(
            ResolvedValueObject(spec: vo, scope: ValueObjectScope.shared),
          );
        }
      }
    }
    return resolved;
  }

  /// Identifiant du domaine.
  final String domainId;

  /// Nom affiché du domaine.
  final String domainName;

  /// Code canonique du domaine.
  final String domainCode;

  /// Value Objects visibles du domaine (Domaine + Shared Kernel non masqués).
  final List<BuildDesignItem> valueObjects;

  /// Entrées issues de `Modèles & Contrats`.
  final List<BuildDesignItem> models;

  /// Entrées issues des Use Cases applicatifs.
  final List<BuildDesignItem> useCases;

  /// Entrées issues des Sagas d'orchestration / chorégraphie.
  final List<BuildDesignItem> sagas;

  /// Composants UI réutilisables issus du Design System Frontend du domaine.
  final List<BuildDesignItem> uiComponents;

  /// Écrans, vues et formulaires issus de la conception Frontend du domaine.
  final List<BuildDesignItem> frontScreens;

  /// Routes typées issues de la conception Navigation Frontend du domaine.
  final List<BuildDesignItem> frontRoutes;

  /// Guards de navigation issus de la conception Navigation Frontend du domaine.
  final List<BuildDesignItem> frontGuards;

  /// Jalon d'itération actif servant de baseline de comparaison (`null` si aucun).
  final DomainIterationSnapshot? baselineSnapshot;

  /// Artefacts présents dans [baselineSnapshot] mais supprimés dans l'état courant.
  final List<ArtifactEvolutionReport> removedArtifacts;

  /// Combinaison prédéfinie de flags correspondant au filtre « Code ready »
  /// (`Validation == Terminé` et `Code != Terminé`).
  static const Map<ContractStage, BuildStageFlagFilter> codeReadyStageFlags =
      <ContractStage, BuildStageFlagFilter>{
        ContractStage.validation: BuildStageFlagFilter.done,
        ContractStage.code: BuildStageFlagFilter.notDone,
      };

  /// Indique si un jalon de baseline est actif pour cette projection.
  bool get hasBaseline => baselineSnapshot != null;

  /// Nombre d'éléments prêts pour le code (`Validation == Terminé` et `Code != Terminé`).
  int get codeReadyCount => allItems.where((item) => item.isCodeReady).length;

  /// Nombre d'éléments nécessitant une action suite à évolution (`added`, `modified`, `impacted`).
  int get actionableCount => allItems.where((item) => item.isEvolved).length;

  /// Nombre total d'éléments de conception dans ce domaine.
  int get totalCount =>
      valueObjects.length +
      models.length +
      useCases.length +
      sagas.length +
      uiComponents.length +
      frontScreens.length +
      frontRoutes.length +
      frontGuards.length;

  /// Indique si le domaine ne contient encore aucun élément de conception.
  bool get isEmpty => totalCount == 0;

  /// Tous les items du domaine, toutes catégories confondues.
  Iterable<BuildDesignItem> get allItems sync* {
    yield* valueObjects;
    yield* models;
    yield* useCases;
    yield* sagas;
    yield* uiComponents;
    yield* frontScreens;
    yield* frontRoutes;
    yield* frontGuards;
  }

  /// Items de la catégorie [kind] sans filtrage.
  List<BuildDesignItem> itemsOf(BuildDesignItemKind kind) => switch (kind) {
    BuildDesignItemKind.valueObject => valueObjects,
    BuildDesignItemKind.model => models,
    BuildDesignItemKind.useCase => useCases,
    BuildDesignItemKind.saga => sagas,
    BuildDesignItemKind.uiComponent => uiComponents,
    BuildDesignItemKind.frontScreen => frontScreens,
    BuildDesignItemKind.frontRoute => frontRoutes,
    BuildDesignItemKind.frontGuard => frontGuards,
  };

  /// Retourne les items de [kind] filtrés par recherche, catégorie, avancement,
  /// flags par étape et évolution.
  List<BuildDesignItem> filterItems(
    BuildDesignItemKind kind, {
    String query = '',
    BuildDesignItemKind? kindFilter,
    ContractStage? stageFilter,
    ContractStatus? statusFilter,
    Map<ContractStage, BuildStageFlagFilter> stageFlags =
        const <ContractStage, BuildStageFlagFilter>{},
    ArtifactEvolutionState? evolutionFilter,
    bool actionableOnly = false,
  }) {
    if (kindFilter != null && kindFilter != kind) {
      return const <BuildDesignItem>[];
    }
    final source = itemsOf(kind);
    if (query.trim().isEmpty &&
        stageFilter == null &&
        statusFilter == null &&
        stageFlags.isEmpty &&
        evolutionFilter == null &&
        !actionableOnly) {
      return source;
    }
    return [
      for (final item in source)
        if (item.matchesQuery(query) &&
            item.matchesStageFilter(stage: stageFilter, status: statusFilter) &&
            item.matchesStageFlags(stageFlags) &&
            item.matchesEvolutionFilter(
              evolutionFilter,
              actionableOnly: actionableOnly,
            ))
          item,
    ];
  }

  /// Alias de [filterItems] filtrant les items de [kind] selon la recherche,
  /// l'avancement, les flags par étape et l'état d'évolution inter-itérations.
  List<BuildDesignItem> filteredItemsOf(
    BuildDesignItemKind kind, {
    String query = '',
    BuildDesignItemKind? kindFilter,
    ContractStage? stageFilter,
    ContractStatus? statusFilter,
    Map<ContractStage, BuildStageFlagFilter> stageFlags =
        const <ContractStage, BuildStageFlagFilter>{},
    ArtifactEvolutionState? evolutionFilter,
    bool actionableOnly = false,
  }) => filterItems(
    kind,
    query: query,
    kindFilter: kindFilter,
    stageFilter: stageFilter,
    statusFilter: statusFilter,
    stageFlags: stageFlags,
    evolutionFilter: evolutionFilter,
    actionableOnly: actionableOnly,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BuildDomainDesignItems &&
          other.domainId == domainId &&
          other.domainName == domainName &&
          other.domainCode == domainCode &&
          other.baselineSnapshot == baselineSnapshot &&
          listEquals(other.valueObjects, valueObjects) &&
          listEquals(other.models, models) &&
          listEquals(other.useCases, useCases) &&
          listEquals(other.sagas, sagas) &&
          listEquals(other.uiComponents, uiComponents) &&
          listEquals(other.frontScreens, frontScreens) &&
          listEquals(other.frontRoutes, frontRoutes) &&
          listEquals(other.frontGuards, frontGuards) &&
          listEquals(other.removedArtifacts, removedArtifacts);

  @override
  int get hashCode => Object.hash(
    domainId,
    domainName,
    domainCode,
    baselineSnapshot,
    Object.hashAll(valueObjects),
    Object.hashAll(models),
    Object.hashAll(useCases),
    Object.hashAll(sagas),
    Object.hashAll(uiComponents),
    Object.hashAll(frontScreens),
    Object.hashAll(frontRoutes),
    Object.hashAll(frontGuards),
    Object.hashAll(removedArtifacts),
  );
}
