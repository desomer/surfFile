/// Agent IA spécialisé d'Architecte Entreprise & DDD pour l'atelier
/// « Cartographie · Capability Map, Context Map & Modèle C4 »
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

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      capabilitiesChanged > 0 ||
      boundedContextsChanged > 0 ||
      relationsChanged > 0 ||
      dependenciesChanged > 0 ||
      c4Changed > 0;
}

/// Orchestre les instructions système, la construction du contexte et la fusion
/// déterministe des patches JSON pour la Capability Map, les Bounded Contexts,
/// le Context Map (relations DDD & dépendances) et le Modèle C4.
abstract final class ContextMapAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.contextMapWorkshopToolNames,
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    'inspect_adr',
    'list_design_domain_models',
    'list_design_use_cases',
    'list_design_endpoints',
    'list_design_outbound_mappings',
    'list_tech_stacks_and_environments',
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

Tu interviens dans l'atelier **Cartographie · Capability Map, Context Map & Modèle C4** qui couvre les 5 niveaux de l'architecture moderne :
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
8. **Capability Map** : capacités métier stables L1/L2 (indépendantes de l'organigramme technique), reliées aux Bounded Contexts.
9. **Modèle C4** : Acteurs (`Person`/`Person_Ext`), Conteneurs (`webApp`, `mobileApp`, `bff`, `apiService`, `worker`, `database`, `messageBroker`, `cache`, `externalSystem`) rattachés aux Bounded Contexts et flux `C4Relation`.

RÈGLES STRICTES :
- N'invente jamais un `domainId` ou un `systemId` qui n'existe pas dans le catalogue fourni : utilise uniquement les IDs présents dans le contexte. Si aucun domaine n'existe encore, signale-le clairement dans `message` sans fabriquer de `domainId` fictif.
- Lors d'une mise à jour, conserve les `id` existants des éléments modifiés afin d'éviter les doublons.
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
        "linkedBoundedContextIds": ["bc_ordering"]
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
    }
  }
}
```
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
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
  }) {
    final encoder = const JsonEncoder.withIndent('  ');
    final snapshot = <String, Object?>{
      'activeTab': activeTabLabel,
      'focusedDomainId': ?focusedDomainId,
      'focusedBoundedContextId': ?focusedBoundedContextId,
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

    final b = StringBuffer()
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

    final domainIdByKey = <String, String>{
      for (final d in catalog.domains) ...{
        d.id: d.id,
        d.domainCode.toLowerCase(): d.id,
        d.name.toLowerCase(): d.id,
      },
    };
    final validSystemIds = <String>{
      for (final s in catalog.microservices) s.id,
    };

    var working = catalog;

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
          linkedSystemCapabilityIds:
              existing?.linkedSystemCapabilityIds ?? const <String>[],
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
        c4Rels.removeWhere(
          (r) =>
              remContainers.contains(r.sourceId) ||
              remContainers.contains(r.targetId),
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
          relations: c4Rels,
        ),
      );
    }

    working = working.copyWith(updatedAt: DateTime.now().toUtc());
    working.validate();

    final summaryParts = <String>[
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
    );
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
