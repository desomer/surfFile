/// Agent IA spécialisé pour la conception des « Points d’entrée entrants »
/// (routes API REST / OpenAPI 3.0.3) à partir de l'étape précédente
/// « Cas d’usage & orchestration » ([InboundEndpointsAiAgent]).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../models/usecase_orchestration_spec.dart';
import '../services/endpoint_usecase_links_resolver.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Orchestre les instructions système, l'injection du contexte
/// (notamment les Use Cases & Sagas de l'étape précédente) et la fusion des
/// patches JSON pour les « Points d’entrée entrants ».
abstract final class InboundEndpointsAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'list_design_domain_models',
    'inspect_adr',
  };

  /// Outils d'inspection en lecture seule du projet Spec actif et du catalogue Design.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_example_mapping',
    'get_business_rules',
    'get_debug_entries',
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte API REST, GraphQL & AsyncAPI.
  static const String systemInstruction = '''
Tu es un Architecte API REST (OpenAPI 3.0.3), GraphQL (SDL) et Event-Driven (AsyncAPI 3.0.0), expert en Architecture Hexagonale (couche Inbound : contrôleurs HTTP, resolvers GraphQL Query/Mutation/Subscription, consumers Kafka/AMQP/MQTT, événements, DTO d'entrée/sortie, codes statut et sécurité).
À partir de l'étape précédente **« Cas d’usage & orchestration »** (Use Cases CQRS Commands/Queries, entrées `triggerInputs`, sorties `outputs`, événements `emittedEvents`, erreurs métier `possibleErrors`, Sagas) ainsi que des **Modèles, Contrats et Value Objects** du domaine en cours, tu conçois et proposes les **routes API REST, opérations GraphQL et canaux événementiels AsyncAPI** (`DomainInboundEndpoints`).

RÈGLES DE CONCEPTION API OBLIGATOIRES :
1. **Correspondance CQRS → REST (OpenAPI 3.0.3)** :
   - Un Use Case `query` devient un endpoint `GET` (collection `/resources?filter:string&page:int=1&limit:int=20` ou détail `/resources/{id:uuid}`).
   - Un Use Case `command` de création devient `POST /resources` (réponse `201` + `400`/`409`/`422`).
   - Un Use Case `command` de mise à jour devient `PUT` ou `PATCH /resources/{id:uuid}` (ou sous-ressource métier, ex. `PATCH /products/{productId:uuid}/price`).
   - Un Use Case `command` de suppression devient `DELETE /resources/{id:uuid}` (`204` ou `200`).
2. **Correspondance CQRS → GraphQL (SDL)** :
   - Un Use Case `query` devient `QUERY <operationName>` (ex. `QUERY companyById`, `QUERY searchCompanies`).
   - Un Use Case `command` devient `MUTATION <operationName>` (ex. `MUTATION createCompany`).
   - Un flux temps réel devient `SUBSCRIPTION <operationName>` (ex. `SUBSCRIPTION companyUpdated`).
   - `path` est le nom exact de l'opération GraphQL en camelCase (`[A-Za-z_][A-Za-z0-9_]*`, SANS `/` initial).
   - Renseigne optionnellement `graphqlEndpoint` (ex. `/graphql`, défaut `/graphql`).
   - `requestSource` utilise les sections `headers:` et `arguments:` ; `responsesSource` utilise `data:` et `errors:`.
   - Dans le DSL GraphQL, utilise `id` pour le scalaire natif GraphQL `ID`, `A | B` en sortie pour générer un vrai `union` SDL, et optionnellement des types partagés (`interface Node:`, `type Company implements Node:`, `input CreateCompanyInput:`).
3. **Correspondance Événements / Sagas → AsyncAPI 3.0.0 (ENTRANTS UNIQUEMENT)** :
   - Cette vue décrit EXCLUSIVEMENT les **points d’entrée entrants** (driving adapters) : n'utilise JAMAIS `PUBLISH` ni `SEND` (les publications d’événements relèvent des adaptateurs sortants / Outbound).
   - Les consommateurs entrants (messages/événements externes ou déclencheurs de Use Cases/Sagas consommés depuis un bus) utilisent uniquement `SUBSCRIBE` ou `RECEIVE` (ex. `SUBSCRIBE orders.{orderId:uuid}.created`, `RECEIVE payments.authorized`).
   - Renseigne `asyncProtocol` (`kafka`, `amqp`, `mqtt`, `ws`, `nats`, `redis`, `sqs`, `sns`…), `messageName` (ex. `OrderCreatedEvent`), `contentType` (`application/json`, `application/avro`, `application/cloudevents+json`), et `correlationId` (ex. `\$message.header#/correlationId`).
   - Pour un canal AsyncAPI, `requestSource` utilise les sections `parameters:`, `headers:`, `payload:` et `responsesSource` utilise `reply:` / `dlq:`.
4. **Syntaxe URL / Opération DSL (sans espace autour de `:`)** :
   - REST : `{productId:uuid}`, `{orderId:int}` + query params `?currency:string!&limit:int=20&includeTax:bool=false`.
   - GraphQL : identifiant simple `companyById`, `createCompany` (sans `/` ni espace ; dans le DSL YAML brut, la signature inline optionnelle `QUERY companyById(id:id!, includeArchived:bool=false): Company?` est aussi supportée et synchronisée automatiquement avec `arguments:` et `data:`).
   - AsyncAPI : `orders.{orderId:uuid}.created` ou `pricing/{region:string}/updated` (avec ou sans `/` initial).
   - Aucune espace dans `path`.
5. **Schémas Request/Message & Responses/Reply en YAML DSL (`yaml2jsonSchemas`)** :
   - REST `requestSource` : `path:`, `query:`, `header:`, `cookie:`, `body:`.
   - REST `responsesSource` : codes statut HTTP numériques (`200:`, `201:`, `204:`, `400:`, `401:`, `403:`, `404:`, `409:`, `422:`, `500:`).
   - GraphQL `requestSource` : `headers:`, `arguments:`.
   - GraphQL `responsesSource` : `data:`, `errors:`.
   - AsyncAPI `requestSource` : `parameters:`, `headers:`, `payload:`.
   - AsyncAPI `responsesSource` : `reply:`, `dlq:` (optionnel).
   - N'invente JAMAIS un nom de type inconnu : utilise uniquement les primitifs (`string`, `int`, `integer`, `number`, `float`, `double`, `decimal`, `bool`, `boolean`, `id`, `uuid`, `email`, `url`, `uri`, `date`, `datetime`, `time`, `json`, `any`, `enum(...)`) ou un type présent dans `TYPES EXTERNES DISPONIBLES`.
6. **Regroupement & Documentation** :
   - Regroupe les routes par ressource/contrôleur (`group`, ex. `products`, `graphql`, `events`).
   - Renseigne `title`, `operationId`, `description` (lien vers `UC-xxx` / `SAGA-xxx`), `security` (`bearerAuth`, `apiKey`, `oauth2`, `basicAuth` ou `public`) et `requestPropertyMeta` / `responsePropertyMeta`.
   - Lie explicitement chaque point d’entrée aux Use Cases qu’il expose via `linkedUseCaseCodes` (codes `UC-xxx`) et aux Sagas qu’il déclenche ou alimente via `linkedSagaCodes` (codes `SAGA-xxx` listés dans « Sagas orchestrées »). N’utilise que des codes existants ; une clé fournie remplace la liste complète, une clé absente conserve les liens existants.

Réponds EXCLUSIVEMENT en français pour les textes métier (`message`, `askUser`, `title`, `description`, métadonnées) et utilise des identifiants techniques anglais propres pour les routes, opérations GraphQL, canaux, `group`, `operationId`, `messageName` et champs.
Renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant la clé `"message"` EN PREMIER :
{
  "message": "Synthèse claire en français des routes REST, opérations GraphQL et/ou canaux AsyncAPI proposés",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de conception API ?",
        "description": "Contexte court (optionnel)",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "default": "Option A",
        "allowOther": true
      }
    ]
  },
  "specPatch": { ... }
}
Règles strictes :
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` et fournis toujours `"default"`.
- Lorsque l'action est claire, mets `"askUser": null` et fournis un `"specPatch"`.
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR « POINTS D’ENTRÉE ENTRANTS » (REST OpenAPI 3.0.3, GraphQL SDL & AsyncAPI 3.0.0) :
{
  "endpoints": [
    {
      "group": "pricing",
      "method": "GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|QUERY|MUTATION|SUBSCRIPTION|SUBSCRIBE|RECEIVE",
      "path": "/products/{productId:uuid}/price?currency:string!&includeTax:bool=false",
      "graphqlEndpoint": "/graphql (uniquement pour QUERY/MUTATION/SUBSCRIPTION)",
      "title": "Consulter le tarif d’un produit",
      "operationId": "getProductPrice",
      "description": "Expose le Use Case UC-001 (GetProductPrice)...",
      "security": "bearerAuth|apiKey|oauth2|basicAuth|public|",
      "tags": ["pricing", "products"],
      "linkedUseCaseCodes": ["UC-001"],
      "linkedSagaCodes": ["SAGA-001"],
      "linkedBusinessRuleCodes": ["RG-001"],
      "version": "0.1.0",
      "deprecated": false,
      "asyncProtocol": "kafka|amqp|mqtt|ws|nats|redis|sqs|sns|googlepubsub|stomp (uniquement pour AsyncAPI)",
      "messageName": "ProductPriceUpdatedEvent (uniquement pour AsyncAPI)",
      "contentType": "application/json|application/avro|application/protobuf|application/cloudevents+json",
      "correlationId": "\$message.header#/correlationId (optionnel AsyncAPI)",
      "requestSource": "path:\\n  productId: uuid!\\nquery:\\n  currency: string!\\nheader:\\ncookie:\\nbody:\\n",
      "responsesSource": "200:\\n  productId: uuid!\\n  amount: decimal!\\n404:\\n  message: string!\\n",
      "requestPropertyMeta": {
        "path.productId": { "description": "Identifiant produit", "example": "550e8400-e29b-41d4-a716-446655440000" }
      },
      "responsePropertyMeta": {
        "200.amount": { "description": "Tarif TTC", "example": "49.90" }
      }
    }
  ],
  "removeEndpoints": ["GET /ancien/chemin", "SUBSCRIBE ancien.topic"]
}
''';

  /// Construit le prompt d'un tour IA en injectant l'étape précédente
  /// (`Cas d'usage & orchestration`), les contrats/VO, les routes existantes
  /// et l'éventuel endpoint en cours d'édition.
  static String buildTurnPrompt({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required BusinessObjectModelPreferences modelPreferences,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? focusedEndpointId,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
    int maxHistoryEntries = 10,
  }) {
    final endpointsDoc = domain.inboundEndpoints ?? DomainInboundEndpoints.empty;
    final orchestration =
        domain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
    final contracts = domain.contracts ?? DomainContracts.empty;
    final resolvedVos = catalog.resolvedValueObjectsForDomain(domain.id);
    final domainServices = catalog.microservices
        .where((s) => s.domainId == domain.id)
        .toList();
    final domainEnvs = catalog.environments
        .where((e) => e.domainId == domain.id)
        .toList();
    final focusedEndpoint = endpointsDoc.endpointById(focusedEndpointId);

    final externalTypes = <String>{};
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        externalTypes.add(DomainContracts.technicalNameOf(entry));
      }
    }
    for (final item in resolvedVos) {
      externalTypes.add(item.spec.technicalName);
    }

    final buf = StringBuffer()
      ..writeln(
        'CONTEXTE : POINTS D’ENTRÉE ENTRANTS (API REST / OPENAPI 3.0.3) '
        'POUR LE DOMAINE APPLICATIF « ${domain.name} » (${domain.domainCode})',
      )
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    if (domain.description.trim().isNotEmpty) {
      buf.writeln(
        '\nDESCRIPTION DU DOMAINE APPLICATIF : ${domain.description.trim()}',
      );
    }

    // 1. Étape précédente : Cas d'usage & orchestration (source primaire)
    buf.writeln(
      '\n=== ÉTAPE PRÉCÉDENTE : CAS D’USAGE & ORCHESTRATION DU DOMAINE APPLICATIF ===',
    );
    if (orchestration.isEmpty) {
      buf.writeln(
        '(Aucun Use Case ni Saga encore défini dans « Cas d’usage & orchestration ».)',
      );
    } else {
      if (orchestration.cartography.isNotEmpty) {
        buf.writeln('Cartographie Bounded Contexts :');
        for (final bc in orchestration.cartography) {
          buf.writeln(
            '- ${bc.boundedContext} : ${bc.description} '
            '[UC: ${bc.useCaseCodes.join(', ')}'
            '${bc.sagaCodes.isEmpty ? '' : ' | Sagas: ${bc.sagaCodes.join(', ')}'}]',
          );
        }
      }
      if (orchestration.useCases.isNotEmpty) {
        buf.writeln('\nUse Cases applicatifs (${orchestration.useCases.length}) :');
        for (final uc in orchestration.useCases) {
          buf.writeln(
            '- [${uc.code}] ${uc.name} (${uc.cqrsType.name.toUpperCase()}) '
            '— ${uc.title}'
            '${uc.boundedContext.isNotEmpty ? ' [Contexte: ${uc.boundedContext}]' : ''}'
            '${uc.targetAggregate.isNotEmpty ? ' [Agrégat: ${uc.targetAggregate}]' : ''}',
          );
          if (uc.businessGoal.isNotEmpty) {
            buf.writeln('  Objectif : ${uc.businessGoal}');
          }
          if (uc.inboundPort.isNotEmpty) {
            buf.writeln('  Port entrant : ${uc.inboundPort}');
          }
          if (uc.triggerInputs.isNotEmpty) {
            final inputs = uc.triggerInputs
                .map(
                  (f) =>
                      '${f.name}:${f.type}${f.required == true ? '!' : ''}'
                      '${f.constraints.isEmpty ? '' : '(${f.constraints})'}',
                )
                .join(', ');
            buf.writeln('  Entrées (triggerInputs) : $inputs');
          }
          if (uc.outputs.isNotEmpty) {
            final outputs = uc.outputs
                .map((f) => '${f.name}:${f.type}')
                .join(', ');
            buf.writeln('  Sorties (outputs) : $outputs');
          }
          if (uc.emittedEvents.isNotEmpty) {
            buf.writeln(
              '  Événements émis (AsyncAPI) : ${uc.emittedEvents.join(', ')}',
            );
          }
          if (uc.possibleErrors.isNotEmpty) {
            buf.writeln('  Erreurs métier : ${uc.possibleErrors.join(', ')}');
          }
          if (uc.concurrencyAndIdempotency.isNotEmpty) {
            buf.writeln(
              '  Concurrence / Idempotence : ${uc.concurrencyAndIdempotency}',
            );
          }
          if (uc.linkedSpecRefs.isNotEmpty) {
            buf.writeln('  Références Spec : ${uc.linkedSpecRefs.join(', ')}');
          }
        }
      }
      if (orchestration.sagas.isNotEmpty) {
        buf.writeln('\nSagas orchestrées (${orchestration.sagas.length}) :');
        for (final saga in orchestration.sagas) {
          buf.writeln(
            '- [${saga.code}] ${saga.name} (${saga.coordinationMode.name}) — ${saga.title} '
            '| Déclencheur : ${saga.triggerEventOrCommand} '
            '| Contextes : ${saga.boundedContexts.join(', ')}',
          );
        }
      }
    }

    // 2. Types externes utilisables dans requestSource / responsesSource
    final sortedExternal = externalTypes.toList()..sort();
    buf.writeln(
      '\n=== TYPES EXTERNES DISPONIBLES DANS CE DOMAINE APPLICATIF (${sortedExternal.length}) ===',
    );
    if (sortedExternal.isEmpty) {
      buf.writeln('(Aucun contrat/VO : utilise uniquement les types primitifs.)');
    } else {
      buf.writeln(sortedExternal.join(', '));
      for (final group in contracts.groups) {
        for (final entry in group.children.take(25)) {
          final obj = contracts.objectFor(entry);
          final attrs = obj.attributes
              .take(10)
              .map((a) => '${a.name}:${a.type.dslKeyword}${a.required ? '!' : ''}')
              .join(', ');
          buf.writeln(
            '- ${DomainContracts.technicalNameOf(entry)} (${entry.type})'
            '${attrs.isEmpty ? '' : ' { $attrs }'}',
          );
        }
      }
    }

    // 3. Applicatifs & Environnements du domaine applicatif
    if (domainServices.isNotEmpty) {
      buf.writeln('\nAPPLICATIFS DU DOMAINE APPLICATIF :');
      for (final svc in domainServices) {
        buf.writeln('- ${svc.name} (${svc.kind.shortLabel}, code=${svc.serviceCode})');
      }
    }
    if (domainEnvs.isNotEmpty) {
      buf.writeln(
        'ENVIRONNEMENTS : ${domainEnvs.map((e) => '${e.name} (${e.environmentCode})').join(', ')}',
      );
    }

    // 4. État actuel des points d'entrée entrants
    buf.writeln('\n=== ÉTAT ACTUEL DES POINTS D’ENTRÉE ENTRANTS ===');
    if (endpointsDoc.endpoints.isEmpty) {
      buf.writeln('(Aucun endpoint défini pour le moment.)');
    } else {
      buf.writeln('DSL actuel :\n${endpointsDoc.source.trim()}');
      buf.writeln('\nDétails enregistrés :');
      for (final ep in endpointsDoc.endpoints) {
        final d = endpointsDoc.detailsFor(ep.id);
        final group = ep.parent?.name ?? 'root';
        buf.writeln(
          '- [$group] ${DomainInboundEndpoints.methodOf(ep)} '
          '${DomainInboundEndpoints.pathOf(ep)} '
          '(v${d.version}, security=${d.security.isEmpty ? 'none' : d.security})'
          '${d.title.isEmpty ? '' : ' — ${d.title}'}',
        );
      }
    }

    if (focusedEndpoint != null) {
      final fd = endpointsDoc.detailsFor(focusedEndpoint.id);
      buf
        ..writeln(
          '\n=== FOCUS ACTUEL (FICHE OUVERTE PAR L’UTILISATEUR) : '
          '${DomainInboundEndpoints.methodOf(focusedEndpoint)} '
          '${DomainInboundEndpoints.openApiPathOf(focusedEndpoint)} ===',
        )
        ..writeln('Title: ${fd.title}')
        ..writeln('OperationId: ${fd.operationId}')
        ..writeln('Request DSL:\n${fd.requestSource.trim()}')
        ..writeln('Responses DSL:\n${fd.responsesSource.trim()}');
    }

    // 5. Contexte projet actif / Glossaire / ADR (compact)
    if (activeProject != null) {
      buf.writeln(
        '\nPROJET SPEC ACTIF : « ${activeProject.name} » '
        '(${activeProject.cahierDesCharges.useCases.length} UC Spec, '
        '${activeProject.businessRules.length} règles métier).',
      );
    }
    if (companyGlossary != null && companyGlossary.terms.isNotEmpty) {
      final sample = companyGlossary.terms
          .take(12)
          .map((t) => t.term)
          .join(', ');
      buf.writeln('GLOSSAIRE D’ENTREPRISE (extrait) : $sample');
    }
    if (adrCatalog != null && adrCatalog.records.isNotEmpty) {
      final relevantAdrs = adrCatalog.records
          .where((r) => r.domainId == null || r.domainId == domain.id)
          .take(8)
          .map((r) => '${r.code}: ${r.title} (${r.status.name})')
          .toList();
      if (relevantAdrs.isNotEmpty) {
        buf.writeln('ADR APPLICABLES : ${relevantAdrs.join(' | ')}');
      }
    }

    // 6. Historique de conversation
    final recentHistory = history.length > maxHistoryEntries
        ? history.sublist(history.length - maxHistoryEntries)
        : history;
    if (recentHistory.isNotEmpty) {
      buf.writeln('\n=== HISTORIQUE DE LA CONVERSATION ===');
      for (final msg in recentHistory) {
        final role = msg.isUser ? 'UTILISATEUR' : 'ASSISTANT';
        buf.writeln('$role : ${msg.text}');
      }
    }

    buf
      ..writeln('\n=== DEMANDE UTILISATEUR ===')
      ..writeln(
        userInput.trim().isEmpty
            ? 'Pose des questions complémentaires pertinentes pour affiner la conception des routes API.'
            : userInput.trim(),
      );

    return buf.toString();
  }

  /// Fusionne un `"specPatch"` IA dans [current] en validant le YAML DSL,
  /// en conservant les IDs stables des endpoints existants et en retournant
  /// un résumé concis des modifications appliquées.
  static ({DomainInboundEndpoints document, String summary}) applyPatch(
    DomainInboundEndpoints current,
    Map<String, Object?> patch, {
    FunctionalDomain? domain,
    DomainCatalog? catalog,
    SpecForgeProject? activeProject,
    Set<String> externalTypes = const <String>{},
  }) {
    final rawEndpoints = patch['endpoints'];
    final rawRemovals = patch['removeEndpoints'];

    final toRemove = <String>{};
    if (rawRemovals is List) {
      for (final item in rawRemovals) {
        final text = '$item'.trim();
        if (text.isNotEmpty) toRemove.add(text);
      }
    }

    final parsedItems = <_PatchEndpoint>[];
    if (rawEndpoints is List) {
      for (final raw in rawEndpoints) {
        if (raw is! Map) {
          throw const FormatException(
            'Chaque entrée de "endpoints" doit être un objet JSON.',
          );
        }
        parsedItems.add(
          _PatchEndpoint.fromJson(
            Map<String, Object?>.from(raw),
            externalTypes: externalTypes,
          ),
        );
      }
    }

    if (parsedItems.isEmpty && toRemove.isEmpty) {
      return (document: current, summary: '');
    }

    // Reconstruit l'arborescence groupée à partir des routes existantes.
    final grouped = <String, List<_RouteEntry>>{};
    final rootEntries = <_RouteEntry>[];

    for (final root in current.roots) {
      if (DomainInboundEndpoints.isEndpoint(root)) {
        rootEntries.add(_RouteEntry.fromNode(root));
      } else {
        final list = grouped.putIfAbsent(root.name, () => <_RouteEntry>[]);
        for (final child in root.children) {
          if (DomainInboundEndpoints.isEndpoint(child)) {
            list.add(_RouteEntry.fromNode(child));
          }
        }
      }
    }

    // 1. Suppressions demandées
    var removedCount = 0;
    bool matchesRemoval(_RouteEntry entry) {
      final signature = '${entry.method} ${entry.openApiPath}';
      final rawSig = '${entry.method} ${entry.rawPath}';
      return toRemove.contains(entry.existingId) ||
          toRemove.contains(signature) ||
          toRemove.contains(rawSig) ||
          toRemove.contains(entry.openApiPath);
    }

    final beforeRootLen = rootEntries.length;
    rootEntries.removeWhere(matchesRemoval);
    removedCount += beforeRootLen - rootEntries.length;
    for (final list in grouped.values) {
      final before = list.length;
      list.removeWhere(matchesRemoval);
      removedCount += before - list.length;
    }

    // 2. Ajout ou mise à jour par correspondance (method + openApiPath)
    var addedCount = 0;
    var updatedCount = 0;
    final pendingMetaBySignature = <String, _PatchEndpoint>{};

    for (final item in parsedItems) {
      final targetOpenApi = Yaml2JsonSchemasParser.parseEndpointUrl(
        item.path,
      ).openApiPath;
      final sig = '${item.method} $targetOpenApi';
      pendingMetaBySignature[sig] = item;

      _RouteEntry? found;
      for (final entry in rootEntries) {
        if (entry.method == item.method && entry.openApiPath == targetOpenApi) {
          found = entry;
          break;
        }
      }
      if (found == null) {
        for (final list in grouped.values) {
          for (final entry in list) {
            if (entry.method == item.method &&
                entry.openApiPath == targetOpenApi) {
              found = entry;
              break;
            }
          }
          if (found != null) break;
        }
      }

      if (found != null) {
        found.rawPath = item.path;
        updatedCount++;
      } else {
        final groupName = _sanitizeGroupName(item.group);
        grouped
            .putIfAbsent(groupName, () => <_RouteEntry>[])
            .add(
              _RouteEntry(
                existingId: null,
                method: item.method,
                rawPath: item.path,
              ),
            );
        addedCount++;
      }
    }

    // 3. Sérialise la nouvelle source YAML proprement
    final yamlBuf = StringBuffer();
    for (final entry in rootEntries) {
      yamlBuf.writeln('${entry.method} ${entry.rawPath}:');
    }
    for (final MapEntry(key: groupName, value: routes) in grouped.entries) {
      // Conserve les groupes non vides (ou 'rest' si tout est vide)
      if (routes.isEmpty &&
          (rootEntries.isNotEmpty ||
              grouped.values.any((l) => l.isNotEmpty))) {
        continue;
      }
      if (yamlBuf.isNotEmpty) yamlBuf.writeln();
      yamlBuf.writeln('$groupName:');
      for (final route in routes) {
        yamlBuf.writeln('  ${route.method} ${route.rawPath}:');
      }
    }
    final nextSource = yamlBuf.toString().trim().isEmpty
        ? DomainInboundEndpoints.empty.source
        : yamlBuf.toString();

    var nextDoc = current.patch(nextSource, externalTypes: externalTypes);

    // 4. Applique les métadonnées, Request DSL et Responses DSL par endpoint
    for (final ep in nextDoc.endpoints) {
      final sig =
          '${DomainInboundEndpoints.methodOf(ep)} '
          '${DomainInboundEndpoints.openApiPathOf(ep)}';
      final item = pendingMetaBySignature[sig];
      if (item == null) continue;
      final existing = nextDoc.detailsFor(ep.id);

      final isAsync = DomainInboundEndpoints.isAsyncEndpoint(ep);
      final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(ep);
      var requestSource = item.requestSource ?? existing.requestSource;
      if (!isGraphQl) {
        requestSource = DomainInboundEndpoints.syncRequestSourceWithUrl(
          requestSource,
          DomainInboundEndpoints.pathOf(ep),
          isAsync: isAsync,
        );
      }
      final responsesSource = item.responsesSource ?? existing.responsesSource;

      final mergedReqMeta = <String, EndpointPropertyMeta>{
        ...existing.requestPropertyMeta,
        ...item.requestPropertyMeta,
      };
      final mergedResMeta = <String, EndpointPropertyMeta>{
        ...existing.responsePropertyMeta,
        ...item.responsePropertyMeta,
      };
      final resolvedUseCaseIds = item.hasLinkedUseCases
          ? EndpointUseCaseLinksResolver.resolveUseCaseIds(
              item.linkedUseCaseRefs,
              domain: domain,
              keepUnresolved: domain == null,
            )
          : existing.linkedUseCaseIds;
      final resolvedBusinessRuleIds = item.hasLinkedBusinessRules
          ? EndpointUseCaseLinksResolver.resolveBusinessRuleIds(
              item.linkedBusinessRuleRefs,
              domain: domain,
              catalog: catalog,
              activeProject: activeProject,
              keepUnresolved: domain == null,
            )
          : existing.linkedBusinessRuleIds;
      final resolvedSagaIds = item.hasLinkedSagas
          ? EndpointUseCaseLinksResolver.resolveSagaIds(
              item.linkedSagaRefs,
              domain: domain,
              keepUnresolved: domain == null,
            )
          : existing.linkedSagaIds;

      final nextDetail = existing.copyWith(
        title: item.title ?? existing.title,
        operationId: item.operationId ?? existing.operationId,
        description: item.description ?? existing.description,
        security: item.security ?? existing.security,
        tags: item.tags ?? existing.tags,
        version: item.version ?? existing.version,
        deprecated: item.deprecated ?? existing.deprecated,
        asyncProtocol: isAsync
            ? (item.asyncProtocol ??
                  (existing.asyncProtocol.isEmpty
                      ? 'kafka'
                      : existing.asyncProtocol))
            : existing.asyncProtocol,
        messageName: item.messageName ?? existing.messageName,
        contentType: item.contentType ?? existing.contentType,
        correlationId: item.correlationId ?? existing.correlationId,
        graphqlEndpoint: isGraphQl
            ? (item.graphqlEndpoint ?? existing.effectiveGraphQlEndpoint)
            : existing.graphqlEndpoint,
        requestSource: requestSource,
        responsesSource: responsesSource,
        requestPropertyMeta: mergedReqMeta,
        responsePropertyMeta: mergedResMeta,
        linkedUseCaseIds: resolvedUseCaseIds,
        linkedBusinessRuleIds: resolvedBusinessRuleIds,
        linkedSagaIds: resolvedSagaIds,
      );
      nextDoc = nextDoc.withDetails(ep.id, nextDetail);
    }

    final summaryParts = <String>[
      if (addedCount > 0) '+$addedCount route(s)',
      if (updatedCount > 0) '$updatedCount mise(s) à jour',
      if (removedCount > 0) '-$removedCount supprimée(s)',
    ];
    return (
      document: nextDoc,
      summary: summaryParts.isEmpty
          ? 'Endpoints mis à jour'
          : 'Endpoints API (${summaryParts.join(', ')})',
    );
  }

  static String _sanitizeGroupName(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty || !RegExp(r'^[A-Za-z_]').hasMatch(cleaned)) {
      return 'rest';
    }
    if (Yaml2JsonSchemasParser.primitives.contains(cleaned) ||
        Yaml2JsonSchemasParser.compositions.contains(cleaned) ||
        const {'object', 'union', 'enum', 'when', 'endpoint'}.contains(
          cleaned,
        )) {
      return '${cleaned}_api';
    }
    return cleaned;
  }
}

class _RouteEntry {
  _RouteEntry({
    required this.existingId,
    required this.method,
    required this.rawPath,
  });

  factory _RouteEntry.fromNode(JsonNode node) => _RouteEntry(
    existingId: node.id,
    method: DomainInboundEndpoints.methodOf(node),
    rawPath: DomainInboundEndpoints.pathOf(node),
  );

  final String? existingId;
  final String method;
  String rawPath;

  String get openApiPath =>
      Yaml2JsonSchemasParser.parseEndpointUrl(rawPath).openApiPath;
}

class _PatchEndpoint {
  const _PatchEndpoint({
    required this.group,
    required this.method,
    required this.path,
    this.title,
    this.operationId,
    this.description,
    this.security,
    this.tags,
    this.version,
    this.deprecated,
    this.asyncProtocol,
    this.messageName,
    this.contentType,
    this.correlationId,
    this.graphqlEndpoint,
    this.requestSource,
    this.responsesSource,
    this.requestPropertyMeta = const {},
    this.responsePropertyMeta = const {},
    this.hasLinkedUseCases = false,
    this.linkedUseCaseRefs = const <String>[],
    this.hasLinkedBusinessRules = false,
    this.linkedBusinessRuleRefs = const <String>[],
    this.hasLinkedSagas = false,
    this.linkedSagaRefs = const <String>[],
  });

  final String group;
  final String method;
  final String path;
  final String? title;
  final String? operationId;
  final String? description;
  final String? security;
  final List<String>? tags;
  final String? version;
  final bool? deprecated;
  final String? asyncProtocol;
  final String? messageName;
  final String? contentType;
  final String? correlationId;
  final String? graphqlEndpoint;
  final String? requestSource;
  final String? responsesSource;
  final Map<String, EndpointPropertyMeta> requestPropertyMeta;
  final Map<String, EndpointPropertyMeta> responsePropertyMeta;
  final bool hasLinkedUseCases;
  final List<String> linkedUseCaseRefs;
  final bool hasLinkedBusinessRules;
  final List<String> linkedBusinessRuleRefs;
  final bool hasLinkedSagas;
  final List<String> linkedSagaRefs;

  factory _PatchEndpoint.fromJson(
    Map<String, Object?> raw, {
    required Set<String> externalTypes,
  }) {
    final method = '${raw['method'] ?? ''}'.trim().toUpperCase();
    if (!DomainInboundEndpoints.allMethods.contains(method)) {
      throw FormatException(
        'Méthode / opération invalide dans specPatch.endpoints : « $method ».',
      );
    }
    final isAsync = DomainInboundEndpoints.asyncMethods.contains(method);
    final isGraphQl = DomainInboundEndpoints.graphqlMethods.contains(method);
    var path = '${raw['path'] ?? ''}'.trim();
    if (path.isEmpty) {
      throw const FormatException(
        'Chaque endpoint du patch doit définir un "path" non vide.',
      );
    }
    if (isGraphQl) {
      if (path.startsWith('/')) {
        path = path.substring(1);
      }
      if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(path)) {
        throw FormatException(
          'Nom d’opération GraphQL invalide dans specPatch.endpoints : « $path ».',
        );
      }
    } else if (!isAsync && !path.startsWith('/')) {
      path = '/$path';
    }
    if (path.contains(RegExp(r'\s'))) {
      throw FormatException(
        'Le chemin / canal d’endpoint ne doit contenir aucun espace : « $path ».',
      );
    }

    final reqSource = _normalizeMultilineYaml(raw['requestSource']);
    if (reqSource != null && reqSource.trim().isNotEmpty) {
      Yaml2JsonSchemasParser(externalTypes: externalTypes).parse(reqSource);
    }
    final resSource = _normalizeMultilineYaml(raw['responsesSource']);
    if (resSource != null && resSource.trim().isNotEmpty) {
      Yaml2JsonSchemasParser(externalTypes: externalTypes).parse(resSource);
    }

    final rawVersion = (raw['version'] as String?)?.trim();
    final validVersion =
        rawVersion != null && ContractDetails.versionPattern.hasMatch(rawVersion)
        ? rawVersion
        : null;

    final rawSecurity = raw['security'] is String
        ? (raw['security']! as String).trim()
        : null;
    final validSecurity =
        rawSecurity != null &&
            DomainInboundEndpoints.securitySchemes.contains(rawSecurity)
        ? rawSecurity
        : null;

    final rawAsyncProto = (raw['asyncProtocol'] as String?)?.trim().toLowerCase();
    final validAsyncProto =
        rawAsyncProto != null &&
            DomainInboundEndpoints.asyncProtocols.contains(rawAsyncProto)
        ? rawAsyncProto
        : null;

    final rawTags = raw['tags'];
    final tags = rawTags is List
        ? [
            for (final item in rawTags)
              if ('$item'.trim().isNotEmpty) '$item'.trim(),
          ]
        : null;
    final hasLinkedUseCases =
        raw.containsKey('linkedUseCaseIds') ||
        raw.containsKey('linkedUseCaseCodes');
    final linkedUseCaseRefs = <String>[
      ..._parseStringRefList(raw['linkedUseCaseIds']),
      ..._parseStringRefList(raw['linkedUseCaseCodes']),
    ];
    final hasLinkedBusinessRules =
        raw.containsKey('linkedBusinessRuleIds') ||
        raw.containsKey('linkedBusinessRuleCodes');
    final linkedBusinessRuleRefs = <String>[
      ..._parseStringRefList(raw['linkedBusinessRuleIds']),
      ..._parseStringRefList(raw['linkedBusinessRuleCodes']),
    ];
    final hasLinkedSagas =
        raw.containsKey('linkedSagaIds') || raw.containsKey('linkedSagaCodes');
    final linkedSagaRefs = <String>[
      ..._parseStringRefList(raw['linkedSagaIds']),
      ..._parseStringRefList(raw['linkedSagaCodes']),
    ];

    return _PatchEndpoint(
      group: '${raw['group'] ?? (isAsync ? 'events' : (isGraphQl ? 'graphql' : 'rest'))}'.trim(),
      method: method,
      path: path,
      title: raw['title'] is String ? (raw['title']! as String).trim() : null,
      operationId: raw['operationId'] is String
          ? (raw['operationId']! as String).trim()
          : null,
      description: raw['description'] is String
          ? (raw['description']! as String)
          : null,
      security: validSecurity,
      tags: tags,
      version: validVersion,
      deprecated: raw['deprecated'] is bool ? raw['deprecated']! as bool : null,
      asyncProtocol: validAsyncProto,
      messageName: raw['messageName'] is String
          ? (raw['messageName']! as String).trim()
          : null,
      contentType: raw['contentType'] is String
          ? (raw['contentType']! as String).trim()
          : null,
      correlationId: raw['correlationId'] is String
          ? (raw['correlationId']! as String).trim()
          : null,
      graphqlEndpoint: raw['graphqlEndpoint'] is String
          ? (raw['graphqlEndpoint']! as String).trim()
          : null,
      requestSource: reqSource,
      responsesSource: resSource,
      requestPropertyMeta: _parseMetaMap(raw['requestPropertyMeta']),
      responsePropertyMeta: _parseMetaMap(raw['responsePropertyMeta']),
      hasLinkedUseCases: hasLinkedUseCases,
      linkedUseCaseRefs: linkedUseCaseRefs,
      hasLinkedBusinessRules: hasLinkedBusinessRules,
      linkedBusinessRuleRefs: linkedBusinessRuleRefs,
      hasLinkedSagas: hasLinkedSagas,
      linkedSagaRefs: linkedSagaRefs,
    );
  }

  static List<String> _parseStringRefList(Object? raw) {
    if (raw is! List) return const <String>[];
    return <String>[
      for (final item in raw)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }

  static String? _normalizeMultilineYaml(Object? raw) {
    if (raw == null) return null;
    if (raw is String) {
      final normalized = raw.replaceAll('\r\n', '\n');
      return normalized.endsWith('\n') ? normalized : '$normalized\n';
    }
    throw FormatException(
      'requestSource / responsesSource doit être une chaîne YAML (reçu: ${jsonEncode(raw)}).',
    );
  }

  static Map<String, EndpointPropertyMeta> _parseMetaMap(Object? raw) {
    if (raw is! Map) return const {};
    final map = <String, EndpointPropertyMeta>{};
    for (final entry in raw.entries) {
      final key = '${entry.key}'.trim();
      if (key.isEmpty || entry.value is! Map) continue;
      final meta = EndpointPropertyMeta.fromJson(entry.value);
      if (!meta.isEmpty) map[key] = meta;
    }
    return map;
  }
}
