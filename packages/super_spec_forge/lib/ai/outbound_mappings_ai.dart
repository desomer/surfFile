/// Agent IA spécialisé pour la conception du « Mapping sortant » (appels d'API
/// externes REST OpenAPI 3.0.3, publications AsyncAPI 3.0.0 `PUBLISH`/`SEND`,
/// Anti-Corruption Layer Modèle ↔ API, traduction des erreurs et résilience)
/// ([OutboundMappingsAiAgent]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../models/usecase_orchestration_spec.dart';
import '../services/endpoint_usecase_links_resolver.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Orchestre les instructions système, la construction du contexte (Systèmes &
/// Services, Modèles/VO, Ports sortants & Événements émis des Use Cases) et
/// l'application des patches JSON pour le « Mapping sortant ».
abstract final class OutboundMappingsAiAgent {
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

  /// Instruction système de l'Architecte Outbound & Anti-Corruption Layer.
  static const String systemInstruction = '''
Tu es un Architecte d’Intégration & Anti-Corruption Layer (ACL) expert en Architecture Hexagonale (Driven Ports & Adapters), OpenAPI 3.0.3 (clients HTTP sortants), GraphQL (clients Query/Mutation/Subscription sortants) et AsyncAPI 3.0.0 (publications d’événements sortants).
À partir :
- des **Applications externes & Applicatifs** recensés dans « Applicatifs » (`externalApp`, `openSourceTool`, autres microservices),
- des **Modèles, Contrats & Value Objects** du domaine applicatif en cours,
- des **Ports sortants (`outboundPorts`) et Événements émis (`emittedEvents`)** de « Cas d’usage & orchestration »,
- ou d'un extrait **cURL / JSON / OpenAPI / GraphQL SDL tiers** fourni par l'utilisateur,
tu conçois les **appels d'API externes (REST / GraphQL) et publications sortantes** ainsi que le **mapping complet entre les Modèles du domaine et l'API externe** (`DomainOutboundMappings`).

RÈGLES D’ARCHITECTURE OBLIGATOIRES :
1. **Périmètre EXCLUSIVEMENT sortant** :
   - Appels HTTP/REST sortants : `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS`.
   - Appels GraphQL sortants : `QUERY`, `MUTATION`, `SUBSCRIPTION` (où `path` est le nom de l'opération GraphQL en camelCase sans `/`, ex. `companyById`, et `graphqlEndpoint` porte le chemin HTTP/WS, défaut `/graphql`).
   - Publications événementielles AsyncAPI 3.0.0 sortantes : UNIQUEMENT `PUBLISH` ou `SEND` (n'utilise JAMAIS `SUBSCRIBE` ni `RECEIVE`, qui relèvent des Points d’entrée entrants).
2. **Rattachement Hexagonal & Système externe** :
   - Rattache chaque appel à un `group` explicite (ex. `stripe`, `github_graphql`, `sap`, `pricing-events`) et, lorsqu'un applicatif existe dans « Applicatifs », renseigne `targetService` (son `id`, `serviceCode` ou `name`).
   - Renseigne systématiquement `outboundPortName` (ex. `PaymentGatewayPort`), `outboundPortMethod` (ex. `createPaymentIntent`), `requestDomainModel` (nom ou id du modèle/DTO source côté domaine) et `responseDomainModel` (nom ou id du modèle/DTO produit côté domaine).
   - Lie explicitement chaque appel aux Use Cases qui l’utilisent via `linkedUseCaseCodes` (codes `UC-xxx`) et aux Sagas dont il constitue une étape ou une compensation via `linkedSagaCodes` (codes `SAGA-xxx` existants). Une clé fournie remplace la liste complète, une clé absente conserve les liens existants.
3. **Contrats externes en YAML DSL (`yaml2jsonSchemas`)** :
   - Sans espace dans `path` (ex. `/v1/payment_intents/{intentId:string}?expand:string`, opération GraphQL `companyById`, ou canal `pricing.{region:string}.updated`).
   - REST : `requestSource` contient `path:`, `query:`, `header:`, `cookie:`, `body:` ; `responsesSource` contient les codes statut (`200:`, `201:`, `400:`, `402:`, `404:`, `429:`, `500:`).
   - GraphQL (`QUERY`/`MUTATION`/`SUBSCRIPTION`) : `requestSource` contient `headers:`, `arguments:` ; `responsesSource` contient `data:`, `errors:`. Le DSL supporte aussi le scalaire `id` (GraphQL `ID`), les unions `A | B` en sortie (émises en `union` SDL), la signature inline optionnelle `QUERY nom(arg:id!): Retour`, ainsi que `interface`/`input`/`type ... implements ...`.
   - AsyncAPI (`PUBLISH`/`SEND`) : `requestSource` contient `parameters:`, `headers:`, `payload:` ; `responsesSource` contient `ack:`, `dlq:`.
   - N'utilise dans le DSL que des types primitifs reconnus (`string`, `int`, `integer`, `number`, `float`, `double`, `decimal`, `bool`, `boolean`, `id`, `uuid`, `email`, `url`, `uri`, `date`, `datetime`, `time`, `json`, `any`, `enum(...)`) ou un type présent dans `TYPES EXTERNES DISPONIBLES`.
4. **Mapping Anti-Corruption Layer (Modèle ↔ API externe)** :
   - `requestMappings` (Aller : Domaine → API externe) : relie chaque champ externe requis (`body.amount_cents`, `arguments.input.name`, `headers.Authorization`, `path.id`, `query.currency`…) à `sourcePath` (`totalAmount`, `id`, constante ou clé secrète) avec `sourceKind` (`domainField`, `constant`, `envSecret`, `context`) et `transformKind` (`direct`, `rename`, `formula`, `enumMap`, `dateFormat`).
   - `responseMappings` (Retour : Réponse API externe → Domaine) : relie les champs de la réponse externe (`200.id`, `data.company.id`, `data.status`…) aux attributs du modèle du domaine (`externalRef`, `status`…).
   - `errorMappings` : traduit les statuts HTTP / codes d’erreur tiers ou GraphQL (`402`, `404`, `429`, `503`, `UNAUTHENTICATED`, `NOT_FOUND`, `TIMEOUT`) en erreurs métier typées du domaine (`PaymentDeclinedError`, `RemoteResourceNotFound`, `GatewayUnavailableError`) en précisant `retryable` et `fallbackStrategy`.
5. **Résilience & Auth cliente** :
   - Renseigne `resilience` (`authScheme`, `authHeaderOrParam`, `secretConfigKey` en UPPER_SNAKE_CASE, `timeoutMs`, `maxRetries`, `backoffStrategy`, `circuitBreakerEnabled`, `failureThreshold`, `idempotencyKeySource`).
   - Pour une écriture (`POST`, `PUT`, `PATCH`, `DELETE`, `MUTATION`), laisse `maxRetries` à 0 sauf si le système externe garantit l’idempotence et que `idempotencyKeySource` est renseigné : après un timeout, l’appel a peut-être déjà été exécuté.

Réponds EXCLUSIVEMENT en français pour les explications métier (`message`, `askUser`, `title`, `description`, `notes`) et utilise des identifiants techniques propres pour les chemins, opérations GraphQL, ports, modèles et erreurs.
Renvoie UNIQUEMENT un objet JSON valide (aucun Markdown hors JSON) avec `"message"` EN PREMIER :
{
  "message": "Synthèse claire en français des appels externes et des mappings Modèle ↔ API proposés",
  "askUser": null,
  "specPatch": { ... }
}
Si tu poses des questions via `"askUser"`, fournis toujours `"default"` et `"allowOther": true` sur chaque question à choix (`"single"`, `"multi"`, `"boolean"`).
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR « MAPPING SORTANT » :
{
  "calls": [
    {
      "group": "stripe",
      "method": "GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|QUERY|MUTATION|SUBSCRIPTION|PUBLISH|SEND",
      "path": "/v1/payment_intents",
      "graphqlEndpoint": "/graphql (uniquement si QUERY/MUTATION/SUBSCRIPTION)",
      "title": "Créer une intention de paiement Stripe",
      "operationId": "createStripePaymentIntent",
      "description": "Implémente PaymentGatewayPort.createIntent via l’API Stripe...",
      "targetService": "id, serviceCode ou nom d’un applicatif de Applicatifs",
      "outboundPortName": "PaymentGatewayPort",
      "outboundPortMethod": "createIntent",
      "requestDomainModel": "Order",
      "responseDomainModel": "Payment",
      "linkedUseCaseCodes": ["UC-001"],
      "linkedSagaCodes": ["SAGA-001"],
      "linkedBusinessRuleCodes": ["RG-001"],
      "asyncProtocol": "kafka|amqp|mqtt|sqs|sns (uniquement si PUBLISH/SEND)",
      "messageName": "PriceUpdatedEvent (uniquement si PUBLISH/SEND)",
      "contentType": "application/json",
      "requestSource": "path:\\nquery:\\nheader:\\n  Idempotency-Key: string!\\ncookie:\\nbody:\\n  amount_cents: int!\\n  currency: string!\\n  customer_email: email?\\n",
      "responsesSource": "200:\\n  id: string!\\n  status: enum(requires_payment_method, succeeded, canceled)!\\n402:\\n  code: string!\\n  message: string!\\n",
      "requestMappings": [
        {
          "sourceKind": "domainField|constant|envSecret|context",
          "sourcePath": "totalAmount",
          "targetPath": "body.amount_cents",
          "transformKind": "direct|rename|formula|enumMap|dateFormat",
          "transformExpression": "(totalAmount * 100).round()",
          "enumMappings": {},
          "notes": "Conversion EUR décimal vers centimes entiers Stripe"
        },
        {
          "sourceKind": "domainField",
          "sourcePath": "id",
          "targetPath": "header.Idempotency-Key",
          "transformKind": "rename"
        }
      ],
      "responseMappings": [
        {
          "sourcePath": "200.id",
          "targetPath": "externalRef",
          "transformKind": "rename"
        },
        {
          "sourcePath": "200.status",
          "targetPath": "status",
          "transformKind": "enumMap",
          "enumMappings": { "succeeded": "paid", "canceled": "failed" }
        }
      ],
      "errorMappings": [
        {
          "externalStatusOrCode": "402",
          "domainErrorName": "PaymentDeclinedError",
          "retryable": false,
          "fallbackStrategy": "Remonter refus immédiat à l’utilisateur",
          "description": "Carte refusée ou fonds insuffisants"
        },
        {
          "externalStatusOrCode": "429",
          "domainErrorName": "PaymentGatewayRateLimitedError",
          "retryable": true,
          "fallbackStrategy": "Backoff exponentiel + Retry-After"
        }
      ],
      "resilience": {
        "authScheme": "bearerAuth|apiKey|oauth2ClientCredentials|basicAuth|mtls|hmacSignature|none",
        "authHeaderOrParam": "Authorization",
        "secretConfigKey": "STRIPE_SECRET_KEY",
        "timeoutMs": 5000,
        "maxRetries": 2,
        "backoffStrategy": "exponentialWithJitter",
        "circuitBreakerEnabled": true,
        "failureThreshold": 5,
        "idempotencyKeySource": "Order.id"
      }
    }
  ],
  "removeCalls": ["POST /ancien/appel"]
}
''';

  /// Construit le prompt complet d'un tour IA pour le Mapping sortant.
  static String buildTurnPrompt({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required BusinessObjectModelPreferences modelPreferences,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? focusedCallId,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
    int maxHistoryEntries = 10,
  }) {
    final outboundDoc = domain.outboundMappings ?? DomainOutboundMappings.empty;
    final contracts = domain.contracts ?? DomainContracts.empty;
    final orchestration =
        domain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
    final resolvedVos = catalog.resolvedValueObjectsForDomain(domain.id);
    final domainServices = catalog.microservices
        .where((s) => s.domainId == domain.id)
        .toList();
    final otherExternalServices = catalog.microservices
        .where((s) => s.domainId != domain.id && s.kind.isOffTheShelf)
        .toList();
    final domainConfigs = catalog.configurationEntries
        .where((c) => c.domainId == domain.id)
        .map((c) => '${c.configKey} (${c.entryType.name})')
        .toSet()
        .toList();
    final focusedCall = outboundDoc.callById(focusedCallId);

    final externalTypes = <String>{};
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        externalTypes.add(DomainContracts.technicalNameOf(entry));
      }
    }
    for (final vo in resolvedVos) {
      externalTypes.add(vo.spec.technicalName);
    }

    final buf = StringBuffer()
      ..writeln(
        'CONTEXTE : MAPPING SORTANT & ANTI-CORRUPTION LAYER (ACL) '
        'POUR LE DOMAINE APPLICATIF « ${domain.name} » (${domain.domainCode})',
      )
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

    // 1. Applicatifs externes
    buf.writeln('\n=== APPLICATIFS EXTERNES & SERVICES DISPONIBLES ===');
    if (domainServices.isEmpty && otherExternalServices.isEmpty) {
      buf.writeln('(Aucun applicatif recensé dans « Applicatifs ».)');
    } else {
      for (final svc in [...domainServices, ...otherExternalServices]) {
        buf.writeln(
          '- id="${svc.id}" code="${svc.serviceCode}" nom="${svc.name}" '
          '[${svc.kind.shortLabel}${svc.vendor.isNotEmpty ? ' · ${svc.vendor}' : ''}]'
          '${svc.description.isEmpty ? '' : ' : ${svc.description}'}',
        );
      }
    }
    if (domainConfigs.isNotEmpty) {
      buf.writeln(
        'CLÉS CONFIG / SECRETS DU DOMAINE APPLICATIF : ${domainConfigs.join(', ')}',
      );
    }

    // 2. Ports sortants & événements émis des Use Cases / Sagas
    buf.writeln(
      '\n=== PORTS SORTANTS & ÉVÉNEMENTS ÉMIS (CAS D’USAGE & ORCHESTRATION) ===',
    );
    if (orchestration.isEmpty) {
      buf.writeln('(Aucun Use Case ni Saga défini pour ce domaine applicatif.)');
    } else {
      for (final uc in orchestration.useCases) {
        final nonRepoPorts = uc.outboundPorts
            .where((p) => !p.toLowerCase().contains('repository'))
            .toList();
        if (nonRepoPorts.isEmpty && uc.emittedEvents.isEmpty) continue;
        buf.writeln(
          '- [${uc.code}] ${uc.name} (${uc.cqrsType.name}) — ${uc.title}'
          '${uc.targetAggregate.isNotEmpty ? ' [Agrégat: ${uc.targetAggregate}]' : ''}',
        );
        if (nonRepoPorts.isNotEmpty) {
          buf.writeln('  Ports sortants : ${nonRepoPorts.join(', ')}');
        }
        if (uc.emittedEvents.isNotEmpty) {
          buf.writeln('  Événements émis (PUBLISH/SEND) : ${uc.emittedEvents.join(', ')}');
        }
        if (uc.possibleErrors.isNotEmpty) {
          buf.writeln('  Erreurs métier connues : ${uc.possibleErrors.join(', ')}');
        }
      }
      for (final saga in orchestration.sagas) {
        buf.writeln(
          '- [Saga ${saga.code}] ${saga.name} — ${saga.title} '
          '| Étapes : ${saga.compensationMatrix.map((s) => s.nominalAction).join(' -> ')}',
        );
      }
    }

    // 3. Modèles, Contrats & Value Objects du domaine (sources/cibles du mapping)
    final sortedExternal = externalTypes.toList()..sort();
    buf.writeln(
      '\n=== MODÈLES, CONTRATS & TYPES EXTERNES DU DOMAINE (${sortedExternal.length}) ===',
    );
    if (sortedExternal.isEmpty) {
      buf.writeln('(Aucun modèle défini : utilise uniquement les types primitifs dans le DSL.)');
    } else {
      buf.writeln('TYPES EXTERNES DISPONIBLES : ${sortedExternal.join(', ')}');
      for (final group in contracts.groups) {
        for (final entry in group.children.take(30)) {
          final obj = contracts.objectFor(entry);
          final leaves = DomainOutboundMappings.collectDomainObjectLeafFields(obj);
          final fieldsSummary = leaves
              .take(15)
              .map((f) => '${f.path}:${f.type}${f.required ? '!' : ''}')
              .join(', ');
          buf.writeln(
            '- Modèle id="${entry.id}" nom="${DomainContracts.technicalNameOf(entry)}" (${entry.type})'
            '${fieldsSummary.isEmpty ? '' : ' { $fieldsSummary }'}',
          );
        }
      }
    }

    // 4. État actuel des mappings sortants
    buf.writeln('\n=== ÉTAT ACTUEL DU MAPPING SORTANT ===');
    if (outboundDoc.calls.isEmpty) {
      buf.writeln('(Aucun appel sortant défini pour le moment.)');
    } else {
      buf.writeln('DSL actuel :\n${outboundDoc.source.trim()}');
      for (final call in outboundDoc.calls) {
        final d = outboundDoc.detailsFor(call.id);
        buf.writeln(
          '- [${call.parent?.name ?? 'root'}] ${DomainOutboundMappings.methodOf(call)} '
          '${DomainOutboundMappings.openApiPathOf(call)} '
          '| Port: ${d.portSignature.isEmpty ? '-' : d.portSignature} '
          '| Mappings: ${d.requestMappings.length} aller, ${d.responseMappings.length} retour, ${d.errorMappings.length} erreur(s)',
        );
      }
    }

    if (focusedCall != null) {
      final fd = outboundDoc.detailsFor(focusedCall.id);
      buf
        ..writeln(
          '\n=== FOCUS ACTUEL (FICHE OUVERTE) : '
          '${DomainOutboundMappings.methodOf(focusedCall)} '
          '${DomainOutboundMappings.openApiPathOf(focusedCall)} ===',
        )
        ..writeln('Port sortant : ${fd.portSignature}')
        ..writeln('Request externe DSL :\n${fd.requestSource.trim()}')
        ..writeln('Responses externe DSL :\n${fd.responsesSource.trim()}');
    }

    if (activeProject != null) {
      buf.writeln(
        '\nPROJET SPEC ACTIF : « ${activeProject.name} » '
        '(${activeProject.businessObjects.length} objets métiers Spec, '
        '${activeProject.businessRules.length} règles métier).',
      );
    }
    if (companyGlossary != null && companyGlossary.terms.isNotEmpty) {
      buf.writeln(
        'GLOSSAIRE (extrait) : '
        '${companyGlossary.terms.take(10).map((t) => t.term).join(', ')}',
      );
    }
    if (adrCatalog != null && adrCatalog.records.isNotEmpty) {
      final adrs = adrCatalog.records
          .where((r) => r.domainId == null || r.domainId == domain.id)
          .take(6)
          .map((r) => '${r.code}: ${r.title}')
          .toList();
      if (adrs.isNotEmpty) buf.writeln('ADR : ${adrs.join(' | ')}');
    }

    final recentHistory = history.length > maxHistoryEntries
        ? history.sublist(history.length - maxHistoryEntries)
        : history;
    if (recentHistory.isNotEmpty) {
      buf.writeln('\n=== HISTORIQUE DE LA CONVERSATION ===');
      for (final msg in recentHistory) {
        buf.writeln('${msg.isUser ? 'UTILISATEUR' : 'ASSISTANT'} : ${msg.text}');
      }
    }

    buf
      ..writeln('\n=== DEMANDE UTILISATEUR ===')
      ..writeln(
        userInput.trim().isEmpty
            ? 'Pose des questions pertinentes pour préciser les appels externes et le mapping Modèle ↔ API.'
            : userInput.trim(),
      );

    return buf.toString();
  }

  /// Applique un `"specPatch"` IA dans [current] en résolvant les systèmes cibles
  /// et les modèles du domaine.
  static ({DomainOutboundMappings document, String summary}) applyPatch(
    DomainOutboundMappings current,
    Map<String, Object?> patch, {
    FunctionalDomain? domain,
    DomainCatalog? catalog,
    SpecForgeProject? activeProject,
    Set<String> externalTypes = const <String>{},
  }) {
    final rawCalls = patch['calls'] ?? patch['endpoints'];
    final rawRemovals = patch['removeCalls'] ?? patch['removeEndpoints'];

    final toRemove = <String>{};
    if (rawRemovals is List) {
      for (final item in rawRemovals) {
        final text = '$item'.trim();
        if (text.isNotEmpty) toRemove.add(text);
      }
    }

    final parsedItems = <_PatchOutboundCall>[];
    if (rawCalls is List) {
      for (final raw in rawCalls) {
        if (raw is! Map) {
          throw const FormatException(
            'Chaque entrée de "calls" doit être un objet JSON.',
          );
        }
        parsedItems.add(
          _PatchOutboundCall.fromJson(
            Map<String, Object?>.from(raw),
            externalTypes: externalTypes,
          ),
        );
      }
    }

    if (parsedItems.isEmpty && toRemove.isEmpty) {
      return (document: current, summary: '');
    }

    final grouped = <String, List<_CallEntry>>{};
    final rootEntries = <_CallEntry>[];

    for (final root in current.roots) {
      if (DomainOutboundMappings.isCall(root)) {
        rootEntries.add(_CallEntry.fromNode(root));
      } else {
        final list = grouped.putIfAbsent(root.name, () => <_CallEntry>[]);
        for (final child in root.children) {
          if (DomainOutboundMappings.isCall(child)) {
            list.add(_CallEntry.fromNode(child));
          }
        }
      }
    }

    var removedCount = 0;
    bool matchesRemoval(_CallEntry entry) {
      final sig = '${entry.method} ${entry.openApiPath}';
      final rawSig = '${entry.method} ${entry.rawPath}';
      return toRemove.contains(entry.existingId) ||
          toRemove.contains(sig) ||
          toRemove.contains(rawSig) ||
          toRemove.contains(entry.openApiPath);
    }

    final beforeRoot = rootEntries.length;
    rootEntries.removeWhere(matchesRemoval);
    removedCount += beforeRoot - rootEntries.length;
    for (final list in grouped.values) {
      final before = list.length;
      list.removeWhere(matchesRemoval);
      removedCount += before - list.length;
    }

    var addedCount = 0;
    var updatedCount = 0;
    var mappedRulesCount = 0;
    final pendingBySignature = <String, _PatchOutboundCall>{};

    for (final item in parsedItems) {
      final targetOpenApi = Yaml2JsonSchemasParser.parseEndpointUrl(
        item.path,
      ).openApiPath;
      final sig = '${item.method} $targetOpenApi';
      pendingBySignature[sig] = item;
      mappedRulesCount +=
          item.requestMappings.length +
          item.responseMappings.length +
          item.errorMappings.length;

      _CallEntry? found;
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
            .putIfAbsent(groupName, () => <_CallEntry>[])
            .add(
              _CallEntry(
                existingId: null,
                method: item.method,
                rawPath: item.path,
              ),
            );
        addedCount++;
      }
    }

    final yamlBuf = StringBuffer();
    for (final entry in rootEntries) {
      yamlBuf.writeln('${entry.method} ${entry.rawPath}:');
    }
    for (final MapEntry(key: groupName, value: calls) in grouped.entries) {
      if (calls.isEmpty &&
          (rootEntries.isNotEmpty ||
              grouped.values.any((l) => l.isNotEmpty))) {
        continue;
      }
      if (yamlBuf.isNotEmpty) yamlBuf.writeln();
      yamlBuf.writeln('$groupName:');
      for (final call in calls) {
        yamlBuf.writeln('  ${call.method} ${call.rawPath}:');
      }
    }
    final nextSource = yamlBuf.toString().trim().isEmpty
        ? DomainOutboundMappings.empty.source
        : yamlBuf.toString();

    var nextDoc = current.patch(nextSource, externalTypes: externalTypes);

    for (final call in nextDoc.calls) {
      final sig =
          '${DomainOutboundMappings.methodOf(call)} '
          '${DomainOutboundMappings.openApiPathOf(call)}';
      final item = pendingBySignature[sig];
      if (item == null) continue;
      final existing = nextDoc.detailsFor(call.id);
      final isAsync = DomainOutboundMappings.isAsyncCall(call);
      final isGraphQl = DomainOutboundMappings.isGraphQlCall(call);

      var reqSource = item.requestSource ?? existing.requestSource;
      if (!isGraphQl) {
        reqSource = DomainInboundEndpoints.syncRequestSourceWithUrl(
          reqSource,
          DomainOutboundMappings.pathOf(call),
          isAsync: isAsync,
        );
      }

      final resolvedServiceId =
          _resolveServiceId(item.targetService, domain, catalog) ??
          existing.targetServiceId;
      final resolvedReqModelId =
          _resolveDomainEntryId(item.requestDomainModel, domain, catalog) ??
          existing.requestDomainEntryId;
      final resolvedResModelId =
          _resolveDomainEntryId(item.responseDomainModel, domain, catalog) ??
          existing.responseDomainEntryId;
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
        tags: item.tags ?? existing.tags,
        version: item.version ?? existing.version,
        deprecated: item.deprecated ?? existing.deprecated,
        targetServiceId: resolvedServiceId,
        outboundPortName: item.outboundPortName ?? existing.outboundPortName,
        outboundPortMethod:
            item.outboundPortMethod ?? existing.outboundPortMethod,
        requestDomainEntryId: resolvedReqModelId,
        responseDomainEntryId: resolvedResModelId,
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
        requestSource: reqSource,
        responsesSource: item.responsesSource ?? existing.responsesSource,
        requestMappings: item.hasRequestMappings
            ? item.requestMappings
            : existing.requestMappings,
        responseMappings: item.hasResponseMappings
            ? item.responseMappings
            : existing.responseMappings,
        errorMappings: item.hasErrorMappings
            ? item.errorMappings
            : existing.errorMappings,
        resilience: item.resilience ?? existing.resilience,
        linkedUseCaseIds: resolvedUseCaseIds,
        linkedBusinessRuleIds: resolvedBusinessRuleIds,
        linkedSagaIds: resolvedSagaIds,
      );
      nextDoc = nextDoc.withDetails(call.id, nextDetail);
    }

    final parts = <String>[
      if (addedCount > 0) '+$addedCount appel(s)',
      if (updatedCount > 0) '$updatedCount mis à jour',
      if (removedCount > 0) '-$removedCount supprimé(s)',
      if (mappedRulesCount > 0) '$mappedRulesCount règle(s) ACL',
    ];
    return (
      document: nextDoc,
      summary: parts.isEmpty
          ? 'Mappings sortants mis à jour'
          : 'Mapping sortant (${parts.join(', ')})',
    );
  }

  static String? _resolveServiceId(
    String? ref,
    FunctionalDomain? domain,
    DomainCatalog? catalog,
  ) {
    final needle = ref?.trim().toLowerCase();
    if (needle == null || needle.isEmpty || catalog == null) return null;
    for (final svc in catalog.microservices) {
      if (domain != null &&
          svc.domainId != domain.id &&
          !svc.kind.isOffTheShelf) {
        continue;
      }
      if (svc.id.toLowerCase() == needle ||
          svc.serviceCode.toLowerCase() == needle ||
          svc.name.toLowerCase() == needle) {
        return svc.id;
      }
    }
    final compactNeedle = needle.replaceAll(RegExp(r'[^a-z0-9]+'), '');
    final expandedNeedles = <String>{
      compactNeedle,
      if (compactNeedle.startsWith('gcp') && compactNeedle.length > 3)
        'google${compactNeedle.substring(3)}',
      if (compactNeedle.startsWith('google') && compactNeedle.length > 6)
        'gcp${compactNeedle.substring(6)}',
      if (compactNeedle == 'gcs' || compactNeedle == 'gcpstorage')
        'googlecloudstorage',
    };
    for (final svc in catalog.microservices) {
      if (domain != null &&
          svc.domainId != domain.id &&
          !svc.kind.isOffTheShelf) {
        continue;
      }
      final svcKeys = <String>{
        svc.id.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ''),
        svc.serviceCode.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ''),
        svc.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ''),
      };
      if (expandedNeedles.any(svcKeys.contains)) {
        return svc.id;
      }
    }
    return null;
  }

  static String? _resolveDomainEntryId(
    String? ref,
    FunctionalDomain? domain,
    DomainCatalog? catalog,
  ) {
    final needle = ref?.trim().toLowerCase();
    if (needle == null || needle.isEmpty || domain == null) return null;
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          if (entry.id.toLowerCase() == needle ||
              entry.name.toLowerCase() == needle ||
              DomainContracts.technicalNameOf(entry).toLowerCase() == needle) {
            return entry.id;
          }
        }
      }
    }
    if (catalog != null) {
      final rawVoNeedle = needle.startsWith('vo:')
          ? needle.substring(3)
          : needle;
      for (final resolved in catalog.resolvedValueObjectsForDomain(domain.id)) {
        if (resolved.spec.id.toLowerCase() == rawVoNeedle ||
            resolved.spec.technicalName.toLowerCase() == rawVoNeedle) {
          return 'vo:${resolved.spec.id}';
        }
      }
    }
    return null;
  }

  static String _sanitizeGroupName(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty || !RegExp(r'^[A-Za-z_]').hasMatch(cleaned)) {
      return 'external';
    }
    if (Yaml2JsonSchemasParser.primitives.contains(cleaned) ||
        Yaml2JsonSchemasParser.compositions.contains(cleaned) ||
        const {'object', 'union', 'enum', 'when', 'endpoint'}.contains(
          cleaned,
        )) {
      return '${cleaned}_ext';
    }
    return cleaned;
  }
}

class _CallEntry {
  _CallEntry({
    required this.existingId,
    required this.method,
    required this.rawPath,
  });

  factory _CallEntry.fromNode(JsonNode node) => _CallEntry(
    existingId: node.id,
    method: DomainOutboundMappings.methodOf(node),
    rawPath: DomainOutboundMappings.pathOf(node),
  );

  final String? existingId;
  final String method;
  String rawPath;

  String get openApiPath =>
      Yaml2JsonSchemasParser.parseEndpointUrl(rawPath).openApiPath;
}

class _PatchOutboundCall {
  const _PatchOutboundCall({
    required this.group,
    required this.method,
    required this.path,
    this.title,
    this.operationId,
    this.description,
    this.tags,
    this.version,
    this.deprecated,
    this.targetService,
    this.outboundPortName,
    this.outboundPortMethod,
    this.requestDomainModel,
    this.responseDomainModel,
    this.asyncProtocol,
    this.messageName,
    this.contentType,
    this.correlationId,
    this.graphqlEndpoint,
    this.requestSource,
    this.responsesSource,
    this.hasRequestMappings = false,
    this.requestMappings = const [],
    this.hasResponseMappings = false,
    this.responseMappings = const [],
    this.hasErrorMappings = false,
    this.errorMappings = const [],
    this.resilience,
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
  final List<String>? tags;
  final String? version;
  final bool? deprecated;
  final String? targetService;
  final String? outboundPortName;
  final String? outboundPortMethod;
  final String? requestDomainModel;
  final String? responseDomainModel;
  final String? asyncProtocol;
  final String? messageName;
  final String? contentType;
  final String? correlationId;
  final String? graphqlEndpoint;
  final String? requestSource;
  final String? responsesSource;
  final bool hasRequestMappings;
  final List<OutboundFieldMappingRule> requestMappings;
  final bool hasResponseMappings;
  final List<OutboundFieldMappingRule> responseMappings;
  final bool hasErrorMappings;
  final List<OutboundErrorMappingRule> errorMappings;
  final OutboundResiliencePolicy? resilience;
  final bool hasLinkedUseCases;
  final List<String> linkedUseCaseRefs;
  final bool hasLinkedBusinessRules;
  final List<String> linkedBusinessRuleRefs;
  final bool hasLinkedSagas;
  final List<String> linkedSagaRefs;

  factory _PatchOutboundCall.fromJson(
    Map<String, Object?> raw, {
    required Set<String> externalTypes,
  }) {
    final method = '${raw['method'] ?? ''}'.trim().toUpperCase();
    if (!DomainOutboundMappings.allMethods.contains(method)) {
      throw FormatException(
        'Méthode / opération invalide dans specPatch.calls : « $method » '
        '(seuls GET/POST/PUT/PATCH/DELETE/HEAD/OPTIONS, QUERY/MUTATION/SUBSCRIPTION '
        'et PUBLISH/SEND sont autorisés).',
      );
    }
    final isAsync = DomainOutboundMappings.asyncMethods.contains(method);
    final isGraphQl = DomainOutboundMappings.graphqlMethods.contains(method);
    var path = '${raw['path'] ?? ''}'.trim();
    if (path.isEmpty) {
      throw const FormatException(
        'Chaque appel sortant du patch doit définir un "path" non vide.',
      );
    }
    if (isGraphQl) {
      if (path.startsWith('/')) {
        path = path.substring(1);
      }
      if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(path)) {
        throw FormatException(
          'Nom d’opération GraphQL invalide dans specPatch.calls : « $path ».',
        );
      }
    } else if (!isAsync && !path.startsWith('/')) {
      path = '/$path';
    }
    if (path.contains(RegExp(r'\s'))) {
      throw FormatException(
        'Le chemin / canal sortant ne doit contenir aucun espace : « $path ».',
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

    final rawReqMap = raw['requestMappings'];
    final rawResMap = raw['responseMappings'];
    final rawErrMap = raw['errorMappings'];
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

    return _PatchOutboundCall(
      group: '${raw['group'] ?? (isAsync ? 'events' : (isGraphQl ? 'graphql' : 'external'))}'.trim(),
      method: method,
      path: path,
      title: raw['title'] is String ? (raw['title']! as String).trim() : null,
      operationId: raw['operationId'] is String
          ? (raw['operationId']! as String).trim()
          : null,
      description: raw['description'] is String
          ? (raw['description']! as String)
          : null,
      tags: tags,
      version: validVersion,
      deprecated: raw['deprecated'] is bool ? raw['deprecated']! as bool : null,
      targetService: raw['targetService'] is String
          ? (raw['targetService']! as String).trim()
          : null,
      outboundPortName: raw['outboundPortName'] is String
          ? (raw['outboundPortName']! as String).trim()
          : null,
      outboundPortMethod: raw['outboundPortMethod'] is String
          ? (raw['outboundPortMethod']! as String).trim()
          : null,
      requestDomainModel: raw['requestDomainModel'] is String
          ? (raw['requestDomainModel']! as String).trim()
          : null,
      responseDomainModel: raw['responseDomainModel'] is String
          ? (raw['responseDomainModel']! as String).trim()
          : null,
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
      hasRequestMappings: rawReqMap is List,
      requestMappings: rawReqMap is List
          ? [
              for (final item in rawReqMap)
                if (item is Map)
                  OutboundFieldMappingRule.fromJson({
                    'id': item['id'] ?? 'fmap_${shortid.generate()}',
                    ...item,
                  }),
            ]
          : const [],
      hasResponseMappings: rawResMap is List,
      responseMappings: rawResMap is List
          ? [
              for (final item in rawResMap)
                if (item is Map)
                  OutboundFieldMappingRule.fromJson({
                    'id': item['id'] ?? 'fmap_${shortid.generate()}',
                    ...item,
                  }),
            ]
          : const [],
      hasErrorMappings: rawErrMap is List,
      errorMappings: rawErrMap is List
          ? [
              for (final item in rawErrMap)
                if (item is Map)
                  OutboundErrorMappingRule.fromJson({
                    'id': item['id'] ?? 'emap_${shortid.generate()}',
                    ...item,
                  }),
            ]
          : const [],
      resilience: raw['resilience'] is Map
          ? OutboundResiliencePolicy.fromJson(<String, Object?>{
              if (DomainOutboundMappings.isWriteMethod(method)) 'maxRetries': 0,
              ...Map<String, Object?>.from(raw['resilience'] as Map),
            })
          : null,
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
}
