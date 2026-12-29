/// Générateurs des prompts IA autonomes dédiés aux stacks **BFF** et **Front
/// (Web / Mobile — Clean Architecture)** ([buildDomainStackSectionPrompt],
/// [buildDomainStackSectionGroup]).
library;

import '../../../models/build_design_item.dart';
import '../../../models/build_tech_stack_profile.dart';
import '../../../models/business_object_model_preferences.dart';
import '../../../models/company_glossary.dart';
import '../../../models/domain_catalog.dart';
import '../../spec_storage_slug.dart';
import 'bff_design_prompt_sections.dart';
import 'frontend_design_prompt_builders.dart';
import 'prompt_evolution_sections.dart';
import 'prompt_generator_models.dart';
import 'prompt_markdown_sections.dart';
import 'prompt_yaml_header_builder.dart';

typedef _SectionPromptMeta = ({
  String kindLabel,
  String groupSubtitle,
  String architecture,
  String layer,
  String artifactType,
  String implSummary,
  String unitTestSummary,
  String implMission,
  List<String> implObjectives,
  String unitTestMission,
  List<String> unitTestObjectives,
});

_SectionPromptMeta _metaFor(
  BuildTechStackSection section,
  BuildTechStackType stackType,
) => switch (section) {
  BuildTechStackSection.bffContracts => (
    kindLabel: 'BFF · Contrats',
    groupSubtitle:
        'Endpoints BFF, DTO-in Zod, ViewModels façonnés par écran et erreurs RFC 7807',
    architecture: 'bff',
    layer: 'inbound',
    artifactType: 'bff-contracts',
    implSummary:
        'Endpoints BFF, validation Zod des entrées, ViewModels façonnés pour les écrans et mapping RFC 7807.',
    unitTestSummary:
        'Tests unitaires des contrôleurs BFF, schémas Zod d’entrée, mappers ViewModel et codes HTTP.',
    implMission:
        'Implémente les contrôleurs, schémas Zod d’entrée, ViewModels de sortie et mappers d’erreurs RFC 7807 du BFF pour ce domaine, sans jamais exposer les modèles internes downstream.',
    implObjectives: const <String>[
      'Définir les schémas Zod `dto-in/` (params, query, pagination, body).',
      'Concevoir les ViewModels (`view-models/`) strictement taillés pour les besoins des écrans clients.',
      'Implémenter les contrôleurs NestJS fins délégant aux Use Cases BFF et traduisant `BffError` en `ProblemDetails` RFC 7807.',
      'Documenter les endpoints et contrats de réponse en OpenAPI.',
    ],
    unitTestMission:
        'Écris la suite de tests unitaires couvrant la validation Zod, le façonnage des ViewModels et le mapping d’erreurs des contrôleurs BFF.',
    unitTestObjectives: const <String>[
      'Tester les payloads valides, valeurs par défaut et rejets Zod.',
      'Vérifier qu’aucun champ interne ou sensible n’est exposé dans les ViewModels.',
      'Vérifier les statuts HTTP et la structure RFC 7807 pour chaque `BffError`.',
    ],
  ),
  BuildTechStackSection.bffOrchestration => (
    kindLabel: 'BFF · Orchestration',
    groupSubtitle:
        'Use Cases BFF, agrégation parallèle fan-out/fan-in et dégradation gracieuse',
    architecture: 'bff',
    layer: 'orchestration',
    artifactType: 'bff-orchestration',
    implSummary:
        'Use Cases BFF, agrégation multi-services parallèle (fan-out/fan-in), fallbacks partiels et cache-aside.',
    unitTestSummary:
        'Tests unitaires d’orchestration BFF avec fakes downstream : nominal, pannes partielles, timeout et cache.',
    implMission:
        'Implémente les cas d’usage d’orchestration et agrégateurs BFF composant les appels microservices en parallèle avec dégradation gracieuse et retour Neverthrow `Result`.',
    implObjectives: const <String>[
      'Orchestrer les appels indépendants en parallèle (`Promise.all` / `Promise.allSettled`).',
      'Appliquer des fallbacks explicites pour les blocs secondaires sans bloquer l’écran principal.',
      'Assembler les réponses downstream vers les ViewModels sans réimplémenter de logique métier cœur.',
      'Intégrer la stratégie cache-aside (TTL explicite et invalidation sur mutation) lorsque pertinent.',
    ],
    unitTestMission:
        'Écris la suite de tests unitaires des Use Cases et agrégateurs BFF avec des fakes déterministes des ports downstream et du cache.',
    unitTestObjectives: const <String>[
      'Vérifier le cas nominal d’agrégation parallèle et la fidélité du ViewModel assemblé.',
      'Vérifier la dégradation gracieuse lorsqu’un service secondaire échoue ou expire.',
      'Vérifier la propagation `err(BffError)` sur panne d’un service critique et le comportement du cache.',
    ],
  ),
  BuildTechStackSection.bffDownstream => (
    kindLabel: 'BFF · Downstream',
    groupSubtitle:
        'Clients HTTP/gRPC downstream, Anti-Corruption Layer Zod et résilience',
    architecture: 'bff',
    layer: 'downstream',
    artifactType: 'bff-downstream',
    implSummary:
        'Ports et clients downstream typés, Anti-Corruption Layer Zod, timeout/retry/circuit-breaker et propagation des en-têtes.',
    unitTestSummary:
        'Tests unitaires des clients downstream (MockAgent/MSW) : ACL Zod, timeout, retry idempotent et circuit breaker.',
    implMission:
        'Implémente les ports, clients HTTP/gRPC et mappers Anti-Corruption Layer vers les microservices downstream avec politiques de résilience strictes.',
    implObjectives: const <String>[
      'Déclarer les interfaces abstraites dans `downstream/ports/` avec tokens DI explicites.',
      'Valider systématiquement chaque réponse downstream via Zod (`dto-in/`) avant mapping ACL.',
      'Appliquer timeout strict, retry idempotent (backoff + jitter) et circuit breaker par microservice.',
      'Propager `x-correlation-id`, `traceparent`, `Accept-Language` et l’authentification sans logger de secrets.',
    ],
    unitTestMission:
        'Écris la suite de tests unitaires des clients et adaptateurs downstream avec doublures réseau (`MockAgent` / MSW).',
    unitTestObjectives: const <String>[
      'Vérifier la validation Zod ACL et le rejet `DOWNSTREAM_CONTRACT_VIOLATION` sur contrat cassé.',
      'Vérifier la propagation des headers de corrélation et d’authentification.',
      'Vérifier timeout, retry uniquement sur requêtes idempotentes, et fail-fast du circuit breaker.',
    ],
  ),
  BuildTechStackSection.bffAuthSession => (
    kindLabel: 'BFF · Sécurité & Cache',
    groupSubtitle:
        'Auth BFF (sessions/cookies/JWT), CSRF, guards RBAC, cache Redis et rate-limiting',
    architecture: 'bff',
    layer: 'security-cache',
    artifactType: 'bff-auth-session',
    implSummary:
        'Guards d’authentification/RBAC, sessions BFF/CSRF, adaptateur cache Redis avec dégradation gracieuse et rate-limiting.',
    unitTestSummary:
        'Tests unitaires des guards 401/403, protection CSRF, rotation de session, cache Redis et rate-limiting 429.',
    implMission:
        'Implémente les mécanismes de sécurité BFF (guards, sessions/JWT, CSRF), le `CachePort` Redis résilient et les politiques de rate-limiting.',
    implObjectives: const <String>[
      'Protéger toutes les routes par défaut (opt-in `@Public()`), vérifier les permissions via guards RBAC.',
      'Sécuriser les cookies (`HttpOnly; Secure; SameSite=Lax`) et la protection CSRF sur mutations.',
      'Implémenter `CachePort` sur Redis avec clés versionnées/scopées utilisateur et bypass gracieux si Redis est indisponible.',
      'Configurer les quotas de rate-limiting avec en-tête `Retry-After`.',
    ],
    unitTestMission:
        'Écris les tests unitaires couvrant les guards d’authentification/permissions, le CSRF, les sessions, le cache Redis et le rate-limiting.',
    unitTestObjectives: const <String>[
      'Vérifier les retours 401, 403 et l’accès autorisé sur les guards.',
      'Vérifier le rejet CSRF et le comportement de rotation/expiration de session.',
      'Vérifier HIT/MISS/invalidation cache et la continuité de service lorsque Redis échoue.',
    ],
  ),
  BuildTechStackSection.frontData => (
    kindLabel: 'Front · Data & API',
    groupSubtitle:
        'DataSources remote/local, DTOs, mappers DTO ↔ Entity et Repositories Impl',
    architecture: 'clean-architecture',
    layer: 'data',
    artifactType: 'front-data',
    implSummary:
        'DataSources remote/local, DTOs JSON séparés du Domain, mappers purs et implémentations de Repositories traduisant les erreurs en Failure.',
    unitTestSummary:
        'Tests unitaires DTOs, mappers aller-retour, DataSources mockées et traduction exhaustive des erreurs réseau/cache.',
    implMission:
        'Implémente la couche Data de la feature : DTOs JSON, Mappers bidirectionnels DTO ↔ Entity, DataSources (API/BFF et cache local) et implémentations des Repositories du Domain.',
    implObjectives: const <String>[
      'Isoler les DTOs JSON dans `data/dtos/` sans aucune fuite vers `domain/` ou `presentation/`.',
      'Implémenter les mappers purs `DTO <-> Entity` reconstituant les Value Objects du Domain.',
      'Implémenter les DataSources remote (avec annulation propre) et local (cache avec TTL).',
      'Capturer 100 % des erreurs réseau/parsing/cache dans `RepositoryImpl` et les traduire en `Failure` typées.',
    ],
    unitTestMission:
        'Écris les tests unitaires de la couche Data avec des mocks des clients HTTP et du stockage local.',
    unitTestObjectives: const <String>[
      'Tester la sérialisation/désérialisation des DTOs (nominaux, champs optionnels, payloads invalides).',
      'Tester les mappers aller-retour DTO ↔ Entity.',
      'Tester chaque scénario d’erreur réseau/HTTP/timeout et le fallback cache offline dans `RepositoryImpl`.',
    ],
  ),
  BuildTechStackSection.frontState => (
    kindLabel: 'Front · State',
    groupSubtitle: stackType == BuildTechStackType.frontMobile
        ? 'Providers & Notifiers Riverpod, états immuables async, invalidation et annulation'
        : 'Store / State management front, actions async, sélecteurs et invalidation',
    architecture: 'clean-architecture',
    layer: 'state',
    artifactType: 'front-state',
    implSummary: stackType == BuildTechStackType.frontMobile
        ? 'Providers et Notifiers Riverpod immuables orchestrant les UseCases/Repositories avec annulation et invalidation.'
        : 'Store et actions asynchrones front orchestrant les UseCases/Repositories avec états immuables.',
    unitTestSummary: stackType == BuildTechStackType.frontMobile
        ? 'Tests isolés des Providers/Notifiers Riverpod via `ProviderContainer` et overrides.'
        : 'Tests unitaires du Store, sélecteurs et transitions d’états asynchrones.',
    implMission: stackType == BuildTechStackType.frontMobile
        ? 'Implémente les Providers et Notifiers/AsyncNotifiers Riverpod de la feature en orchestrant les UseCases/Repositories du Domain avec gestion propre du cycle de vie (`ref.onDispose`).'
        : 'Implémente la couche State Management / Store de la feature en orchestrant les UseCases/Repositories du Domain avec états immuables.',
    implObjectives: stackType == BuildTechStackType.frontMobile
        ? const <String>[
            'Exposer des états immuables (`AsyncValue<T>` ou `sealed class`) sans jamais référencer `BuildContext`.',
            'Injecter les Repositories/UseCases via providers dédiés overridables en test.',
            'Gérer l’annulation (`CancelToken` sur `ref.onDispose`) et l’invalidation ciblée après mutation.',
            'Prévoir des providers dérivés fins pour limiter les reconstructions UI.',
          ]
        : const <String>[
            'Modéliser des états immuables explicites (idle/loading/data/error).',
            'Orchestrer les UseCases/Repositories avec invalidation ou mise à jour optimiste + rollback.',
            'Exposer des sélecteurs dérivés mémorisés pour éviter les re-renders inutiles.',
          ],
    unitTestMission: stackType == BuildTechStackType.frontMobile
        ? 'Écris les tests unitaires des Providers et Notifiers Riverpod à l’aide de `ProviderContainer(overrides: [...])`.'
        : 'Écris les tests unitaires du Store et des actions asynchrones avec des fakes de repositories.',
    unitTestObjectives: const <String>[
      'Vérifier les transitions d’état `loading -> data` et `loading -> error`.',
      'Vérifier les mutations, invalidations dépendantes et rollbacks en cas d’échec.',
      'Vérifier le nettoyage/annulation à la destruction du conteneur/store.',
    ],
  ),
  BuildTechStackSection.frontPresentation => (
    kindLabel: 'Front · UI',
    groupSubtitle: stackType == BuildTechStackType.frontMobile
        ? 'Écrans, widgets Material 3, formulaires, états (loading/error/empty/data) et accessibilité'
        : 'Pages, composants Design System, formulaires, accessibilité WCAG et responsive',
    architecture: 'clean-architecture',
    layer: 'presentation',
    artifactType: 'front-presentation',
    implSummary:
        'Écrans/pages, composants réutilisables Design System, gestion des 4 états UI, formulaires et accessibilité.',
    unitTestSummary: stackType == BuildTechStackType.frontMobile
        ? 'Widget tests et Golden tests vérifiant les 4 états UI, interactions, responsive et accessibilité.'
        : 'Tests de composants UI vérifiant rendu des états, interactions formulaires et accessibilité.',
    implMission:
        'Implémente les écrans, formulaires et composants réutilisables de la feature en respectant le Design System, les 4 états UI (loading/error/empty/data) et l’accessibilité.',
    implObjectives: const <String>[
      'Découper les vues en composants atomiques réutilisables sans logique métier embarquée.',
      'Traiter explicitement les états `loading`, `empty`, `error` (avec action Réessayer) et `data`.',
      'Respecter strictement les tokens du thème/Design System (aucune couleur ni style hardcodé).',
      'Garantir accessibilité, responsive et identifiants/clés stables pour les tests automatisés.',
    ],
    unitTestMission:
        'Écris les tests de composants/widgets vérifiant chaque état visuel, les parcours formulaire et l’accessibilité.',
    unitTestObjectives: const <String>[
      'Vérifier le rendu des états `loading`, `empty`, `error` (+ clic Réessayer) et `data`.',
      'Vérifier la validation de formulaire, les actions utilisateur et les feedbacks (SnackBar/Alert).',
      'Vérifier l’absence d’overflow et la présence des labels sémantiques.',
    ],
  ),
  BuildTechStackSection.frontNavigation => (
    kindLabel: 'Front · Navigation',
    groupSubtitle: stackType == BuildTechStackType.frontMobile
        ? 'GoRouter, routes typées, ShellRoute, guards auth et deep links'
        : 'Routage web, layouts imbriqués, guards auth/RBAC et paramètres URL',
    architecture: 'clean-architecture',
    layer: 'navigation',
    artifactType: 'front-navigation',
    implSummary:
        'Configuration des routes typées, layouts/ShellRoute, guards d’authentification/permissions et gestion 404/deep links.',
    unitTestSummary:
        'Tests des guards de navigation, redirections auth, extraction de paramètres et fallback 404.',
    implMission:
        'Implémente le routage typé, les layouts partagés, les guards d’authentification/permissions et la gestion des deep links et erreurs de route.',
    implObjectives: const <String>[
      'Déclarer des routes typées sans chaînes magiques dispersées dans l’UI.',
      'Connecter les guards de redirection de manière réactive à l’état d’authentification.',
      'Valider les paramètres de chemin/requête et fournir une vue 404 explicite.',
    ],
    unitTestMission:
        'Écris les tests vérifiant les redirections de guards, l’accès autorisé, les deep links et la page 404.',
    unitTestObjectives: const <String>[
      'Utilisateur non authentifié → redirection vers login avec préservation de la destination.',
      'Utilisateur authentifié → accès nominal à la route de la feature.',
      'Paramètres invalides ou route inconnue → fallback contrôlé.',
    ],
  ),
  BuildTechStackSection.frontPlatform => (
    kindLabel: 'Mobile · Natifs & Offline',
    groupSubtitle:
        'Stockage sécurisé, connectivité/offline-first, permissions OS, push et lifecycle',
    architecture: 'clean-architecture',
    layer: 'platform',
    artifactType: 'front-platform',
    implSummary:
        'Ports et adaptateurs de services natifs (stockage sécurisé, connectivité, permissions, lifecycle) et synchronisation offline.',
    unitTestSummary:
        'Tests unitaires des services natifs et du comportement offline avec doublures des plugins OS.',
    implMission:
        'Implémente les ports abstraits et adaptateurs pour les capacités natives et la résilience offline-first, injectés via providers overridables.',
    implObjectives: const <String>[
      'Encapsuler stockage sécurisé, connectivité réseau, permissions et cycle de vie derrière des interfaces pures.',
      'Stocker les tokens exclusivement dans le stockage chiffré de l’OS.',
      'Exposer un flux réactif d’état réseau et une reprise idempotente des actions hors-ligne.',
    ],
    unitTestMission:
        'Écris les tests unitaires des adaptateurs natifs et de la synchronisation offline avec mocks des plugins plateforme.',
    unitTestObjectives: const <String>[
      'Tester les transitions online ↔ offline et la reprise des opérations en file.',
      'Tester lecture/écriture/suppression sécurisée et erreurs de coffre OS.',
      'Tester les 3 états de permission (`granted`, `denied`, `permanentlyDenied`).',
    ],
  ),
  _ => (
    kindLabel: stackType.shortLabel,
    groupSubtitle: section.labelFor(stackType),
    architecture: stackType.slug,
    layer: section.slug,
    artifactType: section.slug,
    implSummary: 'Implémentation de la couche ${section.labelFor(stackType)}.',
    unitTestSummary: 'Tests unitaires de la couche ${section.labelFor(stackType)}.',
    implMission:
        'Implémente la partie ${section.labelFor(stackType)} pour le domaine.',
    implObjectives: const <String>[
      'Respecter l’arborescence et les conventions de la stack technique configurée.',
    ],
    unitTestMission:
        'Écris les tests unitaires de la partie ${section.labelFor(stackType)}.',
    unitTestObjectives: const <String>[
      'Couvrir les cas nominaux, limites et cas d’erreur.',
    ],
  ),
};

/// Construit un prompt autonome (`Implémentation` ou `Test unitaire`) pour une
/// section spécialisée BFF ou Front.
BuildHexaPromptSpec buildDomainStackSectionPrompt({
  required FunctionalDomain domain,
  required BuildTechStackSection section,
  required BuildHexaPromptRole role,
  required PromptMetadataDates dates,
  required BuildTechStackProfile techStack,
  DomainCatalog? catalog,
  Microservice? targetService,
  String? targetApplicationId,
  List<BuildDesignItem> selectedItems = const <BuildDesignItem>[],
  CompanyGlossary? glossary,
  BusinessObjectModelPreferences? modelPreferences,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  final stackType = techStack.stackType;
  final meta = _metaFor(section, stackType);
  final sectionLabel = section.labelFor(stackType);
  final isImpl = role == BuildHexaPromptRole.implementation;
  final summary = isImpl ? meta.implSummary : meta.unitTestSummary;
  final title = '${domain.name} — $sectionLabel (${role.label})';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(null, section, role),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      '${domain.domainCode}-${section.slug}',
      role,
    ),
    title: title,
    version: '1.0.0',
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      meta.architecture,
      stackType.slug,
      techStack.code,
      domain.domainCode,
      section.slug,
      PromptYamlHeaderBuilder.roleSlug(role),
    ],
    generation: <String, String>{
      'architecture': meta.architecture,
      'stackType': stackType.slug,
      'stack': techStack.code,
      'section': section.slug,
      'layer': meta.layer,
      'role': PromptYamlHeaderBuilder.roleSlug(role),
      'artifactType': meta.artifactType,
      'artifactName': domain.domainCode,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final buf = StringBuffer()
    ..writeln('# Prompt IA — $title')
    ..writeln()
    ..writeln('## 1. Mission')
    ..writeln(isImpl ? meta.implMission : meta.unitTestMission)
    ..writeln();

  PromptEvolutionSections.writeDomainAdapterEvolutionSection(
    buf,
    decision: evolutionDecision,
    section: section,
    role: role,
  );

  if (isImpl) {
    PromptMarkdownSections.writeDomainContextSection(
      buf,
      domain,
      glossary,
      modelPreferences,
    );
  } else {
    buf
      ..writeln('## 2. Domaine ciblé')
      ..writeln('- **Domaine** : ${domain.name} (`${domain.domainCode}`)')
      ..writeln('- **Type de stack** : ${stackType.label} (`${techStack.name}`)')
      ..writeln();
  }

  buf.writeln('## 3. Exigences & Objectifs — $sectionLabel (${role.label})');
  for (final objective
      in (isImpl ? meta.implObjectives : meta.unitTestObjectives)) {
    buf.writeln('- $objective');
  }

  BffDesignPromptSections.writeSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    catalog: catalog,
    targetService: targetService,
    modelPreferences: modelPreferences,
  );
  if (section == BuildTechStackSection.frontPresentation) {
    FrontendDesignPromptSections.writeDomainFrontendPresentationSection(
      buf,
      domain: domain,
      techStack: techStack,
      role: role,
      targetService: targetService,
      targetApplicationId: targetApplicationId,
      selectedItems: selectedItems,
    );
  }
  if (section == BuildTechStackSection.frontNavigation) {
    FrontendDesignPromptSections.writeDomainFrontendNavigationSection(
      buf,
      domain: domain,
      techStack: techStack,
      role: role,
      targetService: targetService,
      targetApplicationId: targetApplicationId,
      selectedItems: selectedItems,
    );
  }

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: 'standalone:${section.name}:${role.name}',
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le groupe autonome complet (`Implémentation` + `Test unitaire`)
/// d'une section spécialisée BFF ou Front pour [domain].
BuildItemPromptGroup buildDomainStackSectionGroup({
  required FunctionalDomain domain,
  required BuildTechStackSection section,
  required PromptMetadataDates dates,
  required BuildTechStackProfile techStack,
  DomainCatalog? catalog,
  Microservice? targetService,
  String? targetApplicationId,
  List<BuildDesignItem> selectedItems = const <BuildDesignItem>[],
  CompanyGlossary? glossary,
  BusinessObjectModelPreferences? modelPreferences,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  final meta = _metaFor(section, techStack.stackType);
  return BuildItemPromptGroup.standalone(
    section: section,
    kindLabel: meta.kindLabel,
    subtitle: meta.groupSubtitle,
    domainCode: domain.domainCode,
    prompts: <BuildHexaPromptSpec>[
      buildDomainStackSectionPrompt(
        domain: domain,
        section: section,
        role: BuildHexaPromptRole.implementation,
        dates: dates,
        techStack: techStack,
        catalog: catalog,
        targetService: targetService,
        targetApplicationId: targetApplicationId,
        selectedItems: selectedItems,
        glossary: glossary,
        modelPreferences: modelPreferences,
        evolutionDecision: evolutionDecision,
      ),
      buildDomainStackSectionPrompt(
        domain: domain,
        section: section,
        role: BuildHexaPromptRole.unitTest,
        dates: dates,
        techStack: techStack,
        catalog: catalog,
        targetService: targetService,
        targetApplicationId: targetApplicationId,
        selectedItems: selectedItems,
        evolutionDecision: evolutionDecision,
      ),
    ],
  );
}
