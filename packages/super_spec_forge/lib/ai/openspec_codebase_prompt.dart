/// Prépare un prompt agentique Codebase ↔ OpenSpec (`specs/`) aligné sur
/// l'arborescence `domains/`, `use-cases/` et `architecture/`.
library;

import 'dart:convert';

import '../models/architecture_decision_record.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/spec_forge_project.dart';
import '../models/usecase_orchestration_spec.dart';

/// Mode d'intervention de l'agent IA sur le dépôt source et le dossier `specs/`.
enum OpenSpecCodebaseMode {
  /// Auditer le codebase et générer / mettre à jour les fichiers dans `specs/`.
  syncFromCodebase(
    'Synchroniser specs/ depuis le codebase',
    'Audite le dépôt réel et crée ou met à jour l’arborescence specs/ (domains, use-cases, architecture) sans inventer de comportement.',
  ),

  /// Implémenter ou compléter le codebase à partir des spécifications `specs/`.
  implementFromSpecs(
    'Implémenter depuis specs/',
    'Lit specs/domains/, specs/use-cases/ et specs/architecture/ puis implémente les modules, tests et adaptateurs manquants dans le codebase.',
  ),

  /// Audit en lecture seule de la conformité entre le codebase et `specs/`.
  verifyAlignment(
    'Vérifier conformité Codebase ↔ specs/',
    'Compare en lecture seule le code existant avec specs/ et produit un rapport d’écarts sourcé (fichiers, symboles, lignes).',
  );

  const OpenSpecCodebaseMode(this.label, this.description);

  /// Libellé court affiché dans le sélecteur de mode.
  final String label;

  /// Description concise du comportement attendu.
  final String description;
}

/// Construit le prompt Codebase ↔ OpenSpec à confier à une IA disposant d'un
/// accès au dépôt source.
String buildOpenSpecCodebasePrompt({
  OpenSpecCodebaseMode mode = OpenSpecCodebaseMode.syncFromCodebase,
  String specsRootPath = 'specs',
  String includedPaths = '',
  String excludedPaths = '',
  String instructions = '',
  List<FunctionalDomain> domains = const <FunctionalDomain>[],
  Microservice? selectedService,
  DomainCatalog? catalog,
  AdrCatalog? adrCatalog,
  SpecForgeProject? activeProject,
}) {
  final normalizedSpecsRoot = specsRootPath.trim().isEmpty
      ? 'specs'
      : specsRootPath.trim().replaceAll(RegExp(r'[\\/]+$'), '');

  final params = const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'mode': mode.name,
    'specsRoot': normalizedSpecsRoot,
    'includedPaths': includedPaths.trim(),
    'excludedPaths': excludedPaths.trim(),
    'instructions': instructions.trim(),
    'domains': [for (final d in domains) d.domainCode],
    if (selectedService != null) 'applicatif': selectedService.serviceCode,
  });

  final serviceId = selectedService?.id;
  final domainSummaries = StringBuffer();
  if (domains.isEmpty) {
    domainSummaries.writeln('- Aucun domaine pré-sélectionné : découvre tous les domaines et Bounded Contexts présents dans le dépôt.');
  } else {
    for (final domain in domains) {
      final contracts = domain.contracts ?? DomainContracts.empty;
      final contractsCount = contracts.groups
          .expand((g) => g.children)
          .where(
            (e) =>
                serviceId == null ||
                (contracts.details[e.id]?.matchesService(serviceId) ?? true),
          )
          .length;
      final vosCount = domain.valueObjects
          .where((v) => v.matchesService(serviceId))
          .length;
      final useCases =
          (domain.useCaseOrchestration?.useCases ??
                  const <ApplicationUseCaseSpec>[])
              .where((u) => u.matchesService(serviceId))
              .toList(growable: false);
      final inbound = domain.inboundEndpoints;
      final endpointsCount = inbound == null
          ? 0
          : inbound.endpoints
                .where(
                  (e) =>
                      serviceId == null ||
                      inbound.detailsFor(e.id).matchesService(serviceId),
                )
                .length;
      domainSummaries.writeln(
        '- `${domain.domainCode}` (**${domain.name}**) : '
        '$contractsCount modèle(s), $vosCount Value Object(s), '
        '${useCases.length} use case(s), $endpointsCount endpoint(s)',
      );
      if (useCases.isNotEmpty) {
        domainSummaries.writeln(
          '  - Use Cases connus : ${useCases.map((u) => '`${u.code} ${u.name}`').join(', ')}',
        );
      }
    }
  }

  final domainIds = <String>{for (final d in domains) d.id};
  final acceptedAdrs = (adrCatalog?.records ?? const <ArchitectureDecisionRecord>[])
      .where(
        (adr) =>
            adr.status == AdrStatus.accepted &&
            (adr.scope == AdrScope.workspace ||
                (adr.domainId != null && domainIds.contains(adr.domainId))),
      )
      .toList(growable: false);

  final adrSection = StringBuffer();
  if (acceptedAdrs.isEmpty) {
    adrSection.writeln('- Aucun ADR accepté injecté depuis SuperSpecForge ; recense les ADR existants dans le dépôt.');
  } else {
    for (final adr in acceptedAdrs) {
      adrSection.writeln(
        '- **${adr.code} — ${adr.title}** : ${adr.decision.trim().isNotEmpty ? adr.decision.trim() : adr.context.trim()}',
      );
    }
  }

  final serviceBlock = selectedService == null
      ? ''
      : '\n### Applicatif ciblé\n'
            '- **${selectedService.name}** (`${selectedService.serviceCode}`, ${selectedService.kind.label})'
            '${selectedService.description.trim().isNotEmpty ? ' — ${selectedService.description.trim()}' : ''}\n';

  final projectBlock = activeProject == null
      ? ''
      : '\n## Contexte projet SuperSpecForge\n'
            '- Projet : **${activeProject.name}**\n'
            '- Feature active : `${activeProject.activeFeature.displayLabel}`\n'
            '${activeProject.initialIdea.trim().isNotEmpty ? '- Intention : ${activeProject.initialIdea.trim()}\n' : ''}';

  final modeDirective = switch (mode) {
    OpenSpecCodebaseMode.syncFromCodebase =>
      'Inspecte le codebase réel et crée ou mets à jour les fichiers Markdown sous `$normalizedSpecsRoot/` en suivant strictement l’arborescence ci-dessous. Chaque fait doit être sourcé par les fichiers et symboles inspectés ; signale explicitement toute incertitude.',
    OpenSpecCodebaseMode.implementFromSpecs =>
      'Lis d’abord l’ensemble des spécifications sous `$normalizedSpecsRoot/`, respecte les ADR acceptés dans `$normalizedSpecsRoot/architecture/adr/`, puis implémente dans le codebase les domaines, cas d’usage, adaptateurs et tests unitaires manquants.',
    OpenSpecCodebaseMode.verifyAlignment =>
      'Audit en lecture seule : ne modifie aucun fichier. Compare le codebase réel avec `$normalizedSpecsRoot/` et rends un rapport détaillé des dérives, écarts de contrat, cas d’usage non couverts et violations d’architecture.',
  };

  final readOnlyRule = mode == OpenSpecCodebaseMode.verifyAlignment
      ? '- Audit strictement en lecture seule : ne modifie aucun fichier et n’exécute ni migrations ni scripts destructifs.'
      : '- Ne modifie que les fichiers du périmètre demandé (hors `.env`, secrets, clés et données sensibles).';

  return '''# OpenSpec Codebase — Spec-Driven Engineering

## Mission et périmètre
Tu es architecte logiciel et ingénieur Spec-Driven Development.
Mode sélectionné : **${mode.label}**
$modeDirective

PARAMÈTRES (valeurs utilisateur) :
$params
$projectBlock
## Garde-fous
$readOnlyRule
- Respecte les permissions d'accès et les exclusions (`excludedPaths` prime sur `includedPaths`).
- Ne lis ni ne restitue jamais de secrets, `.env`, jetons ou données personnelles.
- Ne confonds pas mocks, fixtures de test et comportement réel de production.

## Arborescence cible `$normalizedSpecsRoot/`
Organise les spécifications selon cette structure canonique :
```text
$normalizedSpecsRoot/
├── domains/
│   ├── <model-slug>/
│   │   ├── spec.md          # Modèle / agrégat du domaine, Value Objects, invariants, règles métier & scénarios
│   │   └── schemas.yaml     # JSON Schema Draft 2020-12 du modèle (attributs, Value Objects, contraintes & relations)
├── use-cases/
│   ├── <use-case-slug>/
│   │   └── spec.md          # Objectif, input/output, ports, scénarios Given/When/Then & tâches
├── contracts/
│   ├── rest/
│   │   └── openapi-<domain>.yaml   # Contrats OpenAPI 3.0.3 consolidés par domaine
│   ├── graphql/
│   │   └── schema-<domain>.graphql # Schémas GraphQL SDL consolidés par domaine (si GraphQL)
│   ├── events/
│   │   └── <event-slug>.yaml       # Schémas YAML des événements métier
│   └── asyncapi/
│       └── asyncapi.yaml           # Spécification AsyncAPI 3.0.0 consolidée
├── infrastructure/
│   ├── inbound/spec.md      # Points d'entrée entrants (REST OpenAPI, GraphQL & AsyncAPI consumers)
│   ├── outbound/spec.md     # Appels & publications sortants, ACL & politiques de résilience
│   ├── persistence/spec.md  # Politiques de persistance, ports Repository & concurrence
│   └── environments/spec.md # Environnements, clés de configuration (sans secrets) & conteneurs infra C4
└── architecture/
    ├── context.md           # C4 Level 1 (System Context), Bounded Contexts & Context Map DDD
    ├── containers.md        # C4 Level 2 (Containers), applicatifs/services & stacks techniques
    ├── components.md        # C4 Level 3 (Components), ports/adapters Inbound/Outbound & Sagas
    └── adr/
        ├── README.md        # Index MADR
        └── ADR-xxxx-*.md    # Décisions d'architecture au format MADR
```

## Contexte connu depuis SuperSpecForge
### Domaines ciblés
${domainSummaries.toString().trimRight()}
$serviceBlock
### ADR Acceptés (Garde-fous actifs)
${adrSection.toString().trimRight()}

## Méthode d'exécution (sous-agents recommandés)
1. **Cadrage** : cartographie le dépôt (domaines, points d'entrée, cas d'usage, contrats API/événements, couche infrastructure, ADR existants) en appliquant `includedPaths` et `excludedPaths`.
2. **Par modèle du domaine (`$normalizedSpecsRoot/domains/<model-slug>/`)** : consolide chaque modèle/agrégat, Value Objects, invariants, règles `RG` et scénarios comportementaux (`- **GIVEN**` / `- **WHEN**` / `- **THEN**` / `- **AND**`).
3. **Par cas d'usage (`$normalizedSpecsRoot/use-cases/<use-case-slug>/`)** : documente ou vérifie chaque commande/query (contrats d'entrée/sortie, ports sortants, événements émis, erreurs, scénarios `- **GIVEN**` / `- **WHEN**` / `- **THEN**` / `- **AND**` et checklist de tâches).
4. **Contrats (`$normalizedSpecsRoot/contracts/`)** : synchronise `rest/openapi-*.yaml`, `graphql/schema-*.graphql`, `events/*.yaml` et `asyncapi/asyncapi.yaml` avec les endpoints, opérations GraphQL et événements réels.
5. **Infrastructure (`$normalizedSpecsRoot/infrastructure/`)** : aligne `inbound/spec.md`, `outbound/spec.md`, `persistence/spec.md` et `environments/spec.md` (sans jamais exposer de secret).
6. **Architecture (`$normalizedSpecsRoot/architecture/`)** : aligne `context.md`, `containers.md`, `components.md` et `adr/` avec les frontières réelles du codebase.
7. **Vérification finale** : contrôle la cohérence croisée entre `domains/`, `use-cases/`, `contracts/`, `infrastructure/`, `architecture/` et le code source.
''';
}
