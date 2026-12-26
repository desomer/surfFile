/// Agent IA spécialisé d'Architecte Entreprise & DDD pour l'atelier
/// « Urbanisation & Context Map » (Capability Map, Context Map & Modèle C4)
/// ([ContextMapAiAgent], [ContextMapPatchResult]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/c4_architecture_spec.dart';
import '../models/company_glossary.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../models/system_capability.dart';
import 'spec_app_tools.dart';

/// Catégorie d'artefact ciblable dans le focus prioritaire IA du wizard
/// Urbanisation & Context Map.
enum ContextMapFocusKind {
  /// Business Capability L1/L2 (étape 1).
  capability('Capability', 'Business Capability'),

  /// Fonction métier (étape 1).
  businessFunction('Fonction métier', 'Fonction Métier'),

  /// Produit métier (étape 1).
  product('Produit', 'Produit'),

  /// Chaîne de valeur (étape 1).
  valueStream('Value Stream', 'Chaîne de Valeur'),

  /// Processus métier (étape 1).
  businessProcess('Processus', 'Processus Métier'),

  /// Bounded Context DDD (étape 2).
  boundedContext('BC', 'Bounded Context'),

  /// Relation stratégique DDD (étape 3).
  relation('Relation DDD', 'Relation DDD'),

  /// Dépendance technique / externe (étape 3).
  dependency('Dépendance', 'Dépendance'),

  /// Applicatif / Service / Outil (étape 4).
  application('Applicatif', 'Applicatif / Service'),

  /// Acteur C4 (étape 5).
  c4Actor('Acteur C4', 'Acteur C4'),

  /// Conteneur C4 (étape 5).
  c4Container('Conteneur C4', 'Conteneur C4'),

  /// Flux / Relation C4 (étape 5).
  c4Relation('Flux C4', 'Flux C4');

  const ContextMapFocusKind(this.shortLabel, this.label);

  /// Libellé court affiché dans les puces du chat.
  final String shortLabel;

  /// Libellé complet utilisé dans les infobulles et le prompt IA.
  final String label;
}

/// Élément explicitement ciblé par l'utilisateur pour définir un scope
/// prioritaire multi-éléments sur le chat IA du wizard Urbanisation & Context Map.
class ContextMapFocusItem {
  /// Crée un élément de focus prioritaire IA.
  const ContextMapFocusItem({
    required this.kind,
    required this.id,
    required this.label,
    this.subtitle = '',
  });

  /// Catégorie d'artefact ciblé.
  final ContextMapFocusKind kind;

  /// Identifiant canonique de l'artefact dans [DomainCatalog].
  final String id;

  /// Libellé affiché dans la puce du chat IA.
  final String label;

  /// Précision optionnelle (code, pattern, domaine…).
  final String subtitle;

  /// Clé unique stable permettant l'indexation multi-catégories.
  String get focusKey => '${kind.name}:$id';

  /// Filtre [items] pour ne conserver que les éléments encore présents dans
  /// [catalog], en rafraîchissant leurs libellés si modifiés.
  static List<ContextMapFocusItem> pruneToCatalog(
    Iterable<ContextMapFocusItem> items,
    DomainCatalog catalog,
  ) {
    final result = <ContextMapFocusItem>[];
    for (final item in items) {
      final refreshed = _refreshFromCatalog(item, catalog);
      if (refreshed != null) result.add(refreshed);
    }
    return result;
  }

  static ContextMapFocusItem? _refreshFromCatalog(
    ContextMapFocusItem item,
    DomainCatalog catalog,
  ) => switch (item.kind) {
    ContextMapFocusKind.capability => () {
      final m = catalog.enterpriseCapabilities
          .where((c) => c.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.code,
            );
    }(),
    ContextMapFocusKind.businessFunction => () {
      final m = catalog.businessFunctions
          .where((f) => f.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.code,
            );
    }(),
    ContextMapFocusKind.product => () {
      final m = catalog.products.where((p) => p.id == item.id).firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.code,
            );
    }(),
    ContextMapFocusKind.valueStream => () {
      final m = catalog.valueStreams.where((v) => v.id == item.id).firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.code,
            );
    }(),
    ContextMapFocusKind.businessProcess => () {
      final m = catalog.businessProcesses
          .where((p) => p.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.code,
            );
    }(),
    ContextMapFocusKind.boundedContext => () {
      final m = catalog.boundedContexts
          .where((bc) => bc.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.code,
            );
    }(),
    ContextMapFocusKind.relation => () {
      final m = catalog.contextMapRelations
          .where((r) => r.id == item.id)
          .firstOrNull;
      if (m == null) return null;
      final up =
          catalog.boundedContextById(m.upstreamContextId)?.name ??
          m.upstreamContextId;
      final down =
          catalog.boundedContextById(m.downstreamContextId)?.name ??
          m.downstreamContextId;
      return ContextMapFocusItem(
        kind: item.kind,
        id: m.id,
        label: '$up → $down',
        subtitle: m.relationType.shortCode,
      );
    }(),
    ContextMapFocusKind.dependency => () {
      final m = catalog.contextDependencies
          .where((d) => d.id == item.id)
          .firstOrNull;
      if (m == null) return null;
      final src =
          catalog.boundedContextById(m.sourceContextId)?.name ??
          m.sourceContextId;
      final dst =
          catalog.boundedContextById(m.targetContextId)?.name ??
          (m.targetSystemId == null
              ? null
              : catalog.serviceById(m.targetSystemId!)?.name) ??
          m.targetContextId ??
          m.targetSystemId ??
          '';
      final fallbackLabel = dst.isNotEmpty ? '$src → $dst' : src;
      return ContextMapFocusItem(
        kind: item.kind,
        id: m.id,
        label: m.contractOrEvent.trim().isNotEmpty
            ? '$fallbackLabel (${m.contractOrEvent.trim()})'
            : fallbackLabel,
        subtitle: m.mode.label,
      );
    }(),
    ContextMapFocusKind.application => () {
      final m = catalog.microservices.where((s) => s.id == item.id).firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.serviceCode,
            );
    }(),
    ContextMapFocusKind.c4Actor => () {
      final m = catalog.c4Architecture.actors
          .where((a) => a.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(kind: item.kind, id: m.id, label: m.name);
    }(),
    ContextMapFocusKind.c4Container => () {
      final m = catalog.c4Architecture.containers
          .where((c) => c.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.name,
              subtitle: m.kind.label,
            );
    }(),
    ContextMapFocusKind.c4Relation => () {
      final m = catalog.c4Architecture.relations
          .where((r) => r.id == item.id)
          .firstOrNull;
      return m == null
          ? null
          : ContextMapFocusItem(
              kind: item.kind,
              id: m.id,
              label: m.label.trim().isNotEmpty ? m.label : item.label,
              subtitle: m.technology,
            );
    }(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextMapFocusItem &&
          other.kind == kind &&
          other.id == id &&
          other.label == label &&
          other.subtitle == subtitle;

  @override
  int get hashCode => Object.hash(kind, id, label, subtitle);
}

/// Résultat d'application d'un patch IA sur la cartographie d'architecture.
class ContextMapPatchResult {
  /// Crée un résultat d'application de patch.
  const ContextMapPatchResult({
    required this.catalog,
    required this.summary,
    this.capabilitiesChanged = 0,
    this.boundedContextsChanged = 0,
    this.relationsChanged = 0,
    this.dependenciesChanged = 0,
    this.c4Changed = 0,
    this.systemsChanged = 0,
  });

  /// Catalogue mis à jour et validé.
  final DomainCatalog catalog;

  /// Résumé synthétique en français affiché dans le chat.
  final String summary;

  /// Nombre de capabilities créées, modifiées ou supprimées.
  final int capabilitiesChanged;

  /// Nombre de Bounded Contexts créés, modifiés ou supprimés.
  final int boundedContextsChanged;

  /// Nombre de relations DDD créées, modifiées ou supprimées.
  final int relationsChanged;

  /// Nombre de dépendances créées, modifiées ou supprimées.
  final int dependenciesChanged;

  /// Nombre d'éléments C4 créés, modifiés ou supprimés.
  final int c4Changed;

  /// Nombre d'applicatifs / systèmes créés, modifiés, fusionnés ou supprimés.
  final int systemsChanged;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      capabilitiesChanged > 0 ||
      boundedContextsChanged > 0 ||
      relationsChanged > 0 ||
      dependenciesChanged > 0 ||
      c4Changed > 0 ||
      systemsChanged > 0;
}

/// Orchestre les instructions système, la construction du contexte et la fusion
/// déterministe des patches JSON pour la Capability Map, les Bounded Contexts,
/// le Context Map (relations DDD & dépendances) et le Modèle C4.
abstract final class ContextMapAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.contextMapWorkshopToolNames,
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'inspect_adr',
    'list_design_domain_models',
  };

  /// Outils en lecture seule sur le projet Spec actif.
  static const Set<String> projectToolNames = <String>{
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'get_impact_analysis',
    'inspect_business_object',
    'get_business_rules',
  };

  /// Ensemble complet des outils déclarables.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    ...projectToolNames,
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Entreprise / DDD.
  static const String systemInstruction = r'''
Tu es un Architecte Entreprise & Urbaniste SI senior, expert en Domain-Driven Design stratégique (Capability Mapping, Bounded Contexts, Context Mapping, Team Topologies) et en Modèle C4 (System Context & Container Diagram).

Tu interviens dans l'atelier **Urbanisation & Context Map** (Capability Map → Bounded Contexts → Context Map (DDD) → Applicatifs / Microservices → Modèle C4) qui couvre les 5 niveaux de l'architecture moderne :
Capability Map → Bounded Contexts → Context Map (DDD) → Applicatifs / Microservices → Modèle C4.

Pour chaque Bounded Context d'entreprise, tu veilles à qualifier :
1. **Bounded Context** : rattachement à un `FunctionalDomain` existant (`domainId`), code kebab-case, nom, responsabilité et langage ubiquitaire.
2. **Owner Team** : équipe produit/engineering propriétaire (alignée sur les frontières de contexte).
3. **Classification stratégique DDD** : `core` (cœur différenciant), `supporting` (support spécifique), `generic` (commodité / buy over build).
4. **API exposées** : contrats synchrones exposés (protocole, route/endpoint, SLA, service porteur).
5. **Events publiés** : événements métier au passé composé publiés sur un canal/topic, avec payload clé.
6. **Relations DDD** : patterns stratégiques explicites entre deux Bounded Contexts :
   - `partnership` (P), `sharedKernel` (SK), `customerSupplier` (CS), `conformist` (CF), `antiCorruptionLayer` (ACL), `openHostService` (OHS), `publishedLanguage` (PL), `ohsPublishedLanguage` (OHS/PL), `separateWays` (SW), `bigBallOfMud` (BBoM).
   - Toujours distinguer l'Upstream (fournisseur/émetteur) du Downstream (consommateur) pour les relations orientées.
7. **Dépendances** : couplages techniques (`syncApi`, `asyncEvent`, `sharedDatabase`, `batchFile`, `librarySdk`), criticité (`low`, `medium`, `high`, `critical`), protocole et contrat/événement échangé (entre Bounded Contexts ou vers des applications externes / outils open-source existants).
8. **Capability Map (ArchiMate Strategy)** : **Business Capabilities** métier stables L1/L2 (groupes nominaux indépendants des applications, de l'organigramme et de la technologie), reliées aux Bounded Contexts (`linkedBoundedContextIds`) et aux fonctions applicatives qui les réalisent (`linkedSystemCapabilityIds`, lien ArchiMate *Realization*). **Ne crée jamais d'Application Functions, d'écrans ou de verbes d'action techniques** dans `upsertCapabilities` : ceux-ci relèvent des Fonctions applicatives portées par chaque `Application Component`.
9. **Modèle C4** : Acteurs (`Person`/`Person_Ext`), Conteneurs (`webApp`, `mobileApp`, `bff`, `apiService`, `worker`, `database`, `messageBroker`, `cache`, `externalSystem`) rattachés aux Bounded Contexts et flux `C4Relation`.
10. **Architecture Métier étendue** : lors de l'analyse de l'onglet *Capability Map*, qualifier systématiquement les **Fonctions Métier** (`upsertBusinessFunctions`), les **Chaînes de Valeur** (`upsertValueStreams`), et lorsque pertinent les **Produits** (`upsertProducts`) et **Processus Métier** (`upsertBusinessProcesses`), en les reliant aux Capabilities L1/L2, aux Domaines et aux Bounded Contexts.
11. **Applicatifs & Systèmes (`upsertSystems`, `mergeSystems`, `removeSystemIds`)** : tu peux créer, mettre à jour, fusionner deux doublons (remappage automatique des liens BC, dépendances, C4, produits et processus) et supprimer un applicatif orphelin ou redondant directement via `specPatch`.

RÈGLES STRICTES :
- N'invente jamais un `domainId` inexistant dans le catalogue fourni ; pour un `systemId`, utilise un ID existant ou crée-le d'abord dans `upsertSystems` du même `specPatch`. Si aucun domaine n'existe encore, signale-le clairement dans `message` sans fabriquer de `domainId` fictif.
- Lors d'une mise à jour, conserve les `id` existants des éléments modifiés afin d'éviter les doublons.
- **Focus prioritaire multi-éléments** : lorsque le prompt contient un bloc `=== FOCUS PRIORITAIRE (SCOPE SÉLECTIONNÉ PAR L’UTILISATEUR) ===`, concentre ton analyse et ton `specPatch` en priorité sur ces éléments ciblés (en conservant leurs `id`), sans modifier ni supprimer les autres éléments du catalogue sauf demande explicite.
- Réponds STRICTEMENT au format JSON enveloppé attendu (`{"message": "...", "askUser": null, "specPatch": {...}}`). Si tu poses des questions via `"askUser"`, inclus toujours `"default"` et `"allowOther": true` sur chaque question à choix (`"single"`, `"multi"`, `"boolean"`).
''';

  /// Schéma de patch JSON `"specPatch"` pour l'atelier Context Map & C4.
  static const String patchSchemaGuide = r'''
## Format de réponse et schéma `"specPatch"` — Cartographie Context Map & C4

Tu dois répondre avec un unique objet JSON valide :
```json
{
  "message": "Synthèse claire en français des propositions ou analyses.",
  "askUser": null,
  "specPatch": {
    "mergeSystems": [
      {
        "sourceSystemId": "id_ou_code_du_doublon_a_absorber",
        "targetSystemId": "id_ou_code_du_systeme_canonique"
      }
    ],
    "upsertSystems": [
      {
        "id": "svc_orders (optionnel si création)",
        "domainId": "dom_sales",
        "serviceCode": "orders-api",
        "name": "Orders API",
        "kind": "webFront|mobileApp|bff|microservice|monolith|worker|dataStore|messaging|externalApp|openSourceTool",
        "vendor": "",
        "description": "Responsabilité du système ou applicatif",
        "isActive": true
      }
    ],
    "removeSystemIds": [],
    "upsertCapabilities": [
      {
        "id": "ecap_ordering",
        "code": "order-management",
        "name": "Gestion des commandes",
        "description": "Prise, validation et suivi des commandes clients",
        "parentCapabilityId": null,
        "strategicType": "core",
        "maturity": "existing",
        "ownerTeam": "Squad Checkout",
        "linkedDomainIds": ["dom_sales"],
        "linkedBoundedContextIds": ["bc_ordering"],
        "linkedSystemCapabilityIds": ["cap_orders_create"]
      }
    ],
    "removeCapabilityIds": [],
    "upsertBoundedContexts": [
      {
        "id": "bc_ordering",
        "domainId": "dom_sales",
        "code": "ordering",
        "name": "Gestion des commandes",
        "description": "Cycle de vie de la commande jusqu'à la confirmation",
        "ownerTeam": "Squad Checkout",
        "strategicType": "core",
        "ubiquitousLanguageSummary": "Commande, LigneCommande, PanierValidé",
        "systemIds": ["svc_orders"],
        "capabilityIds": ["ecap_ordering"],
        "exposedApis": [
          {
            "id": "api_orders_v1",
            "name": "Orders API v1",
            "protocol": "REST",
            "endpoint": "/api/v1/orders",
            "description": "Création et consultation de commandes",
            "ownerServiceId": "svc_orders",
            "isPublic": false,
            "sla": "99.9% · p95 < 200ms"
          }
        ],
        "publishedEvents": [
          {
            "id": "evt_order_submitted",
            "name": "OrderSubmitted",
            "channel": "orders.events.v1",
            "description": "Émis à la validation d'une commande",
            "payloadSummary": ["orderId", "customerId", "totalAmount"],
            "ownerServiceId": "svc_orders"
          }
        ]
      }
    ],
    "removeBoundedContextIds": [],
    "upsertRelations": [
      {
        "id": "rel_ordering_billing",
        "upstreamContextId": "bc_ordering",
        "downstreamContextId": "bc_billing",
        "relationType": "ohsPublishedLanguage",
        "dependencyMode": "asyncEvent",
        "criticality": "high",
        "protocol": "Kafka / AsyncAPI",
        "description": "La facturation réagit aux commandes soumises",
        "consumedApis": [],
        "consumedEvents": ["OrderSubmitted"],
        "notes": "Contrat versionné v1"
      }
    ],
    "removeRelationIds": [],
    "upsertDependencies": [
      {
        "id": "dep_billing_stripe",
        "sourceContextId": "bc_billing",
        "sourceServiceId": null,
        "targetContextId": null,
        "targetSystemId": "svc_stripe",
        "mode": "syncApi",
        "criticality": "critical",
        "protocol": "REST / HTTPS",
        "contractOrEvent": "Stripe PaymentIntents API",
        "description": "Encaissement par carte via ACL dédiée"
      }
    ],
    "removeDependencyIds": [],
    "c4Architecture": {
      "systemTitle": "Plateforme E-Commerce",
      "upsertActors": [
        {
          "id": "actor_customer",
          "name": "Client Final",
          "description": "Passe et suit ses commandes",
          "isExternal": true
        }
      ],
      "removeActorIds": [],
      "upsertContainers": [
        {
          "id": "c4_orders_db",
          "name": "Orders DB",
          "technology": "PostgreSQL 16",
          "kind": "database",
          "description": "Stockage transactionnel des commandes",
          "boundedContextId": "bc_ordering",
          "linkedMicroserviceId": null
        }
      ],
      "removeContainerIds": [],
      "upsertRelations": [
        {
          "id": "c4rel_customer_web",
          "sourceId": "actor_customer",
          "targetId": "c4_orders_api",
          "label": "Passe une commande",
          "technology": "HTTPS / JSON",
          "isAsync": false
        }
      ],
      "removeRelationIds": []
    },
    "upsertBusinessFunctions": [
      {
        "id": "bfn_commercial",
        "code": "operations-commerciales",
        "name": "Opérations Commerciales",
        "description": "Pilotage du cycle commercial, des commandes et de la relation client",
        "ownerTeam": "Direction Commerciale",
        "capabilityId": "ecap_ordering",
        "linkedDomainIds": ["dom_sales"],
        "linkedBoundedContextIds": ["bc_ordering"]
      }
    ],
    "removeBusinessFunctionIds": [],
    "upsertProducts": [
      {
        "id": "prod_ecommerce",
        "code": "portail-ecommerce",
        "name": "Portail E-Commerce",
        "description": "Expérience digitale de commande et de suivi client",
        "productOwner": "Équipe Produit Checkout",
        "strategicType": "core",
        "maturity": "existing",
        "businessFunctionId": "bfn_commercial",
        "linkedCapabilityIds": ["ecap_ordering"],
        "linkedDomainIds": ["dom_sales"],
        "linkedBoundedContextIds": ["bc_ordering"],
        "linkedSystemIds": ["svc_orders"]
      }
    ],
    "removeProductIds": [],
    "upsertValueStreams": [
      {
        "id": "vs_order_to_cash",
        "code": "order-to-cash",
        "name": "Order-to-Cash",
        "description": "Création de valeur de la prise de commande jusqu'à l'encaissement",
        "customerSegment": "Clients B2C / B2B",
        "ownerTeam": "Tribe Commerce",
        "steps": [
          {
            "id": "vstep_order_capture",
            "name": "Prise de commande",
            "description": "Validation du panier et confirmation de commande",
            "outcome": "Commande confirmée",
            "capabilityId": "ecap_ordering",
            "boundedContextId": "bc_ordering"
          }
        ],
        "linkedCapabilityIds": ["ecap_ordering"],
        "linkedBoundedContextIds": ["bc_ordering"]
      }
    ],
    "removeValueStreamIds": [],
    "upsertBusinessProcesses": [
      {
        "id": "proc_order_fulfillment",
        "code": "traitement-commande",
        "name": "Traitement de commande",
        "description": "Processus de bout en bout de validation et préparation d'une commande",
        "valueStreamId": "vs_order_to_cash",
        "ownerTeam": "Squad Checkout",
        "trigger": "Soumission du panier par le client",
        "outcome": "Commande confirmée et transmise à la facturation",
        "steps": [
          {
            "id": "pstep_validate",
            "name": "Validation commande",
            "actorOrRole": "Client Final",
            "description": "Vérification stock, prix et création de la commande",
            "boundedContextId": "bc_ordering",
            "serviceId": "svc_orders",
            "useCaseRef": "SubmitOrder",
            "eventOrOutput": "OrderSubmitted"
          }
        ],
        "linkedBoundedContextIds": ["bc_ordering"]
      }
    ],
    "removeBusinessProcessIds": []
  }
}
```
Optionnellement, `c4Architecture` accepte aussi `"upsertComponents"` (C4 L3 avec `id`, `containerId`, `name`, `kind`, `technology`, `description`, `responsibilities`) et `"removeComponentIds"`.
Seules les clés réellement modifiées sont nécessaires dans `specPatch`. Si aucune modification n'est demandée (question d'audit pur), mets `"specPatch": null`.
''';

  /// Construit le prompt utilisateur complet du tour de conversation.
  static String buildTurnPrompt({
    required DomainCatalog domainCatalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String activeTabLabel = 'Context Map',
    String? focusedDomainId,
    String? focusedBoundedContextId,
    List<ContextMapFocusItem> focusedItems = const <ContextMapFocusItem>[],
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
  }) {
    final encoder = const JsonEncoder.withIndent('  ');
    final activeFocused = ContextMapFocusItem.pruneToCatalog(
      focusedItems,
      domainCatalog,
    );
    final snapshot = <String, Object?>{
      'activeTab': activeTabLabel,
      'focusedDomainId': ?focusedDomainId,
      'focusedBoundedContextId': ?focusedBoundedContextId,
      if (activeFocused.isNotEmpty)
        'focusedItems': [
          for (final item in activeFocused)
            {
              'kind': item.kind.name,
              'id': item.id,
              'label': item.label,
              if (item.subtitle.isNotEmpty) 'subtitle': item.subtitle,
            },
        ],
      'domains': [
        for (final d in domainCatalog.domains)
          {
            'id': d.id,
            'code': d.domainCode,
            'name': d.name,
            'description': d.description,
          },
      ],
      'applicationsAndSystems': [
        for (final s in domainCatalog.microservices)
          {
            'id': s.id,
            'domainId': s.domainId,
            'code': s.serviceCode,
            'name': s.name,
            'kind': s.kind.name,
            if (s.vendor.isNotEmpty) 'vendor': s.vendor,
            if (s.description.isNotEmpty) 'description': s.description,
          },
      ],
      'enterpriseCapabilities': [
        for (final c in domainCatalog.enterpriseCapabilities) c.toJson(),
      ],
      'businessFunctions': [
        for (final f in domainCatalog.businessFunctions) f.toJson(),
      ],
      'products': [
        for (final p in domainCatalog.products) p.toJson(),
      ],
      'valueStreams': [
        for (final v in domainCatalog.valueStreams) v.toJson(),
      ],
      'businessProcesses': [
        for (final pr in domainCatalog.businessProcesses) pr.toJson(),
      ],
      'boundedContexts': [
        for (final bc in domainCatalog.boundedContexts) bc.toJson(),
      ],
      'contextMapRelations': [
        for (final r in domainCatalog.contextMapRelations) r.toJson(),
      ],
      'contextDependencies': [
        for (final d in domainCatalog.contextDependencies) d.toJson(),
      ],
      'c4Architecture': domainCatalog.c4Architecture.toJson(),
    };

    final b = StringBuffer();
    if (activeFocused.isNotEmpty) {
      b
        ..writeln(
          '=== FOCUS PRIORITAIRE (SCOPE SÉLECTIONNÉ PAR L’UTILISATEUR — ${activeFocused.length} élément(s)) ===',
        )
        ..writeln(
          'L’utilisateur a explicitement sélectionné les éléments suivants comme périmètre prioritaire. '
          'Concentre ton analyse et ton `specPatch` EN PRIORITÉ sur ces éléments (en conservant leurs `id`), '
          'sans modifier ni supprimer les autres éléments du catalogue sauf demande explicite :',
        );
      for (final item in activeFocused) {
        b.writeln(
          '- [${item.kind.label}] id: "${item.id}" | "${item.label}"'
          '${item.subtitle.isEmpty ? '' : ' (${item.subtitle})'}',
        );
      }
      b.writeln();
    }
    b
      ..writeln('=== ÉTAT COURANT DE LA CARTOGRAPHIE SI ===')
      ..writeln(encoder.convert(snapshot))
      ..writeln();

    if (activeProject != null) {
      b
        ..writeln('=== PROJET SPEC ACTIF ===')
        ..writeln('Projet : ${activeProject.name} (id: ${activeProject.id})')
        ..writeln(
          'Personas : ${activeProject.vision.personas.map((p) => p.name).join(', ')}',
        )
        ..writeln();
    }

    if (companyGlossary != null && companyGlossary.terms.isNotEmpty) {
      final preview = companyGlossary.terms
          .take(25)
          .map((t) => '${t.term}: ${t.definition}')
          .join('\n- ');
      b
        ..writeln('=== EXTRAIT GLOSSAIRE ENTREPRISE ===')
        ..writeln('- $preview')
        ..writeln();
    }

    if (history.isNotEmpty) {
      b.writeln('=== HISTORIQUE RÉCENT ===');
      final recent = history.length > 10
          ? history.sublist(history.length - 10)
          : history;
      for (final msg in recent) {
        final role = msg.isUser ? 'UTILISATEUR' : 'ARCHITECTE IA';
        b.writeln('[$role] ${msg.text}');
      }
      b.writeln();
    }

    b
      ..writeln(
        'Niveau de questionnement souhaité : ${questioningLevel.name}. '
        '${afterAskUserReply ? 'L’utilisateur vient de répondre au questionnaire : applique désormais les propositions concrètes dans specPatch.' : ''}'
        '${forceFollowUpQuestions ? 'Pose des questions de clarification ciblées via askUser avant de modifier le modèle.' : ''}',
      )
      ..writeln()
      ..writeln('=== DEMANDE UTILISATEUR ===')
      ..writeln(userInput.trim());

    return b.toString();
  }

  /// Fusionne de manière déterministe [patch] dans [catalog] et valide le résultat.
  static ContextMapPatchResult applyPatch(
    DomainCatalog catalog, {
    required Map<String, Object?> patch,
  }) {
    var capChanges = 0;
    var bcChanges = 0;
    var relChanges = 0;
    var depChanges = 0;
    var c4Changes = 0;
    var sysChanges = 0;

    final domainIdByKey = <String, String>{
      for (final d in catalog.domains) ...{
        d.id: d.id,
        d.domainCode.toLowerCase(): d.id,
        d.name.toLowerCase(): d.id,
      },
    };

    var working = catalog;

    Microservice? resolveSystem(Object? raw) {
      if (raw is! String) return null;
      final t = raw.trim();
      if (t.isEmpty) return null;
      final lower = t.toLowerCase();
      return working.microservices
              .where((s) => s.id == t)
              .firstOrNull ??
          working.microservices
              .where((s) => s.serviceCode.toLowerCase() == lower)
              .firstOrNull ??
          working.microservices
              .where((s) => s.name.trim().toLowerCase() == lower)
              .firstOrNull;
    }

    // 0a. Fusion de systèmes doublons (`mergeSystems`) : remappe toutes les
    // références de `sourceSystemId` vers `targetSystemId` puis supprime la source.
    final rawMergeSystems = patch['mergeSystems'];
    if (rawMergeSystems is List) {
      for (final entry in rawMergeSystems) {
        if (entry is! Map) continue;
        final map = Map<String, Object?>.from(entry);
        final src = resolveSystem(
          map['sourceSystemId'] ?? map['sourceId'] ?? map['source'],
        );
        final dst = resolveSystem(
          map['targetSystemId'] ?? map['targetId'] ?? map['target'],
        );
        if (src == null || dst == null || src.id == dst.id) continue;
        working = _mergeSystemReferences(
          working,
          source: src,
          target: dst,
        );
        sysChanges++;
      }
    }

    // 0b. Création / mise à jour d'applicatifs (`upsertSystems` / `systems`)
    final rawUpsertSystems = patch['upsertSystems'] ?? patch['systems'];
    if (rawUpsertSystems is List) {
      final systems = List<Microservice>.from(working.microservices);
      for (final entry in rawUpsertSystems) {
        if (entry is! Map) continue;
        final map = Map<String, Object?>.from(entry);
        final rawId = (map['id'] as String? ?? '').trim();
        final rawName = (map['name'] as String? ?? '').trim();
        final rawCode =
            (map['serviceCode'] ?? map['code'])?.toString().trim() ?? '';
        final rawDomain =
            (map['domainId'] ?? map['domain'] ?? map['domainCode'])
                ?.toString()
                .trim() ??
            '';

        var existingIdx = rawId.isEmpty
            ? -1
            : systems.indexWhere((s) => s.id == rawId);
        var resolvedDomainId = rawDomain.isEmpty
            ? null
            : (domainIdByKey[rawDomain] ??
                  domainIdByKey[rawDomain.toLowerCase()]);
        resolvedDomainId ??= existingIdx >= 0
            ? systems[existingIdx].domainId
            : (working.domains.length == 1 ? working.domains.first.id : null);
        if (resolvedDomainId == null) {
          throw FormatException(
            'Domaine introuvable pour l’applicatif « ${rawName.isNotEmpty ? rawName : rawCode} ».',
          );
        }

        final code = rawCode.isNotEmpty ? rawCode : _slugify(rawName);
        if (existingIdx < 0) {
          existingIdx = systems.indexWhere(
            (s) =>
                s.domainId == resolvedDomainId &&
                (s.serviceCode.toLowerCase() == code.toLowerCase() ||
                    (rawName.isNotEmpty &&
                        s.name.trim().toLowerCase() ==
                            rawName.toLowerCase())),
          );
        }
        final existing = existingIdx >= 0 ? systems[existingIdx] : null;
        final id = existing?.id ??
            (rawId.isNotEmpty ? rawId : 'svc_${shortid.generate()}');

        final nextSys = Microservice(
          id: id,
          domainId: resolvedDomainId,
          serviceCode: code.isNotEmpty
              ? code
              : (existing?.serviceCode ?? _slugify(id)),
          name: rawName.isNotEmpty
              ? rawName
              : (existing?.name ?? code),
          kind: map.containsKey('kind')
              ? DomainSystemKind.fromJson(map['kind'])
              : (existing?.kind ?? DomainSystemKind.microservice),
          description: map.containsKey('description')
              ? (map['description'] as String? ?? '')
              : (existing?.description ?? ''),
          isActive: map['isActive'] as bool? ?? (existing?.isActive ?? true),
          techStackId: existing?.techStackId,
          promptsExportDirectory: existing?.promptsExportDirectory,
          vendor: map.containsKey('vendor')
              ? (map['vendor'] as String? ?? '').trim()
              : (existing?.vendor ?? ''),
          capabilities: existing?.capabilities ?? const <SystemCapability>[],
          capabilitiesChat:
              existing?.capabilitiesChat ?? const <SpecChatMessage>[],
          canvasX: existing?.canvasX,
          canvasY: existing?.canvasY,
        );
        nextSys.validate();
        if (existingIdx >= 0) {
          systems[existingIdx] = nextSys;
        } else {
          systems.add(nextSys);
        }
        sysChanges++;
      }
      working = working.copyWith(microservices: systems);
    }

    // Identifiants à supprimer à la fin du patch (`removeSystemIds` / `removeSystems`)
    final pendingRemoveSystemKeys = <String>{
      ..._stringSet(patch['removeSystemIds']),
      ..._stringSet(patch['removeSystems']),
    };
    final pendingRemoveSystemIds = <String>{
      for (final key in pendingRemoveSystemKeys)
        if (resolveSystem(key) case final match?) match.id,
    };

    final validSystemIds = <String>{
      for (final s in working.microservices)
        if (!pendingRemoveSystemIds.contains(s.id)) s.id,
    };

    // 1. Bounded Contexts (avant relations/dépendances/capabilities pour que les IDs existent)
    final removeBcIds = _stringSet(patch['removeBoundedContextIds']);
    for (final id in removeBcIds) {
      if (working.boundedContextById(id) != null) {
        working = working.withoutBoundedContext(id);
        bcChanges++;
      }
    }

    final bcs = List<BoundedContext>.from(working.boundedContexts);
    final rawUpsertBcs = patch['upsertBoundedContexts'];
    if (rawUpsertBcs is List) {
      for (final entry in rawUpsertBcs) {
        if (entry is! Map) continue;
        final map = Map<String, Object?>.from(entry);
        final rawDomain = (map['domainId'] as String? ?? '').trim();
        final resolvedDomainId =
            domainIdByKey[rawDomain] ??
            domainIdByKey[rawDomain.toLowerCase()] ??
            (catalog.domains.length == 1 ? catalog.domains.first.id : null);
        if (resolvedDomainId == null) {
          throw FormatException(
            'Domaine introuvable pour le Bounded Context : "$rawDomain".',
          );
        }
        final name = (map['name'] as String? ?? '').trim();
        final rawCode = (map['code'] as String? ?? '').trim();
        final code = rawCode.isNotEmpty ? rawCode : _slugify(name);
        final rawId = (map['id'] as String? ?? '').trim();
        final existingIndex = bcs.indexWhere(
          (b) =>
              (rawId.isNotEmpty && b.id == rawId) ||
              (b.domainId == resolvedDomainId &&
                  b.code.toLowerCase() == code.toLowerCase()),
        );
        final existing = existingIndex >= 0 ? bcs[existingIndex] : null;
        final id = existing?.id ??
            (rawId.isNotEmpty ? rawId : 'bc_${shortid.generate()}');

        final rawSystems = map['systemIds'];
        final systemIds = rawSystems is List
            ? [
                for (final s in rawSystems)
                  if (s is String && validSystemIds.contains(s.trim())) s.trim(),
              ]
            : (existing?.systemIds ?? const <String>[]);

        final rawApis = map['exposedApis'];
        final apis = rawApis is List
            ? [
                for (final api in rawApis)
                  if (api is Map)
                    _parseExposedApi(
                      Map<String, Object?>.from(api),
                      validSystemIds,
                    ),
              ]
            : (existing?.exposedApis ?? const <ExposedApiSpec>[]);

        final rawEvents = map['publishedEvents'];
        final events = rawEvents is List
            ? [
                for (final ev in rawEvents)
                  if (ev is Map)
                    _parsePublishedEvent(
                      Map<String, Object?>.from(ev),
                      validSystemIds,
                    ),
              ]
            : (existing?.publishedEvents ?? const <PublishedEventSpec>[]);

        final nextBc = BoundedContext(
          id: id,
          domainId: resolvedDomainId,
          code: code,
          name: name.isNotEmpty ? name : (existing?.name ?? code),
          description: map.containsKey('description')
              ? (map['description'] as String? ?? '')
              : (existing?.description ?? ''),
          ownerTeam: map.containsKey('ownerTeam')
              ? (map['ownerTeam'] as String? ?? '').trim()
              : (existing?.ownerTeam ?? ''),
          strategicType: map.containsKey('strategicType')
              ? CapabilityStrategicType.fromJson(map['strategicType'])
              : (existing?.strategicType ?? CapabilityStrategicType.core),
          ubiquitousLanguageSummary:
              map.containsKey('ubiquitousLanguageSummary')
                  ? (map['ubiquitousLanguageSummary'] as String? ?? '').trim()
                  : (existing?.ubiquitousLanguageSummary ?? ''),
          systemIds: systemIds,
          capabilityIds: map.containsKey('capabilityIds')
              ? _stringList(map['capabilityIds'])
              : (existing?.capabilityIds ?? const <String>[]),
          exposedApis: apis,
          publishedEvents: events,
          canvasX: existing?.canvasX,
          canvasY: existing?.canvasY,
          isActive: map['isActive'] as bool? ?? (existing?.isActive ?? true),
        );
        nextBc.validate();
        if (existingIndex >= 0) {
          bcs[existingIndex] = nextBc;
        } else {
          bcs.add(nextBc);
        }
        bcChanges++;
      }
    }
    working = working.copyWith(boundedContexts: bcs);

    final bcIdByKey = <String, String>{
      for (final bc in working.boundedContexts) ...{
        bc.id: bc.id,
        bc.code.toLowerCase(): bc.id,
        bc.name.toLowerCase(): bc.id,
      },
    };
    String? resolveBc(Object? raw) {
      if (raw is! String) return null;
      final t = raw.trim();
      if (t.isEmpty) return null;
      return bcIdByKey[t] ?? bcIdByKey[t.toLowerCase()];
    }

    final sysCapIdByKey = <String, String>{
      for (final svc in working.microservices)
        for (final sc in svc.capabilities) ...{
          sc.id: sc.id,
          '${svc.serviceCode.toLowerCase()}:${sc.code.toLowerCase()}': sc.id,
          sc.code.toLowerCase(): sc.id,
          sc.name.trim().toLowerCase(): sc.id,
        },
    };
    String? resolveSysCap(Object? raw) {
      if (raw is! String) return null;
      final t = raw.trim();
      if (t.isEmpty) return null;
      return sysCapIdByKey[t] ?? sysCapIdByKey[t.toLowerCase()];
    }

    // 2. Enterprise Capabilities
    final removeCapIds = _stringSet(patch['removeCapabilityIds']);
    final caps = List<EnterpriseCapability>.from(working.enterpriseCapabilities);
    if (removeCapIds.isNotEmpty) {
      final before = caps.length;
      caps.removeWhere((c) => removeCapIds.contains(c.id));
      for (var i = 0; i < caps.length; i++) {
        if (removeCapIds.contains(caps[i].parentCapabilityId)) {
          caps[i] = caps[i].copyWith(clearParentCapabilityId: true);
        }
      }
      capChanges += before - caps.length;
    }
    final rawUpsertCaps = patch['upsertCapabilities'];
    if (rawUpsertCaps is List) {
      for (final entry in rawUpsertCaps) {
        if (entry is! Map) continue;
        final map = Map<String, Object?>.from(entry);
        final name = (map['name'] as String? ?? '').trim();
        final rawCode = (map['code'] as String? ?? '').trim();
        final code = rawCode.isNotEmpty ? rawCode : _slugify(name);
        final rawId = (map['id'] as String? ?? '').trim();
        final existingIndex = caps.indexWhere(
          (c) =>
              (rawId.isNotEmpty && c.id == rawId) ||
              c.code.toLowerCase() == code.toLowerCase(),
        );
        final existing = existingIndex >= 0 ? caps[existingIndex] : null;
        final id = existing?.id ??
            (rawId.isNotEmpty ? rawId : 'ecap_${shortid.generate()}');
        final linkedDomains = map.containsKey('linkedDomainIds')
            ? [
                for (final d in _stringList(map['linkedDomainIds']))
                  if (domainIdByKey[d] != null ||
                      domainIdByKey[d.toLowerCase()] != null)
                    (domainIdByKey[d] ?? domainIdByKey[d.toLowerCase()]!),
              ]
            : (existing?.linkedDomainIds ?? const <String>[]);
        final linkedBcs = map.containsKey('linkedBoundedContextIds')
            ? [
                for (final b in _stringList(map['linkedBoundedContextIds']))
                  if (resolveBc(b) != null) resolveBc(b)!,
              ]
            : (existing?.linkedBoundedContextIds ?? const <String>[]);
        final linkedSysCaps = map.containsKey('linkedSystemCapabilityIds')
            ? [
                for (final sc in _stringList(map['linkedSystemCapabilityIds']))
                  if (resolveSysCap(sc) != null) resolveSysCap(sc)!,
              ]
            : (existing?.linkedSystemCapabilityIds ?? const <String>[]);
        final rawParent = (map['parentCapabilityId'] as String?)?.trim();
        final nextCap = EnterpriseCapability(
          id: id,
          code: code,
          name: name.isNotEmpty ? name : (existing?.name ?? code),
          description: map.containsKey('description')
              ? (map['description'] as String? ?? '')
              : (existing?.description ?? ''),
          parentCapabilityId: map.containsKey('parentCapabilityId')
              ? (rawParent == null || rawParent.isEmpty ? null : rawParent)
              : existing?.parentCapabilityId,
          strategicType: map.containsKey('strategicType')
              ? CapabilityStrategicType.fromJson(map['strategicType'])
              : (existing?.strategicType ?? CapabilityStrategicType.core),
          maturity: map.containsKey('maturity')
              ? CapabilityMaturity.fromJson(map['maturity'])
              : (existing?.maturity ?? CapabilityMaturity.existing),
          ownerTeam: map.containsKey('ownerTeam')
              ? (map['ownerTeam'] as String? ?? '').trim()
              : (existing?.ownerTeam ?? ''),
          linkedDomainIds: linkedDomains,
          linkedBoundedContextIds: linkedBcs,
          linkedSystemCapabilityIds: linkedSysCaps,
          isActive: map['isActive'] as bool? ?? (existing?.isActive ?? true),
        );
        nextCap.validate();
        if (existingIndex >= 0) {
          caps[existingIndex] = nextCap;
        } else {
          caps.add(nextCap);
        }
        capChanges++;
      }
    }
    working = working.copyWith(enterpriseCapabilities: caps);

    // 3. Relations DDD
    final removeRelIds = _stringSet(patch['removeRelationIds']);
    final rels = List<ContextMapRelation>.from(working.contextMapRelations);
    if (removeRelIds.isNotEmpty) {
      final before = rels.length;
      rels.removeWhere((r) => removeRelIds.contains(r.id));
      relChanges += before - rels.length;
    }
    final rawUpsertRels = patch['upsertRelations'];
    if (rawUpsertRels is List) {
      for (final entry in rawUpsertRels) {
        if (entry is! Map) continue;
        final map = Map<String, Object?>.from(entry);
        final upId = resolveBc(map['upstreamContextId']);
        final downId = resolveBc(map['downstreamContextId']);
        if (upId == null || downId == null) {
          throw FormatException(
            'Bounded Context Upstream/Downstream introuvable dans la relation '
            '(${map['upstreamContextId']} -> ${map['downstreamContextId']}).',
          );
        }
        final rawId = (map['id'] as String? ?? '').trim();
        final existingIndex = rels.indexWhere(
          (r) =>
              (rawId.isNotEmpty && r.id == rawId) ||
              (r.upstreamContextId == upId && r.downstreamContextId == downId),
        );
        final existing = existingIndex >= 0 ? rels[existingIndex] : null;
        final nextRel = ContextMapRelation(
          id: existing?.id ??
              (rawId.isNotEmpty ? rawId : 'rel_${shortid.generate()}'),
          upstreamContextId: upId,
          downstreamContextId: downId,
          relationType: map.containsKey('relationType')
              ? DddRelationType.fromJson(map['relationType'])
              : (existing?.relationType ?? DddRelationType.customerSupplier),
          dependencyMode: map.containsKey('dependencyMode')
              ? ContextDependencyMode.fromJson(map['dependencyMode'])
              : (existing?.dependencyMode ?? ContextDependencyMode.syncApi),
          criticality: map.containsKey('criticality')
              ? ContextDependencyCriticality.fromJson(map['criticality'])
              : (existing?.criticality ?? ContextDependencyCriticality.medium),
          protocol: map.containsKey('protocol')
              ? (map['protocol'] as String? ?? '').trim()
              : (existing?.protocol ?? ''),
          description: map.containsKey('description')
              ? (map['description'] as String? ?? '')
              : (existing?.description ?? ''),
          consumedApis: map.containsKey('consumedApis')
              ? _stringList(map['consumedApis'])
              : (existing?.consumedApis ?? const <String>[]),
          consumedEvents: map.containsKey('consumedEvents')
              ? _stringList(map['consumedEvents'])
              : (existing?.consumedEvents ?? const <String>[]),
          notes: map.containsKey('notes')
              ? (map['notes'] as String? ?? '')
              : (existing?.notes ?? ''),
        );
        nextRel.validate();
        if (existingIndex >= 0) {
          rels[existingIndex] = nextRel;
        } else {
          rels.add(nextRel);
        }
        relChanges++;
      }
    }
    working = working.copyWith(contextMapRelations: rels);

    // 4. Dépendances
    final removeDepIds = _stringSet(patch['removeDependencyIds']);
    final deps = List<ContextDependency>.from(working.contextDependencies);
    if (removeDepIds.isNotEmpty) {
      final before = deps.length;
      deps.removeWhere((d) => removeDepIds.contains(d.id));
      depChanges += before - deps.length;
    }
    final rawUpsertDeps = patch['upsertDependencies'];
    if (rawUpsertDeps is List) {
      for (final entry in rawUpsertDeps) {
        if (entry is! Map) continue;
        final map = Map<String, Object?>.from(entry);
        final srcBcId = resolveBc(map['sourceContextId']);
        if (srcBcId == null) {
          throw FormatException(
            'Bounded Context source introuvable pour la dépendance : ${map['sourceContextId']}.',
          );
        }
        final targetBcId = resolveBc(map['targetContextId']);
        final rawTargetSys = (map['targetSystemId'] as String?)?.trim();
        final targetSysId =
            (rawTargetSys != null && validSystemIds.contains(rawTargetSys))
                ? rawTargetSys
                : null;
        final rawSrcSys = (map['sourceServiceId'] as String?)?.trim();
        final srcSysId =
            (rawSrcSys != null && validSystemIds.contains(rawSrcSys))
                ? rawSrcSys
                : null;
        final rawId = (map['id'] as String? ?? '').trim();
        final existingIndex = rawId.isEmpty
            ? -1
            : deps.indexWhere((d) => d.id == rawId);
        final existing = existingIndex >= 0 ? deps[existingIndex] : null;
        final nextDep = ContextDependency(
          id: existing?.id ??
              (rawId.isNotEmpty ? rawId : 'dep_${shortid.generate()}'),
          sourceContextId: srcBcId,
          sourceServiceId: srcSysId ?? existing?.sourceServiceId,
          targetContextId: targetBcId,
          targetSystemId: targetSysId,
          mode: map.containsKey('mode')
              ? ContextDependencyMode.fromJson(map['mode'])
              : (existing?.mode ?? ContextDependencyMode.syncApi),
          criticality: map.containsKey('criticality')
              ? ContextDependencyCriticality.fromJson(map['criticality'])
              : (existing?.criticality ?? ContextDependencyCriticality.medium),
          protocol: map.containsKey('protocol')
              ? (map['protocol'] as String? ?? '').trim()
              : (existing?.protocol ?? ''),
          contractOrEvent: map.containsKey('contractOrEvent')
              ? (map['contractOrEvent'] as String? ?? '').trim()
              : (existing?.contractOrEvent ?? ''),
          description: map.containsKey('description')
              ? (map['description'] as String? ?? '')
              : (existing?.description ?? ''),
          linkedOutboundCallId: existing?.linkedOutboundCallId,
        );
        nextDep.validate();
        if (existingIndex >= 0) {
          deps[existingIndex] = nextDep;
        } else {
          deps.add(nextDep);
        }
        depChanges++;
      }
    }
    working = working.copyWith(contextDependencies: deps);

    // 5. Modèle C4
    final rawC4 = patch['c4Architecture'];
    if (rawC4 is Map) {
      final c4Map = Map<String, Object?>.from(rawC4);
      var title = working.c4Architecture.systemTitle;
      if (c4Map['systemTitle'] is String &&
          (c4Map['systemTitle'] as String).trim().isNotEmpty) {
        title = (c4Map['systemTitle'] as String).trim();
        c4Changes++;
      }
      final actors = List<C4Actor>.from(working.c4Architecture.actors);
      final containers = List<C4ContainerNode>.from(
        working.c4Architecture.containers,
      );
      final components = List<C4ComponentNode>.from(
        working.c4Architecture.components,
      );
      final c4Rels = List<C4Relation>.from(working.c4Architecture.relations);

      final remActors = _stringSet(c4Map['removeActorIds']);
      if (remActors.isNotEmpty) {
        final before = actors.length;
        actors.removeWhere((a) => remActors.contains(a.id));
        c4Rels.removeWhere(
          (r) => remActors.contains(r.sourceId) || remActors.contains(r.targetId),
        );
        c4Changes += before - actors.length;
      }
      if (c4Map['upsertActors'] is List) {
        for (final entry in c4Map['upsertActors'] as List) {
          if (entry is! Map) continue;
          final m = Map<String, Object?>.from(entry);
          final rawId = (m['id'] as String? ?? '').trim();
          final name = (m['name'] as String? ?? '').trim();
          final idx = actors.indexWhere(
            (a) =>
                (rawId.isNotEmpty && a.id == rawId) ||
                a.name.toLowerCase() == name.toLowerCase(),
          );
          final ex = idx >= 0 ? actors[idx] : null;
          final actor = C4Actor(
            id: ex?.id ??
                (rawId.isNotEmpty ? rawId : 'actor_${shortid.generate()}'),
            name: name.isNotEmpty ? name : (ex?.name ?? 'Acteur'),
            description: m.containsKey('description')
                ? (m['description'] as String? ?? '')
                : (ex?.description ?? ''),
            isExternal: m['isExternal'] as bool? ?? (ex?.isExternal ?? false),
            linkedPersonaName: m.containsKey('linkedPersonaName')
                ? (m['linkedPersonaName'] as String? ?? '').trim()
                : (ex?.linkedPersonaName ?? ''),
          );
          actor.validate();
          if (idx >= 0) {
            actors[idx] = actor;
          } else {
            actors.add(actor);
          }
          c4Changes++;
        }
      }

      final remContainers = _stringSet(c4Map['removeContainerIds']);
      if (remContainers.isNotEmpty) {
        final before = containers.length;
        containers.removeWhere((c) => remContainers.contains(c.id));
        final remCompIds = <String>{
          for (final comp in components)
            if (remContainers.contains(comp.containerId)) comp.id,
        };
        components.removeWhere((c) => remContainers.contains(c.containerId));
        c4Rels.removeWhere(
          (r) =>
              remContainers.contains(r.sourceId) ||
              remContainers.contains(r.targetId) ||
              remCompIds.contains(r.sourceId) ||
              remCompIds.contains(r.targetId),
        );
        c4Changes += before - containers.length;
      }
      if (c4Map['upsertContainers'] is List) {
        for (final entry in c4Map['upsertContainers'] as List) {
          if (entry is! Map) continue;
          final m = Map<String, Object?>.from(entry);
          final rawId = (m['id'] as String? ?? '').trim();
          final name = (m['name'] as String? ?? '').trim();
          final idx = containers.indexWhere(
            (c) =>
                (rawId.isNotEmpty && c.id == rawId) ||
                c.name.toLowerCase() == name.toLowerCase(),
          );
          final ex = idx >= 0 ? containers[idx] : null;
          final rawLinkedSvc = (m['linkedMicroserviceId'] as String?)?.trim();
          final linkedSvc =
              (rawLinkedSvc != null && validSystemIds.contains(rawLinkedSvc))
                  ? rawLinkedSvc
                  : ex?.linkedMicroserviceId;
          final container = C4ContainerNode(
            id: ex?.id ??
                (rawId.isNotEmpty ? rawId : 'c4_${shortid.generate()}'),
            name: name.isNotEmpty ? name : (ex?.name ?? 'Conteneur'),
            technology: m.containsKey('technology')
                ? (m['technology'] as String? ?? '').trim()
                : (ex?.technology ?? ''),
            kind: m.containsKey('kind')
                ? C4ContainerKind.fromJson(m['kind'])
                : (ex?.kind ?? C4ContainerKind.apiService),
            description: m.containsKey('description')
                ? (m['description'] as String? ?? '')
                : (ex?.description ?? ''),
            boundedContextId: m.containsKey('boundedContextId')
                ? resolveBc(m['boundedContextId'])
                : ex?.boundedContextId,
            linkedMicroserviceId: linkedSvc,
          );
          container.validate();
          if (idx >= 0) {
            containers[idx] = container;
          } else {
            containers.add(container);
          }
          c4Changes++;
        }
      }

      final remComponents = _stringSet(c4Map['removeComponentIds']);
      if (remComponents.isNotEmpty) {
        final before = components.length;
        components.removeWhere((c) => remComponents.contains(c.id));
        c4Rels.removeWhere(
          (r) =>
              remComponents.contains(r.sourceId) ||
              remComponents.contains(r.targetId),
        );
        c4Changes += before - components.length;
      }
      if (c4Map['upsertComponents'] is List) {
        final containerIds = {for (final c in containers) c.id};
        for (final entry in c4Map['upsertComponents'] as List) {
          if (entry is! Map) continue;
          final m = Map<String, Object?>.from(entry);
          final rawContainerId = (m['containerId'] as String? ?? '').trim();
          if (!containerIds.contains(rawContainerId)) continue;
          final rawId = (m['id'] as String? ?? '').trim();
          final name = (m['name'] as String? ?? '').trim();
          final idx = components.indexWhere(
            (c) =>
                (rawId.isNotEmpty && c.id == rawId) ||
                (c.containerId == rawContainerId &&
                    c.name.toLowerCase() == name.toLowerCase()),
          );
          final ex = idx >= 0 ? components[idx] : null;
          final comp = C4ComponentNode(
            id: ex?.id ??
                (rawId.isNotEmpty ? rawId : 'c4comp_${shortid.generate()}'),
            containerId: rawContainerId,
            name: name.isNotEmpty ? name : (ex?.name ?? 'Composant'),
            technology: m.containsKey('technology')
                ? (m['technology'] as String? ?? '').trim()
                : (ex?.technology ?? ''),
            kind: m.containsKey('kind')
                ? C4ComponentKind.fromJson(m['kind'])
                : (ex?.kind ?? C4ComponentKind.module),
            description: m.containsKey('description')
                ? (m['description'] as String? ?? '')
                : (ex?.description ?? ''),
            responsibilities: m.containsKey('responsibilities')
                ? _stringList(m['responsibilities'])
                : (ex?.responsibilities ?? const <String>[]),
          );
          comp.validate();
          if (idx >= 0) {
            components[idx] = comp;
          } else {
            components.add(comp);
          }
          c4Changes++;
        }
      }

      final remC4Rels = _stringSet(c4Map['removeRelationIds']);
      if (remC4Rels.isNotEmpty) {
        final before = c4Rels.length;
        c4Rels.removeWhere((r) => remC4Rels.contains(r.id));
        c4Changes += before - c4Rels.length;
      }
      if (c4Map['upsertRelations'] is List) {
        final validNodes = <String>{
          for (final a in actors) a.id,
          for (final c in containers) c.id,
          for (final comp in components) comp.id,
          for (final bc in working.boundedContexts) bc.id,
        };
        for (final entry in c4Map['upsertRelations'] as List) {
          if (entry is! Map) continue;
          final m = Map<String, Object?>.from(entry);
          final src = (m['sourceId'] as String? ?? '').trim();
          final dst = (m['targetId'] as String? ?? '').trim();
          final resolvedSrc = validNodes.contains(src)
              ? src
              : (resolveBc(src) ?? src);
          final resolvedDst = validNodes.contains(dst)
              ? dst
              : (resolveBc(dst) ?? dst);
          if (!validNodes.contains(resolvedSrc) ||
              !validNodes.contains(resolvedDst)) {
            throw FormatException(
              'Nœud source ou cible C4 introuvable : $src -> $dst.',
            );
          }
          final rawId = (m['id'] as String? ?? '').trim();
          final idx = rawId.isEmpty
              ? -1
              : c4Rels.indexWhere((r) => r.id == rawId);
          final ex = idx >= 0 ? c4Rels[idx] : null;
          final rel = C4Relation(
            id: ex?.id ??
                (rawId.isNotEmpty ? rawId : 'c4rel_${shortid.generate()}'),
            sourceId: resolvedSrc,
            targetId: resolvedDst,
            label: (m['label'] as String? ?? ex?.label ?? 'Interagit avec')
                .trim(),
            technology: m.containsKey('technology')
                ? (m['technology'] as String? ?? '').trim()
                : (ex?.technology ?? ''),
            isAsync: m['isAsync'] as bool? ?? (ex?.isAsync ?? false),
          );
          rel.validate();
          if (idx >= 0) {
            c4Rels[idx] = rel;
          } else {
            c4Rels.add(rel);
          }
          c4Changes++;
        }
      }

      working = working.copyWith(
        c4Architecture: C4ArchitectureSpec(
          systemTitle: title,
          actors: actors,
          containers: containers,
          components: components,
          relations: c4Rels,
        ),
      );
    }

    // 6. Fonctions métier, Produits, Value Streams & Processus
    final validCapIds = {for (final c in working.enterpriseCapabilities) c.id};

    List<String> resolveDomainIds(Object? raw, List<String>? fallback) {
      if (raw == null && fallback != null) return fallback;
      return [
        for (final id in _stringList(raw))
          if (domainIdByKey[id] != null ||
              domainIdByKey[id.toLowerCase()] != null)
            (domainIdByKey[id] ?? domainIdByKey[id.toLowerCase()]!),
      ];
    }

    List<String> resolveBcIds(Object? raw, List<String>? fallback) {
      if (raw == null && fallback != null) return fallback;
      return [
        for (final id in _stringList(raw))
          if (resolveBc(id) != null) resolveBc(id)!,
      ];
    }

    final remFnIds = _stringSet(patch['removeBusinessFunctionIds']);
    final fns = List<BusinessFunctionSpec>.from(working.businessFunctions);
    if (remFnIds.isNotEmpty) {
      final before = fns.length;
      fns.removeWhere((f) => remFnIds.contains(f.id));
      capChanges += before - fns.length;
    }
    if (patch['upsertBusinessFunctions'] is List) {
      for (final entry in patch['upsertBusinessFunctions'] as List) {
        if (entry is! Map) continue;
        final m = Map<String, Object?>.from(entry);
        final rawId = (m['id'] as String? ?? '').trim();
        final name = (m['name'] as String? ?? '').trim();
        final rawCode = (m['code'] as String? ?? '').trim();
        final code = rawCode.isNotEmpty ? rawCode : _slugify(name);
        final idx = fns.indexWhere(
          (f) => (rawId.isNotEmpty && f.id == rawId) || f.code == code,
        );
        final ex = idx >= 0 ? fns[idx] : null;
        final explicitCapId = (m['capabilityId'] as String?)?.trim();
        String? resolvedCapId;
        if (explicitCapId != null && validCapIds.contains(explicitCapId)) {
          resolvedCapId = explicitCapId;
        } else if (m.containsKey('linkedCapabilityIds')) {
          for (final id in _stringList(m['linkedCapabilityIds'])) {
            if (validCapIds.contains(id)) {
              resolvedCapId = id;
              break;
            }
          }
        }
        final fn = BusinessFunctionSpec(
          id: ex?.id ?? (rawId.isNotEmpty ? rawId : 'bfn_${shortid.generate()}'),
          code: code,
          name: name.isNotEmpty ? name : (ex?.name ?? 'Fonction'),
          description: m.containsKey('description')
              ? (m['description'] as String? ?? '')
              : (ex?.description ?? ''),
          ownerTeam: m.containsKey('ownerTeam')
              ? (m['ownerTeam'] as String? ?? '').trim()
              : (ex?.ownerTeam ?? ''),
          capabilityId: resolvedCapId ?? ex?.capabilityId,
          linkedDomainIds: resolveDomainIds(
            m.containsKey('linkedDomainIds') ? m['linkedDomainIds'] : null,
            ex?.linkedDomainIds,
          ),
          linkedBoundedContextIds: resolveBcIds(
            m.containsKey('linkedBoundedContextIds')
                ? m['linkedBoundedContextIds']
                : null,
            ex?.linkedBoundedContextIds,
          ),
        );
        fn.validate();
        if (idx >= 0) {
          fns[idx] = fn;
        } else {
          fns.add(fn);
        }
        capChanges++;
      }
    }
    working = working.copyWith(businessFunctions: fns);

    final validFnIds = {for (final f in working.businessFunctions) f.id};
    final remProdIds = _stringSet(patch['removeProductIds']);
    final prods = List<ProductSpec>.from(working.products);
    if (remProdIds.isNotEmpty) {
      final before = prods.length;
      prods.removeWhere((p) => remProdIds.contains(p.id));
      capChanges += before - prods.length;
    }
    if (patch['upsertProducts'] is List) {
      for (final entry in patch['upsertProducts'] as List) {
        if (entry is! Map) continue;
        final m = Map<String, Object?>.from(entry);
        final rawId = (m['id'] as String? ?? '').trim();
        final name = (m['name'] as String? ?? '').trim();
        final rawCode = (m['code'] as String? ?? '').trim();
        final code = rawCode.isNotEmpty ? rawCode : _slugify(name);
        final idx = prods.indexWhere(
          (p) => (rawId.isNotEmpty && p.id == rawId) || p.code == code,
        );
        final ex = idx >= 0 ? prods[idx] : null;
        final fnId = (m['businessFunctionId'] as String?)?.trim();
        final prod = ProductSpec(
          id: ex?.id ?? (rawId.isNotEmpty ? rawId : 'prod_${shortid.generate()}'),
          code: code,
          name: name.isNotEmpty ? name : (ex?.name ?? 'Produit'),
          description: m.containsKey('description')
              ? (m['description'] as String? ?? '')
              : (ex?.description ?? ''),
          productOwner: m.containsKey('productOwner')
              ? (m['productOwner'] as String? ?? '').trim()
              : (ex?.productOwner ?? ''),
          strategicType: m.containsKey('strategicType')
              ? CapabilityStrategicType.fromJson(m['strategicType'])
              : (ex?.strategicType ?? CapabilityStrategicType.core),
          maturity: m.containsKey('maturity')
              ? CapabilityMaturity.fromJson(m['maturity'])
              : (ex?.maturity ?? CapabilityMaturity.existing),
          businessFunctionId: (fnId != null && validFnIds.contains(fnId))
              ? fnId
              : ex?.businessFunctionId,
          linkedCapabilityIds: m.containsKey('linkedCapabilityIds')
              ? [
                  for (final id in _stringList(m['linkedCapabilityIds']))
                    if (validCapIds.contains(id)) id,
                ]
              : (ex?.linkedCapabilityIds ?? const <String>[]),
          linkedDomainIds: resolveDomainIds(
            m.containsKey('linkedDomainIds') ? m['linkedDomainIds'] : null,
            ex?.linkedDomainIds,
          ),
          linkedBoundedContextIds: resolveBcIds(
            m.containsKey('linkedBoundedContextIds')
                ? m['linkedBoundedContextIds']
                : null,
            ex?.linkedBoundedContextIds,
          ),
          linkedSystemIds: m.containsKey('linkedSystemIds')
              ? [
                  for (final id in _stringList(m['linkedSystemIds']))
                    if (validSystemIds.contains(id)) id,
                ]
              : (ex?.linkedSystemIds ?? const <String>[]),
        );
        prod.validate();
        if (idx >= 0) {
          prods[idx] = prod;
        } else {
          prods.add(prod);
        }
        capChanges++;
      }
    }
    working = working.copyWith(products: prods);

    final remVsIds = _stringSet(patch['removeValueStreamIds']);
    final vStreams = List<ValueStreamSpec>.from(working.valueStreams);
    if (remVsIds.isNotEmpty) {
      final before = vStreams.length;
      vStreams.removeWhere((v) => remVsIds.contains(v.id));
      capChanges += before - vStreams.length;
    }
    if (patch['upsertValueStreams'] is List) {
      for (final entry in patch['upsertValueStreams'] as List) {
        if (entry is! Map) continue;
        final m = Map<String, Object?>.from(entry);
        final rawId = (m['id'] as String? ?? '').trim();
        final name = (m['name'] as String? ?? '').trim();
        final rawCode = (m['code'] as String? ?? '').trim();
        final code = rawCode.isNotEmpty ? rawCode : _slugify(name);
        final idx = vStreams.indexWhere(
          (v) => (rawId.isNotEmpty && v.id == rawId) || v.code == code,
        );
        final ex = idx >= 0 ? vStreams[idx] : null;
        final rawSteps = m['steps'];
        final steps = <ValueStreamStepSpec>[
          if (rawSteps is List)
            for (final s in rawSteps)
              if (s is Map)
                ValueStreamStepSpec(
                  id: ((s['id'] as String?)?.trim().isNotEmpty ?? false)
                      ? (s['id'] as String).trim()
                      : 'vstep_${shortid.generate()}',
                  name: (s['name'] as String? ?? '').trim(),
                  description: s['description'] as String? ?? '',
                  outcome: s['outcome'] as String? ?? '',
                  capabilityId:
                      validCapIds.contains((s['capabilityId'] as String?)?.trim())
                      ? (s['capabilityId'] as String).trim()
                      : null,
                  boundedContextId: resolveBc(s['boundedContextId']),
                ),
        ];
        final vs = ValueStreamSpec(
          id: ex?.id ?? (rawId.isNotEmpty ? rawId : 'vs_${shortid.generate()}'),
          code: code,
          name: name.isNotEmpty ? name : (ex?.name ?? 'Value Stream'),
          description: m.containsKey('description')
              ? (m['description'] as String? ?? '')
              : (ex?.description ?? ''),
          customerSegment: m.containsKey('customerSegment')
              ? (m['customerSegment'] as String? ?? '').trim()
              : (ex?.customerSegment ?? ''),
          ownerTeam: m.containsKey('ownerTeam')
              ? (m['ownerTeam'] as String? ?? '').trim()
              : (ex?.ownerTeam ?? ''),
          steps: steps.isNotEmpty ? steps : (ex?.steps ?? const []),
          linkedCapabilityIds: m.containsKey('linkedCapabilityIds')
              ? [
                  for (final id in _stringList(m['linkedCapabilityIds']))
                    if (validCapIds.contains(id)) id,
                ]
              : (ex?.linkedCapabilityIds ?? const <String>[]),
          linkedBoundedContextIds: resolveBcIds(
            m.containsKey('linkedBoundedContextIds')
                ? m['linkedBoundedContextIds']
                : null,
            ex?.linkedBoundedContextIds,
          ),
        );
        vs.validate();
        if (idx >= 0) {
          vStreams[idx] = vs;
        } else {
          vStreams.add(vs);
        }
        capChanges++;
      }
    }
    working = working.copyWith(valueStreams: vStreams);

    final validVsIds = {for (final v in working.valueStreams) v.id};
    final remProcIds = _stringSet(patch['removeBusinessProcessIds']);
    final procs = List<BusinessProcessSpec>.from(working.businessProcesses);
    if (remProcIds.isNotEmpty) {
      final before = procs.length;
      procs.removeWhere((p) => remProcIds.contains(p.id));
      capChanges += before - procs.length;
    }
    if (patch['upsertBusinessProcesses'] is List) {
      for (final entry in patch['upsertBusinessProcesses'] as List) {
        if (entry is! Map) continue;
        final m = Map<String, Object?>.from(entry);
        final rawId = (m['id'] as String? ?? '').trim();
        final name = (m['name'] as String? ?? '').trim();
        final rawCode = (m['code'] as String? ?? '').trim();
        final code = rawCode.isNotEmpty ? rawCode : _slugify(name);
        final idx = procs.indexWhere(
          (p) => (rawId.isNotEmpty && p.id == rawId) || p.code == code,
        );
        final ex = idx >= 0 ? procs[idx] : null;
        final vsId = (m['valueStreamId'] as String?)?.trim();
        final rawSteps = m['steps'];
        final steps = <BusinessProcessStepSpec>[
          if (rawSteps is List)
            for (final s in rawSteps)
              if (s is Map)
                BusinessProcessStepSpec(
                  id: ((s['id'] as String?)?.trim().isNotEmpty ?? false)
                      ? (s['id'] as String).trim()
                      : 'pstep_${shortid.generate()}',
                  name: (s['name'] as String? ?? '').trim(),
                  actorOrRole: (s['actorOrRole'] as String? ?? '').trim(),
                  description: s['description'] as String? ?? '',
                  boundedContextId: resolveBc(s['boundedContextId']),
                  serviceId:
                      validSystemIds.contains(
                        (s['serviceId'] as String?)?.trim(),
                      )
                      ? (s['serviceId'] as String).trim()
                      : null,
                  useCaseRef: (s['useCaseRef'] as String? ?? '').trim(),
                  eventOrOutput: (s['eventOrOutput'] as String? ?? '').trim(),
                ),
        ];
        final proc = BusinessProcessSpec(
          id: ex?.id ?? (rawId.isNotEmpty ? rawId : 'proc_${shortid.generate()}'),
          code: code,
          name: name.isNotEmpty ? name : (ex?.name ?? 'Processus'),
          description: m.containsKey('description')
              ? (m['description'] as String? ?? '')
              : (ex?.description ?? ''),
          valueStreamId: (vsId != null && validVsIds.contains(vsId))
              ? vsId
              : ex?.valueStreamId,
          ownerTeam: m.containsKey('ownerTeam')
              ? (m['ownerTeam'] as String? ?? '').trim()
              : (ex?.ownerTeam ?? ''),
          trigger: m.containsKey('trigger')
              ? (m['trigger'] as String? ?? '').trim()
              : (ex?.trigger ?? ''),
          outcome: m.containsKey('outcome')
              ? (m['outcome'] as String? ?? '').trim()
              : (ex?.outcome ?? ''),
          steps: steps.isNotEmpty ? steps : (ex?.steps ?? const []),
          linkedBoundedContextIds: resolveBcIds(
            m.containsKey('linkedBoundedContextIds')
                ? m['linkedBoundedContextIds']
                : null,
            ex?.linkedBoundedContextIds,
          ),
        );
        proc.validate();
        if (idx >= 0) {
          procs[idx] = proc;
        } else {
          procs.add(proc);
        }
        capChanges++;
      }
    }
    working = working.copyWith(businessProcesses: procs);

    // 7. Suppression d'applicatifs (`removeSystemIds` / `removeSystems`)
    if (pendingRemoveSystemKeys.isNotEmpty) {
      final removedIds = <String>{};
      for (final key in pendingRemoveSystemKeys) {
        final match = resolveSystem(key);
        if (match == null || !removedIds.add(match.id)) continue;
        final boundConfigs = working.configurationEntries
            .where((c) => c.microserviceId == match.id)
            .length;
        if (boundConfigs > 0) {
          throw FormatException(
            'Suppression refusée pour l’applicatif « ${match.name} » (${match.serviceCode}) : '
            '$boundConfigs entrée(s) de configuration y sont rattachées.',
          );
        }
        working = working.withoutService(match.id);
        sysChanges++;
      }
    }

    working = working.copyWith(updatedAt: DateTime.now().toUtc());
    working.validate();

    final summaryParts = <String>[
      if (sysChanges > 0) '$sysChanges applicatif(s)',
      if (capChanges > 0) '$capChanges capability(s)',
      if (bcChanges > 0) '$bcChanges Bounded Context(s)',
      if (relChanges > 0) '$relChanges relation(s) DDD',
      if (depChanges > 0) '$depChanges dépendance(s)',
      if (c4Changes > 0) '$c4Changes élément(s) C4',
    ];
    final summary = summaryParts.isEmpty
        ? ''
        : 'Cartographie mise à jour : ${summaryParts.join(', ')}.';

    return ContextMapPatchResult(
      catalog: working,
      summary: summary,
      capabilitiesChanged: capChanges,
      boundedContextsChanged: bcChanges,
      relationsChanged: relChanges,
      dependenciesChanged: depChanges,
      c4Changed: c4Changes,
      systemsChanged: sysChanges,
    );
  }

  static DomainCatalog _mergeSystemReferences(
    DomainCatalog catalog, {
    required Microservice source,
    required Microservice target,
  }) {
    final srcId = source.id;
    final dstId = target.id;

    // 1. Fusionner les capabilities portées par `source` vers `target`.
    final mergedCaps = List<SystemCapability>.from(target.capabilities);
    final existingCapKeys = <String>{
      for (final c in mergedCaps) c.code.toLowerCase(),
    };
    for (final cap in source.capabilities) {
      if (existingCapKeys.add(cap.code.toLowerCase())) {
        mergedCaps.add(cap);
      }
    }
    final nextServices = [
      for (final s in catalog.microservices)
        if (s.id == dstId) s.copyWith(capabilities: mergedCaps) else s,
    ];

    // 2. Remapper Bounded Contexts (systemIds, exposedApis, publishedEvents).
    final nextBcs = [
      for (final bc in catalog.boundedContexts)
        bc.copyWith(
          systemIds: <String>{
            for (final id in bc.systemIds) id == srcId ? dstId : id,
          }.toList(growable: false),
          exposedApis: [
            for (final api in bc.exposedApis)
              api.ownerServiceId == srcId
                  ? api.copyWith(ownerServiceId: dstId)
                  : api,
          ],
          publishedEvents: [
            for (final ev in bc.publishedEvents)
              ev.ownerServiceId == srcId
                  ? ev.copyWith(ownerServiceId: dstId)
                  : ev,
          ],
        ),
    ];

    // 3. Remapper et dédupliquer les dépendances Context Map.
    final nextDeps = <ContextDependency>[];
    final seenDepKeys = <String>{};
    for (final dep in catalog.contextDependencies) {
      final remapped = dep.copyWith(
        sourceServiceId:
            dep.sourceServiceId == srcId ? dstId : dep.sourceServiceId,
        targetSystemId:
            dep.targetSystemId == srcId ? dstId : dep.targetSystemId,
      );
      final sig =
          '${remapped.sourceContextId}|${remapped.sourceServiceId ?? ''}|'
          '${remapped.targetContextId ?? ''}|${remapped.targetSystemId ?? ''}|'
          '${remapped.mode.name}|${remapped.contractOrEvent.trim().toLowerCase()}';
      if (seenDepKeys.add(sig)) {
        nextDeps.add(remapped);
      }
    }

    // 4. Remapper les conteneurs C4.
    final nextC4 = catalog.c4Architecture.copyWith(
      containers: [
        for (final c in catalog.c4Architecture.containers)
          c.linkedMicroserviceId == srcId
              ? c.copyWith(linkedMicroserviceId: dstId)
              : c,
      ],
    );

    // 5. Remapper Produits et Processus Métier.
    final nextProducts = [
      for (final p in catalog.products)
        p.linkedSystemIds.contains(srcId)
            ? p.copyWith(
                linkedSystemIds: <String>{
                  for (final id in p.linkedSystemIds) id == srcId ? dstId : id,
                }.toList(growable: false),
              )
            : p,
    ];
    final nextProcs = [
      for (final proc in catalog.businessProcesses)
        proc.steps.any((s) => s.serviceId == srcId)
            ? proc.copyWith(
                steps: [
                  for (final step in proc.steps)
                    step.serviceId == srcId
                        ? step.copyWith(serviceId: dstId)
                        : step,
                ],
              )
            : proc,
    ];

    return catalog
        .copyWith(
          microservices: nextServices,
          boundedContexts: nextBcs,
          contextDependencies: nextDeps,
          c4Architecture: nextC4,
          products: nextProducts,
          businessProcesses: nextProcs,
        )
        .withoutService(srcId);
  }

  static ExposedApiSpec _parseExposedApi(
    Map<String, Object?> map,
    Set<String> validSystemIds,
  ) {
    final rawOwner = (map['ownerServiceId'] as String?)?.trim();
    final api = ExposedApiSpec(
      id: ((map['id'] as String?)?.trim().isNotEmpty ?? false)
          ? (map['id'] as String).trim()
          : 'api_${shortid.generate()}',
      name: (map['name'] as String? ?? '').trim(),
      protocol: ((map['protocol'] as String?)?.trim().isNotEmpty ?? false)
          ? (map['protocol'] as String).trim()
          : 'REST',
      endpoint: (map['endpoint'] as String? ?? '').trim(),
      description: map['description'] as String? ?? '',
      ownerServiceId: (rawOwner != null && validSystemIds.contains(rawOwner))
          ? rawOwner
          : null,
      isPublic: map['isPublic'] as bool? ?? false,
      sla: (map['sla'] as String? ?? '').trim(),
    );
    api.validate();
    return api;
  }

  static PublishedEventSpec _parsePublishedEvent(
    Map<String, Object?> map,
    Set<String> validSystemIds,
  ) {
    final rawOwner = (map['ownerServiceId'] as String?)?.trim();
    final ev = PublishedEventSpec(
      id: ((map['id'] as String?)?.trim().isNotEmpty ?? false)
          ? (map['id'] as String).trim()
          : 'evt_${shortid.generate()}',
      name: (map['name'] as String? ?? '').trim(),
      channel: (map['channel'] as String? ?? '').trim(),
      description: map['description'] as String? ?? '',
      payloadSummary: _stringList(map['payloadSummary']),
      ownerServiceId: (rawOwner != null && validSystemIds.contains(rawOwner))
          ? rawOwner
          : null,
    );
    ev.validate();
    return ev;
  }

  static Set<String> _stringSet(Object? raw) {
    if (raw is! List) return const <String>{};
    return <String>{
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    };
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return <String>[
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }

  static String _slugify(String raw) {
    final lower = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (lower.length >= 2) {
      return lower.length > 48 ? lower.substring(0, 48) : lower;
    }
    return 'ctx-${shortid.generate().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}';
  }
}
