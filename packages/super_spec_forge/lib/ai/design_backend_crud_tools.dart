/// Outils MCP / IA de CRUD direct (création, mise à jour, suppression) sur
/// les 5 volets Backend Design (`ValueObjectSpec`, `DomainContracts` +
/// `HexagonalDomainLayerSpec`, `UseCaseOrchestrationSpec`,
/// `DomainInboundEndpoints`, `DomainOutboundMappings`) et sur les règles de
/// gestion Spec (`BusinessRuleSpec`), avec synchronisation disque automatique
/// vers les dossiers mémorisés `reverse-design-backend/` et `reverse-spec/`
/// ([DesignBackendCrudToolExecutor]).
library;

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/glossary_governance.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/value_object_spec.dart';
import '../services/qa_test_report_importer.dart';
import '../services/reverse_design_backend_exporter.dart';
import '../services/reverse_import_history_store.dart';
import '../services/reverse_spec_disk_sync_service.dart';
import 'domain_contracts_ai.dart';
import 'domain_layer_ai.dart';
import 'domain_model_ai.dart';
import 'inbound_endpoints_ai.dart';
import 'outbound_mappings_ai.dart';
import 'usecase_orchestration_ai.dart';
import 'value_objects_ai.dart';
import '../models/qa/tdd_suite_spec.dart';

/// Enregistre les outils MCP / IA de CRUD direct sur le Design Backend et les
/// règles de gestion Spec.
abstract final class DesignBackendCrudToolExecutor {
  /// Ensemble des outils CRUD directs Design Backend (protégés par
  /// `allowReverseAutomationTools` ou `allowMutatingTools`).
  static const Set<String> backendCrudToolNames = <String>{
    'upsert_design_value_object',
    'delete_design_value_object',
    'upsert_design_contract_model',
    'upsert_design_use_case_or_saga',
    'upsert_design_inbound_endpoint',
    'upsert_design_outbound_mapping',
  };

  /// Outils d'écriture sur la Spec : règles de gestion (`RG-xxx`) et état des
  /// tests TDD.
  static const Set<String> specRuleCrudToolNames = <String>{
    'upsert_spec_business_rule',
    'update_qa_test_presence',
    'import_qa_test_report',
  };

  /// Ensemble complet des outils CRUD gérés par ce module.
  static const Set<String> allToolNames = <String>{
    ...backendCrudToolNames,
    ...specRuleCrudToolNames,
  };

  /// Lignes de documentation injectées dans le guide d'outils.
  static const List<(String, String)> guideEntries = <(String, String)>[
    (
      'upsert_design_value_object',
      'crée ou met à jour un Value Object (`shared` ou `domain`) dans le catalogue Design et synchronise automatiquement les dossiers `reverse-design-backend/` mémorisés.',
    ),
    (
      'delete_design_value_object',
      'supprime un Value Object (`shared` ou `domain`) par id ou technicalName et synchronise automatiquement les dossiers `reverse-design-backend/` mémorisés.',
    ),
    (
      'upsert_design_contract_model',
      'crée, met à jour ou supprime un contrat (`model`, `part`, `component`, `dto`, `message`), ses attributs, sa couche Domain Hexagonale et ses règles Design, avec sync disque.',
    ),
    (
      'upsert_design_use_case_or_saga',
      'crée, met à jour ou supprime un Use Case CQRS, une Saga distribuée ou une fiche de cartographie Bounded Context, avec sync disque.',
    ),
    (
      'upsert_design_inbound_endpoint',
      'crée, met à jour ou supprime un point d’entrée entrant REST / GraphQL / AsyncAPI (et ses schémas YAML DSL) dans `DomainInboundEndpoints`, avec sync disque.',
    ),
    (
      'upsert_design_outbound_mapping',
      'crée, met à jour ou supprime un appel sortant REST / GraphQL / AsyncAPI, ses règles ACL et sa politique de résilience dans `DomainOutboundMappings`, avec sync disque.',
    ),
    (
      'upsert_spec_business_rule',
      'crée, met à jour ou supprime une règle de gestion `RG-xxx` dans la feature active (ou ciblée) du projet Spec actif et synchronise les dossiers `reverse-spec/` mémorisés.',
    ),
    (
      'update_qa_test_presence',
      'déclare des cas TDD `TC-xxx` écrits dans le code (`existing` + emplacement du test) ou de nouveau à écrire (`missing`). À n’utiliser que si l’outil de test ne produit pas de rapport JUnit.',
    ),
    (
      'import_qa_test_report',
      'lit un rapport JUnit (`junit.xml`) et reporte réussite, échec et date sur les cas TDD et scénarios BDD de tout le projet. À appeler après chaque lancement des tests.',
    ),
  ];

  /// Déclarations JSON Schema MCP / IA des outils CRUD.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'upsert_design_value_object',
      description:
          'Crée ou met à jour un Value Object dans le Shared Kernel ("shared") ou un domaine Design ("domain"), et synchronise automatiquement les dossiers reverse-design-backend/ mémorisés si syncSavedDirectory vaut true.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'scope': <String, Object?>{
            'type': 'string',
            'description': 'Portée : "shared" ou "domain" (défaut "domain").',
          },
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine cible lorsque scope="domain".',
          },
          'valueObject': <String, Object?>{
            'type': 'object',
            'description':
                'Spécification JSON du Value Object (technicalName, name, kind: scalar|composite, primitiveType, schemaConstraints, normalizationRules, fields, examples, constraints...).',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement les dossiers reverse-design-backend/ mémorisés (true par défaut).',
          },
        },
        'required': <String>['valueObject'],
      },
    ),
    VibeToolDeclaration(
      name: 'delete_design_value_object',
      description:
          'Supprime un Value Object (par id ou technicalName) du Shared Kernel ou d’un domaine Design, et synchronise automatiquement les dossiers reverse-design-backend/ mémorisés.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'scope': <String, Object?>{
            'type': 'string',
            'description': 'Portée : "shared" ou "domain" (défaut "domain").',
          },
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine cible lorsque scope="domain".',
          },
          'idOrTechnicalName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou technicalName du Value Object à supprimer.',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement les dossiers reverse-design-backend/ mémorisés (true par défaut).',
          },
        },
        'required': <String>['idOrTechnicalName'],
      },
    ),
    VibeToolDeclaration(
      name: 'upsert_design_contract_model',
      description:
          'Crée, met à jour ou supprime (operation="upsert"|"delete") un modèle/contrat dans DomainContracts (models, components, dto, message), avec ses attributs, sa couche Domain Hexagonale et ses règles de gestion Design. Synchronise automatiquement reverse-design-backend/ si mémorisé.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine cible (domaine actif si omis).',
          },
          'operation': <String, Object?>{
            'type': 'string',
            'description': '"upsert" (défaut) ou "delete".',
          },
          'name': <String, Object?>{
            'type': 'string',
            'description': 'Nom technique DSL du contrat (ex. Order, CreateOrderDto).',
          },
          'previousName': <String, Object?>{
            'type': 'string',
            'description': 'Ancien nom technique en cas de renommage.',
          },
          'group': <String, Object?>{
            'type': 'string',
            'description': 'Rubrique : "models", "components", "dto" ou "message".',
          },
          'type': <String, Object?>{
            'type': 'string',
            'description': 'Type DSL : model, part, component, createxdto, updatexdto, xresponsedto, xlistitemdto, xquerydto, eventxpayloaddto, eventxenvelopedto, flatfile.',
          },
          'title': <String, Object?>{
            'type': 'string',
            'description': 'Libellé métier du contrat.',
          },
          'version': <String, Object?>{
            'type': 'string',
            'description': 'Version sémantique x.y.z.',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Service backend propriétaire ("global" pour partagé sur tout le domaine).',
          },
          'description': <String, Object?>{
            'type': 'string',
            'description': 'Description fonctionnelle du modèle.',
          },
          'attributes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'object'},
            'description': 'Attributs BusinessAttribute à créer/remplacer par id ou name.',
          },
          'removeAttributes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Noms d’attributs racine à supprimer.',
          },
          'domainLayer': <String, Object?>{
            'type': 'object',
            'description': 'Patch Couche Domain Hexagonale (invariants, stateChanges, queries, policyServices, factories, domainEvents, persistencePolicy).',
          },
          'businessRules': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'object'},
            'description': 'Règles de gestion Design (code, title, category, trigger, condition, effect...).',
          },
          'removeBusinessRules': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Codes RG-xxx ou IDs de règles Design à retirer du contrat.',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement le dossier reverse-design-backend/ mémorisé (true par défaut).',
          },
        },
        'required': <String>['name'],
      },
    ),
    VibeToolDeclaration(
      name: 'upsert_design_use_case_or_saga',
      description:
          'Crée, met à jour ou supprime (operation="upsert"|"delete") un Use Case CQRS, une Saga distribuée ou une entrée de cartographie Bounded Context dans UseCaseOrchestrationSpec, avec sync disque automatique.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine cible (domaine actif si omis).',
          },
          'operation': <String, Object?>{
            'type': 'string',
            'description': '"upsert" (défaut) ou "delete".',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Type ciblé : "useCase" (défaut), "saga", ou "cartography".',
          },
          'payload': <String, Object?>{
            'type': 'object',
            'description': 'Objet JSON du Use Case, de la Saga ou de la cartographie (pour operation="upsert"). Si l’élément existe déjà (même id, code ou nom), seuls les champs fournis changent ; une liste fournie remplace la liste entière. `usedObjects` (`[{"object": "NomTechnique", "access": ["input|output|read|write"]}]`) relie un Use Case aux objets qu’il manipule.',
          },
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (UC-xxx / SAGA-xxx) ou nom à supprimer (pour operation="delete").',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement le dossier reverse-design-backend/ mémorisé (true par défaut).',
          },
        },
        'required': <String>['kind'],
      },
    ),
    VibeToolDeclaration(
      name: 'upsert_design_inbound_endpoint',
      description:
          'Crée, met à jour ou supprime (operation="upsert"|"delete") un endpoint entrant REST, GraphQL ou AsyncAPI dans DomainInboundEndpoints, avec validation YAML DSL et sync disque automatique.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine cible (domaine actif si omis).',
          },
          'operation': <String, Object?>{
            'type': 'string',
            'description': '"upsert" (défaut) ou "delete".',
          },
          'endpoint': <String, Object?>{
            'type': 'object',
            'description': 'Objet endpoint (group, method, path, title, operationId, security, requestSource, responsesSource, linkedUseCaseCodes, linkedSagaCodes...).',
          },
          'signatureOrId': <String, Object?>{
            'type': 'string',
            'description': 'Signature "METHOD /path" ou ID d’endpoint à supprimer (pour operation="delete").',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement le dossier reverse-design-backend/ mémorisé (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'upsert_design_outbound_mapping',
      description:
          'Crée, met à jour ou supprime (operation="upsert"|"delete") un appel sortant REST, GraphQL ou AsyncAPI (port sortant, contrat externe DSL, règles ACL, résilience) dans DomainOutboundMappings, avec sync disque automatique.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine cible (domaine actif si omis).',
          },
          'operation': <String, Object?>{
            'type': 'string',
            'description': '"upsert" (défaut) ou "delete".',
          },
          'call': <String, Object?>{
            'type': 'object',
            'description': 'Objet appel sortant (group, method, path, targetService, outboundPortName, outboundPortMethod, requestSource, responsesSource, requestMappings, responseMappings, errorMappings, resilience, linkedUseCaseCodes, linkedSagaCodes...).',
          },
          'signatureOrId': <String, Object?>{
            'type': 'string',
            'description': 'Signature "METHOD /path" ou ID d’appel à supprimer (pour operation="delete").',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement le dossier reverse-design-backend/ mémorisé (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'upsert_spec_business_rule',
      description:
          'Crée, met à jour ou supprime (operation="upsert"|"delete") une règle de gestion RG-xxx dans la feature active (ou featureIdOrCode) du projet Spec actif, et synchronise automatiquement les dossiers reverse-spec/ mémorisés si syncSavedDirectory vaut true.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'operation': <String, Object?>{
            'type': 'string',
            'description': '"upsert" (défaut) ou "delete".',
          },
          'featureIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code (FEAT-01) ou nom de la feature cible (feature active si omis).',
          },
          'rule': <String, Object?>{
            'type': 'object',
            'description': 'Règle de gestion (id, code, title, category, priority, description, trigger, condition, effect, errorMessage, targetObjectIds, targetAttributes, examples...).',
          },
          'codeOrId': <String, Object?>{
            'type': 'string',
            'description': 'Code RG-xxx ou id de la règle à supprimer (pour operation="delete").',
          },
          'syncSavedDirectory': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise automatiquement le dossier reverse-spec/ mémorisé (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'update_qa_test_presence',
      description:
          'Déclare l’état de cas TDD (TC-xxx) après les avoir écrits et lancés dans le code : "existing" avec l’emplacement du test, ou "missing" si le test est à écrire. Ne change rien d’autre ; si un cas est introuvable ou ambigu, aucun n’est modifié. Lister les cas avec get_qa_overview (presence="missing").',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'featureIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Feature du projet (id, code FEAT-xxx ou nom) ; feature active si omis.',
          },
          'tests': <String, Object?>{
            'type': 'array',
            'description': 'Cas à mettre à jour.',
            'items': <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'caseIdOrCode': <String, Object?>{
                  'type': 'string',
                  'description': 'Identifiant ou code (TC-001) du cas.',
                },
                'suiteIdOrCode': <String, Object?>{
                  'type': 'string',
                  'description': 'Suite (TDD-001) du cas, nécessaire si le code TC existe dans plusieurs suites.',
                },
                'presence': <String, Object?>{
                  'type': 'string',
                  'description': '"existing" (défaut) ou "missing".',
                },
                'testRef': <String, Object?>{
                  'type': 'string',
                  'description': 'Emplacement du test : "chemin/fichier.spec.ts (nom du test)". Obligatoire pour "existing".',
                },
              },
              'required': <String>['caseIdOrCode'],
            },
          },
        },
        'required': <String>['tests'],
      },
    ),
    VibeToolDeclaration(
      name: 'import_qa_test_report',
      description:
          'Lit un rapport de tests JUnit XML et reporte le résultat (réussi, en échec, ignoré), la date et le message d’échec sur les cas TDD et scénarios BDD du projet actif, toutes features confondues. Un test est relié par une étiquette dans son nom : [FEAT-01/TDD-001/TC-001] ou [FEAT-01/SCN-001] ; à défaut, par le testRef du cas. Un cas dont le test a été lancé passe à "existing". Un résultat plus ancien que celui déjà connu n’est pas repris.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'reportPath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du rapport .xml (ex. C:/depot/junit.xml).',
          },
        },
        'required': <String>['reportPath'],
      },
    ),
  ];

  /// Enregistre les exécuteurs CRUD dans [handlers].
  static void register(
    Map<String, VibeToolHandler> handlers, {
    required SpecForgeProject? Function() readProject,
    Future<void> Function(SpecForgeProject updated)? onUpdateProject,
    required DomainCatalog Function() readDomainCatalog,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    String? Function()? readActiveDesignDomainId,
    GlossaryGovernanceCatalog Function()? readGlossaryGovernance,
    ReverseImportHistory Function()? readReverseImportHistory,
  }) {
    Future<List<String>> autoSyncBackendDirectories({
      required DomainCatalog catalog,
      required FunctionalDomain? domain,
      required bool shouldSync,
    }) async {
      if (!shouldSync) return const <String>[];
      final history =
          readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
      final candidates = <SavedReverseImportEntry>[
        if (domain != null)
          ...history
              .entriesForDomain(domain.id)
              .where((e) => e.kind == ReverseImportKind.reverseDesignBackend)
        else
          ...history.entriesForKind(ReverseImportKind.reverseDesignBackend),
      ];
      final synced = <String>[];
      final seenDirs = <String>{};
      for (final entry in candidates) {
        if (!entry.existsOnDisk) continue;
        final dir = entry.effectiveDirectoryPath;
        if (!seenDirs.add(dir)) continue;
        final targetDom = domain ?? _resolveDomain(catalog, entry.domainId ?? '');
        if (targetDom == null) continue;
        await ReverseDesignBackendExporter.writeToDirectory(
          directoryPath: dir,
          catalog: catalog,
          domain: targetDom,
          serviceIdFilter: entry.serviceId,
          referenceSpecProject: readProject(),
        );
        synced.add(dir);
      }
      return synced;
    }

    List<String> linkedBackendDirs(String? domainId) {
      final history =
          readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
      final list = domainId != null
          ? history.entriesForDomain(domainId)
          : history.entriesForKind(ReverseImportKind.reverseDesignBackend);
      return [
        for (final e in list)
          if (e.kind == ReverseImportKind.reverseDesignBackend)
            e.effectiveDirectoryPath,
      ];
    }

    handlers['upsert_design_value_object'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final rawVo = call.arguments['valueObject'];
      if (rawVo is! Map) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "valueObject" (objet JSON) obligatoire.',
        );
      }
      final catalog = readDomainCatalog();
      final scope = ValueObjectScope.fromJson(
        _str(call.arguments['scope']).isEmpty
            ? 'domain'
            : _str(call.arguments['scope']),
      );
      final domain = scope == ValueObjectScope.domain
          ? _resolveTargetDomain(
              catalog,
              _str(call.arguments['domainIdOrCode']),
              readActiveDesignDomainId?.call(),
            )
          : null;
      if (scope == ValueObjectScope.domain && domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Domaine Design cible introuvable ou non sélectionné.',
        );
      }

      try {
        final patchRes = ValueObjectsAiAgent.applyPatch(
          catalog,
          scope: scope,
          domainId: domain?.id,
          patch: <String, Object?>{
            'upsertValueObjects': <Object?>[rawVo],
          },
        );
        await onUpdateDomainCatalog(patchRes.catalog);
        final updatedDomain = domain == null
            ? null
            : patchRes.catalog.domains
                  .where((d) => d.id == domain.id)
                  .firstOrNull;
        final synced = await autoSyncBackendDirectories(
          catalog: patchRes.catalog,
          domain: updatedDomain,
          shouldSync: call.arguments['syncSavedDirectory'] != false,
        );
        final linked = linkedBackendDirs(domain?.id);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'summary': patchRes.summary.isEmpty
                ? 'Value Object inchangé.'
                : patchRes.summary,
            'scope': scope.name,
            if (domain != null) 'domainId': domain.id,
            'targetJsonFile': 'value-objects.json',
            'linkedImportDirectories': linked,
            'syncedDirectories': synced,
            'syncHint': synced.isNotEmpty
                ? 'Synchronisé automatiquement dans ${synced.join(', ')} (value-objects.json).'
                : (linked.isEmpty
                      ? 'Aucun dossier reverse-design-backend/ mémorisé pour ce domaine.'
                      : 'Synchronisation automatique désactivée ; mettez à jour value-objects.json dans ${linked.join(', ')}.'),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Upsert Value Object échoué : $error',
        );
      }
    };

    handlers['delete_design_value_object'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Suppression bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final ref = _str(call.arguments['idOrTechnicalName']);
      if (ref.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "idOrTechnicalName" obligatoire.',
        );
      }
      final catalog = readDomainCatalog();
      final scope = ValueObjectScope.fromJson(
        _str(call.arguments['scope']).isEmpty
            ? 'domain'
            : _str(call.arguments['scope']),
      );
      final domain = scope == ValueObjectScope.domain
          ? _resolveTargetDomain(
              catalog,
              _str(call.arguments['domainIdOrCode']),
              readActiveDesignDomainId?.call(),
            )
          : null;
      if (scope == ValueObjectScope.domain && domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Domaine Design cible introuvable ou non sélectionné.',
        );
      }
      try {
        final patchRes = ValueObjectsAiAgent.applyPatch(
          catalog,
          scope: scope,
          domainId: domain?.id,
          patch: <String, Object?>{
            'removeValueObjects': <String>[ref],
          },
        );
        await onUpdateDomainCatalog(patchRes.catalog);
        final updatedDomain = domain == null
            ? null
            : patchRes.catalog.domains
                  .where((d) => d.id == domain.id)
                  .firstOrNull;
        final synced = await autoSyncBackendDirectories(
          catalog: patchRes.catalog,
          domain: updatedDomain,
          shouldSync: call.arguments['syncSavedDirectory'] != false,
        );
        final linked = linkedBackendDirs(domain?.id);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'removedCount': patchRes.removedCount,
            'summary': patchRes.summary,
            'targetJsonFile': 'value-objects.json',
            'linkedImportDirectories': linked,
            'syncedDirectories': synced,
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Suppression Value Object échouée : $error',
        );
      }
    };

    handlers['upsert_design_contract_model'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final catalog = readDomainCatalog();
      final domain = _resolveTargetDomain(
        catalog,
        _str(call.arguments['domainIdOrCode']),
        readActiveDesignDomainId?.call(),
      );
      if (domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Domaine Design cible introuvable ou non sélectionné.',
        );
      }
      final name = _str(call.arguments['name']);
      if (name.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "name" obligatoire.',
        );
      }
      final operation = _str(call.arguments['operation']).toLowerCase();
      final currentContracts = domain.contracts ?? DomainContracts.empty;
      final backendServices = catalog.backendServicesForDomain(domain.id);

      try {
        var nextContracts = currentContracts;
        final summaries = <String>[];

        if (operation == 'delete') {
          final delRes = DomainContractsAiAgent.applyPatch(
            currentContracts,
            patch: <String, Object?>{
              'removeContracts': <String>[name],
            },
            backendServices: backendServices,
            glossaryGovernance: readGlossaryGovernance?.call(),
            domainId: domain.id,
            domainName: domain.name,
          );
          nextContracts = delRes.document;
          if (delRes.removedContracts == 0) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Contrat introuvable pour suppression : "$name".',
            );
          }
          summaries.add(delRes.summary);
        } else {
          // 1. Créer ou mettre à jour l'entrée catalogue
          final contractItem = <String, Object?>{
            'name': name,
            if (_str(call.arguments['previousName']).isNotEmpty)
              'previousName': _str(call.arguments['previousName']),
            if (_str(call.arguments['group']).isNotEmpty)
              'group': _str(call.arguments['group']),
            if (_str(call.arguments['type']).isNotEmpty)
              'type': _str(call.arguments['type']),
            if (call.arguments.containsKey('title'))
              'title': _str(call.arguments['title']),
            if (_str(call.arguments['version']).isNotEmpty)
              'version': _str(call.arguments['version']),
            if (call.arguments.containsKey('serviceIdOrCode'))
              'service': _str(call.arguments['serviceIdOrCode']),
          };
          final contractRes = DomainContractsAiAgent.applyPatch(
            nextContracts,
            patch: <String, Object?>{
              'contracts': <Object?>[contractItem],
            },
            backendServices: backendServices,
            glossaryGovernance: readGlossaryGovernance?.call(),
            domainId: domain.id,
            domainName: domain.name,
          );
          nextContracts = contractRes.document;
          if (contractRes.summary.isNotEmpty) summaries.add(contractRes.summary);

          final entry = _findContractEntry(nextContracts, name);
          if (entry == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Entrée "$name" introuvable après mise à jour.',
            );
          }

          // 2. Mettre à jour description / attributs si fournis
          final hasModelUpdates =
              call.arguments.containsKey('description') ||
              call.arguments.containsKey('attributes') ||
              call.arguments.containsKey('removeAttributes');
          if (hasModelUpdates) {
            final resolvedVos = catalog.resolvedValueObjectsForDomain(domain.id);
            final modelRes = DomainModelAiAgent.applyPatch(
              nextContracts.objectFor(entry),
              <String, Object?>{
                if (call.arguments.containsKey('description'))
                  'description': _str(call.arguments['description']),
                if (call.arguments['attributes'] is List)
                  'attributes': call.arguments['attributes'],
                if (call.arguments['removeAttributes'] is List)
                  'removeAttributes': call.arguments['removeAttributes'],
              },
              referenceTargets: nextContracts.referenceTargetsOf(entry),
              valueObjects: [for (final r in resolvedVos) r.spec],
            );
            nextContracts = nextContracts.withModel(
              entry.id,
              object: modelRes.object,
            );
            if (modelRes.summary.isNotEmpty) summaries.add(modelRes.summary);
          }

          // 3. Mettre à jour les règles de gestion Design si fournies
          if (call.arguments['businessRules'] is List ||
              call.arguments['removeBusinessRules'] is List) {
            final updatedRules = _mergeDesignBusinessRules(
              existing: nextContracts.businessRulesFor(entry),
              targetObjectName: DomainContracts.technicalNameOf(entry),
              rawUpserts: call.arguments['businessRules'],
              rawRemovals: call.arguments['removeBusinessRules'],
            );
            nextContracts = nextContracts.withBusinessRules(
              entry.id,
              updatedRules,
            );
            summaries.add('${updatedRules.length} RG Design');
          }

          // 4. Mettre à jour la couche Domain Hexagonale si fournie
          if (call.arguments['domainLayer'] is Map) {
            if (!HexagonalDomainLayerSpec.isEligibleType(entry.type)) {
              return VibeToolResult.error(
                callId: call.id,
                name: call.name,
                message:
                    'La couche Domain Hexagonale ne s’applique qu’aux types model/part (reçu ${entry.type}).',
              );
            }
            final layerPatch = Map<String, Object?>.from(
              (call.arguments['domainLayer'] as Map).map(
                (k, v) => MapEntry(k.toString(), v),
              ),
            );
            final layerRes = DomainLayerAiAgent.applyPatch(
              nextContracts.domainLayerFor(entry),
              layerPatch,
              modelObject: nextContracts.objectFor(entry),
            );
            nextContracts = nextContracts.withDomainLayer(
              entry.id,
              layer: layerRes.layer,
            );
            if (layerRes.summary.isNotEmpty) summaries.add(layerRes.summary);
          }
        }

        final nextCatalog = catalog.copyWith(
          domains: [
            for (final d in catalog.domains)
              if (d.id == domain.id) d.copyWith(contracts: nextContracts) else d,
          ],
          updatedAt: DateTime.now().toUtc(),
        );
        await onUpdateDomainCatalog(nextCatalog);
        final updatedDomain =
            nextCatalog.domains.where((d) => d.id == domain.id).first;
        final synced = await autoSyncBackendDirectories(
          catalog: nextCatalog,
          domain: updatedDomain,
          shouldSync: call.arguments['syncSavedDirectory'] != false,
        );
        final linked = linkedBackendDirs(domain.id);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'domainId': domain.id,
            'operation': operation == 'delete' ? 'delete' : 'upsert',
            'name': name,
            'summary': summaries.join(' · '),
            'targetJsonFile': 'models-contracts.json',
            'linkedImportDirectories': linked,
            'syncedDirectories': synced,
            'syncHint': synced.isNotEmpty
                ? 'Synchronisé automatiquement dans ${synced.join(', ')} (models-contracts.json).'
                : (linked.isEmpty
                      ? 'Aucun dossier reverse-design-backend/ mémorisé pour ce domaine.'
                      : 'Mettez à jour models-contracts.json dans ${linked.join(', ')}.'),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'CRUD Contrat/Modèle échoué : $error',
        );
      }
    };

    handlers['upsert_design_use_case_or_saga'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final catalog = readDomainCatalog();
      final domain = _resolveTargetDomain(
        catalog,
        _str(call.arguments['domainIdOrCode']),
        readActiveDesignDomainId?.call(),
      );
      if (domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Domaine Design cible introuvable ou non sélectionné.',
        );
      }
      final kind = _str(call.arguments['kind']).toLowerCase();
      final operation = _str(call.arguments['operation']).toLowerCase();
      final current =
          domain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;

      final patch = <String, Object?>{};
      if (operation == 'delete') {
        final ref = _str(call.arguments['idOrCode']);
        if (ref.isEmpty) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Paramètre "idOrCode" obligatoire pour operation="delete".',
          );
        }
        if (kind == 'saga') {
          patch['removeSagas'] = <String>[ref];
        } else if (kind == 'cartography') {
          patch['removeCartography'] = <String>[ref];
        } else {
          patch['removeUseCases'] = <String>[ref];
        }
      } else {
        final payload = call.arguments['payload'];
        if (payload is! Map) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Paramètre "payload" (objet JSON) obligatoire pour upsert.',
          );
        }
        if (kind == 'saga') {
          patch['sagas'] = <Object?>[payload];
        } else if (kind == 'cartography') {
          patch['cartography'] = <Object?>[payload];
        } else {
          patch['useCases'] = <Object?>[payload];
        }
      }

      try {
        final res = UseCaseOrchestrationAiAgent.applyPatch(current, patch);
        res.spec.validate();
        final nextCatalog = catalog.copyWith(
          domains: [
            for (final d in catalog.domains)
              if (d.id == domain.id)
                d.copyWith(useCaseOrchestration: res.spec)
              else
                d,
          ],
          updatedAt: DateTime.now().toUtc(),
        );
        await onUpdateDomainCatalog(nextCatalog);
        final updatedDomain =
            nextCatalog.domains.where((d) => d.id == domain.id).first;
        final synced = await autoSyncBackendDirectories(
          catalog: nextCatalog,
          domain: updatedDomain,
          shouldSync: call.arguments['syncSavedDirectory'] != false,
        );
        final linked = linkedBackendDirs(domain.id);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'domainId': domain.id,
            'kind': kind,
            'operation': operation == 'delete' ? 'delete' : 'upsert',
            'summary': res.summary,
            'targetJsonFile': 'usecases-orchestration.json',
            'linkedImportDirectories': linked,
            'syncedDirectories': synced,
            'syncHint': synced.isNotEmpty
                ? 'Synchronisé automatiquement dans ${synced.join(', ')} (usecases-orchestration.json).'
                : (linked.isEmpty
                      ? 'Aucun dossier reverse-design-backend/ mémorisé pour ce domaine.'
                      : 'Mettez à jour usecases-orchestration.json dans ${linked.join(', ')}.'),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'CRUD Use Case / Saga échoué : $error',
        );
      }
    };

    handlers['upsert_design_inbound_endpoint'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final catalog = readDomainCatalog();
      final domain = _resolveTargetDomain(
        catalog,
        _str(call.arguments['domainIdOrCode']),
        readActiveDesignDomainId?.call(),
      );
      if (domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Domaine Design cible introuvable ou non sélectionné.',
        );
      }
      final operation = _str(call.arguments['operation']).toLowerCase();
      final patch = <String, Object?>{};
      if (operation == 'delete') {
        final sig = _str(call.arguments['signatureOrId']);
        if (sig.isEmpty) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Paramètre "signatureOrId" obligatoire pour operation="delete".',
          );
        }
        patch['removeEndpoints'] = <String>[sig];
      } else {
        final ep = call.arguments['endpoint'];
        if (ep is! Map) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Paramètre "endpoint" (objet JSON) obligatoire pour upsert.',
          );
        }
        patch['endpoints'] = <Object?>[ep];
      }

      try {
        final externalTypes = _collectExternalTypes(catalog, domain);
        final res = InboundEndpointsAiAgent.applyPatch(
          domain.inboundEndpoints ?? DomainInboundEndpoints.empty,
          patch,
          domain: domain,
          catalog: catalog,
          activeProject: readProject(),
          externalTypes: externalTypes,
        );
        final nextCatalog = catalog.copyWith(
          domains: [
            for (final d in catalog.domains)
              if (d.id == domain.id)
                d.copyWith(inboundEndpoints: res.document)
              else
                d,
          ],
          updatedAt: DateTime.now().toUtc(),
        );
        await onUpdateDomainCatalog(nextCatalog);
        final updatedDomain =
            nextCatalog.domains.where((d) => d.id == domain.id).first;
        final synced = await autoSyncBackendDirectories(
          catalog: nextCatalog,
          domain: updatedDomain,
          shouldSync: call.arguments['syncSavedDirectory'] != false,
        );
        final linked = linkedBackendDirs(domain.id);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'domainId': domain.id,
            'operation': operation == 'delete' ? 'delete' : 'upsert',
            'summary': res.summary,
            'targetJsonFile': 'inbound-endpoints.json',
            'linkedImportDirectories': linked,
            'syncedDirectories': synced,
            'syncHint': synced.isNotEmpty
                ? 'Synchronisé automatiquement dans ${synced.join(', ')} (inbound-endpoints.json).'
                : (linked.isEmpty
                      ? 'Aucun dossier reverse-design-backend/ mémorisé pour ce domaine.'
                      : 'Mettez à jour inbound-endpoints.json dans ${linked.join(', ')}.'),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'CRUD Endpoint entrant échoué : $error',
        );
      }
    };

    handlers['upsert_design_outbound_mapping'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final catalog = readDomainCatalog();
      final domain = _resolveTargetDomain(
        catalog,
        _str(call.arguments['domainIdOrCode']),
        readActiveDesignDomainId?.call(),
      );
      if (domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Domaine Design cible introuvable ou non sélectionné.',
        );
      }
      final operation = _str(call.arguments['operation']).toLowerCase();
      final patch = <String, Object?>{};
      if (operation == 'delete') {
        final sig = _str(call.arguments['signatureOrId']);
        if (sig.isEmpty) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Paramètre "signatureOrId" obligatoire pour operation="delete".',
          );
        }
        patch['removeCalls'] = <String>[sig];
      } else {
        final rawCall = call.arguments['call'];
        if (rawCall is! Map) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Paramètre "call" (objet JSON) obligatoire pour upsert.',
          );
        }
        patch['calls'] = <Object?>[rawCall];
      }

      try {
        final externalTypes = _collectExternalTypes(catalog, domain);
        final res = OutboundMappingsAiAgent.applyPatch(
          domain.outboundMappings ?? DomainOutboundMappings.empty,
          patch,
          domain: domain,
          catalog: catalog,
          activeProject: readProject(),
          externalTypes: externalTypes,
        );
        final nextCatalog = catalog.copyWith(
          domains: [
            for (final d in catalog.domains)
              if (d.id == domain.id)
                d.copyWith(outboundMappings: res.document)
              else
                d,
          ],
          updatedAt: DateTime.now().toUtc(),
        );
        await onUpdateDomainCatalog(nextCatalog);
        final updatedDomain =
            nextCatalog.domains.where((d) => d.id == domain.id).first;
        final synced = await autoSyncBackendDirectories(
          catalog: nextCatalog,
          domain: updatedDomain,
          shouldSync: call.arguments['syncSavedDirectory'] != false,
        );
        final linked = linkedBackendDirs(domain.id);
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'domainId': domain.id,
            'operation': operation == 'delete' ? 'delete' : 'upsert',
            'summary': res.summary,
            'targetJsonFile': 'outbound-mapping.json',
            'linkedImportDirectories': linked,
            'syncedDirectories': synced,
            'syncHint': synced.isNotEmpty
                ? 'Synchronisé automatiquement dans ${synced.join(', ')} (outbound-mapping.json).'
                : (linked.isEmpty
                      ? 'Aucun dossier reverse-design-backend/ mémorisé pour ce domaine.'
                      : 'Mettez à jour outbound-mapping.json dans ${linked.join(', ')}.'),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'CRUD Mapping sortant échoué : $error',
        );
      }
    };

    handlers['import_qa_test_report'] = (call) async {
      VibeToolResult fail(String message) => VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: message,
      );
      if (onUpdateProject == null) {
        return fail(
          'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final project = readProject();
      if (project == null) return fail('Aucun projet Spec actif.');
      final path = _str(call.arguments['reportPath']);
      if (path.isEmpty) return fail('Paramètre "reportPath" obligatoire.');
      final QaTestReportResult result;
      try {
        result = await QaTestReportImporter.importFile(project, path);
        if (result.updatedCount > 0) await onUpdateProject(result.project);
      } on Object catch (e) {
        return fail(e is FormatException ? e.message : '$e');
      }
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'summary': result.summary,
          'testCount': result.testCount,
          'linkedTestCount': result.linkedTestCount,
          'passed': result.passed,
          'failed': result.failed,
          'skipped': result.skipped,
          'outdated': result.outdated,
          'failures': result.failures,
          'unknownTags': result.unknownTags,
        },
      );
    };

    handlers['update_qa_test_presence'] = (call) async {
      VibeToolResult fail(String message) => VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: message,
      );
      if (onUpdateProject == null) {
        return fail(
          'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final project = readProject();
      if (project == null) return fail('Aucun projet Spec actif.');
      final featureRef = _str(call.arguments['featureIdOrCode']);
      final feature = featureRef.isEmpty
          ? project.activeFeature
          : _resolveFeature(project, featureRef);
      if (feature == null) return fail('Feature introuvable : "$featureRef".');
      final rawTests = call.arguments['tests'];
      if (rawTests is! List || rawTests.isEmpty) {
        return fail('Paramètre "tests" (liste non vide) obligatoire.');
      }

      final now = DateTime.now().toUtc();
      final updates = <(String, String), TddTestCaseSpec>{};
      final errors = <String>[];
      for (final raw in rawTests) {
        if (raw is! Map) {
          errors.add('élément invalide : objet attendu');
          continue;
        }
        final caseRef = _str(raw['caseIdOrCode']);
        final suiteRef = _str(raw['suiteIdOrCode']);
        bool matches(String ref, String id, String code) =>
            id == ref || code.toLowerCase() == ref.toLowerCase();
        final found = [
          if (caseRef.isNotEmpty)
            for (final suite in feature.qaSpec.tddSuites)
              if (suiteRef.isEmpty || matches(suiteRef, suite.id, suite.code))
                for (final testCase in suite.cases)
                  if (matches(caseRef, testCase.id, testCase.code))
                    (suite, testCase),
        ];
        if (found.length != 1) {
          errors.add(
            found.isEmpty
                ? '"$caseRef" introuvable'
                : '"$caseRef" existe dans ${found.map((f) => f.$1.code).join(', ')} : précisez suiteIdOrCode',
          );
          continue;
        }
        final presence = _str(raw['presence']).isEmpty
            ? TddTestPresence.existing
            : TddTestPresence.tryFromJson(raw['presence']);
        final testRef = _str(raw['testRef']);
        if (presence == null) {
          errors.add('"$caseRef" : presence vaut "existing" ou "missing"');
          continue;
        }
        if (presence == TddTestPresence.existing && testRef.isEmpty) {
          errors.add('"$caseRef" : testRef obligatoire pour "existing"');
          continue;
        }
        final (suite, testCase) = found.single;
        updates[(suite.id, testCase.id)] = testCase.copyWith(
          presence: presence,
          testRef: presence == TddTestPresence.existing ? testRef : '',
          presenceSetAt: now,
        );
      }
      if (errors.isNotEmpty) {
        return fail(
          'Aucun cas modifié dans ${feature.code} : ${errors.join(' ; ')}.',
        );
      }

      final suites = [
        for (final suite in feature.qaSpec.tddSuites)
          suite.copyWith(
            cases: [
              for (final testCase in suite.cases)
                updates[(suite.id, testCase.id)] ?? testCase,
            ],
          ),
      ];
      try {
        await onUpdateProject(
          project.copyWith(
            initiatives: [
              for (final init in project.initiatives)
                init.copyWith(
                  features: [
                    for (final f in init.features)
                      f.id == feature.id
                          ? f.copyWith(
                              qaSpec: f.qaSpec.copyWith(tddSuites: suites),
                            )
                          : f,
                  ],
                ),
            ],
          ),
        );
      } on Object catch (e) {
        return fail(e is FormatException ? e.message : '$e');
      }
      int count(TddTestPresence presence) => suites
          .expand((s) => s.cases)
          .where((c) => c.presence == presence)
          .length;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'featureId': feature.id,
          'featureCode': feature.code,
          'summary': '${updates.length} test(s) mis à jour dans ${feature.code}.',
          'updatedCases': [
            for (final MapEntry(key: (suiteId, _), value: c) in updates.entries)
              <String, Object?>{
                'suiteId': suiteId,
                'caseId': c.id,
                'code': c.code,
                'presence': c.presence!.name,
                if (c.testRef.isNotEmpty) 'testRef': c.testRef,
              },
          ],
          'tddExistingCaseCount': count(TddTestPresence.existing),
          'tddMissingCaseCount': count(TddTestPresence.missing),
        },
      );
    };

    handlers['upsert_spec_business_rule'] = (call) async {
      if (onUpdateProject == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modification bloquée : activez l’interrupteur Reverse/Backend ou le mode écriture MCP.',
        );
      }
      final project = readProject();
      if (project == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Aucun projet Spec actif.',
        );
      }

      final featRef = _str(call.arguments['featureIdOrCode']);
      final targetFeature = featRef.isEmpty
          ? project.activeFeature
          : _resolveFeature(project, featRef);
      if (targetFeature == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Feature introuvable : "$featRef".',
        );
      }

      final operation = _str(call.arguments['operation']).toLowerCase();
      final rules = List<BusinessRuleSpec>.from(targetFeature.businessRules);
      String summary;
      String? affectedRuleCode;
      String? removedRuleCode;

      try {
        if (operation == 'delete') {
          final codeOrId = _str(call.arguments['codeOrId']);
          if (codeOrId.isEmpty) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message:
                  'Paramètre "codeOrId" obligatoire pour operation="delete".',
            );
          }
          final idx = rules.indexWhere(
            (r) =>
                r.id == codeOrId ||
                r.code.toLowerCase() == codeOrId.toLowerCase(),
          );
          if (idx < 0) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Règle introuvable dans ${targetFeature.code} : "$codeOrId".',
            );
          }
          final removed = rules.removeAt(idx);
          removedRuleCode = removed.code;
          summary = 'Règle ${removed.code} supprimée de ${targetFeature.code}.';
        } else {
          final rawRule = call.arguments['rule'];
          if (rawRule is! Map) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Paramètre "rule" (objet JSON) obligatoire.',
            );
          }
          final ruleMap = Map<String, Object?>.from(
            rawRule.map((k, v) => MapEntry(k.toString(), v)),
          );
          final parsed = BusinessRuleSpec.fromJson(<String, Object?>{
            ...ruleMap,
            if (_str(ruleMap['id']).isEmpty) 'id': 'rg_${shortid.generate()}',
          });
          parsed.validate();
          final existingIdx = rules.indexWhere(
            (r) =>
                (_str(ruleMap['id']).isNotEmpty && r.id == _str(ruleMap['id'])) ||
                (parsed.code.trim().isNotEmpty &&
                    r.code.toLowerCase() == parsed.code.trim().toLowerCase()),
          );
          if (existingIdx >= 0) {
            final existing = rules[existingIdx];
            rules[existingIdx] = parsed.copyWith(id: existing.id);
            affectedRuleCode = rules[existingIdx].code;
            summary =
                'Règle ${rules[existingIdx].code} mise à jour dans ${targetFeature.code}.';
          } else {
            rules.add(parsed);
            affectedRuleCode = parsed.code;
            summary =
                'Règle ${parsed.code} ajoutée dans ${targetFeature.code}.';
          }
        }

        final nextProject = project.copyWith(
          initiatives: [
            for (final init in project.initiatives)
              init.copyWith(
                features: [
                  for (final feat in init.features)
                    if (feat.id == targetFeature.id)
                      feat.copyWith(businessRules: rules)
                    else
                      feat,
                ],
              ),
          ],
        );
        await onUpdateProject(nextProject);

        final history =
            readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
        final specEntries = history
            .entriesForProject(project.id)
            .where((e) => e.kind == ReverseImportKind.reverseSpec)
            .toList(growable: false);
        final linkedDirs = [
          for (final e in specEntries) e.effectiveDirectoryPath,
        ];
        final syncedDirs = <String>[];
        if (call.arguments['syncSavedDirectory'] != false) {
          final seen = <String>{};
          for (final e in specEntries) {
            if (!e.existsOnDisk) continue;
            final dir = e.effectiveDirectoryPath;
            if (!seen.add(dir)) continue;
            await ReverseSpecDiskSyncService.syncDirectory(
              directoryPath: dir,
              project: nextProject,
              catalog: readDomainCatalog(),
              targetRuleCodes: affectedRuleCode != null
                  ? <String>{affectedRuleCode}
                  : const <String>{},
              removedRuleCodes: removedRuleCode != null
                  ? <String>{removedRuleCode}
                  : const <String>{},
              syncObjects: false,
              syncGlossary: false,
            );
            syncedDirs.add(dir);
          }
        }

        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'projectId': nextProject.id,
            'featureId': targetFeature.id,
            'featureCode': targetFeature.code,
            'summary': summary,
            'targetJsonFile': 'bounded-contexts/<slug>.json',
            'linkedImportDirectories': linkedDirs,
            'syncedDirectories': syncedDirs,
            'syncHint': syncedDirs.isNotEmpty
                ? 'Règle synchronisée automatiquement dans ${syncedDirs.join(', ')}.'
                : (linkedDirs.isEmpty
                      ? 'Aucun dossier reverse-spec/ mémorisé pour ce projet.'
                      : 'Synchronisez le dossier reverse-spec/ dans ${linkedDirs.join(', ')}.'),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'CRUD Règle de gestion échoué : $error',
        );
      }
    };
  }

  static FunctionalDomain? _resolveTargetDomain(
    DomainCatalog catalog,
    String domainRef,
    String? activeDomainId,
  ) {
    final trimmed = domainRef.trim();
    if (trimmed.isNotEmpty) {
      return _resolveDomain(catalog, trimmed);
    }
    if (activeDomainId != null && activeDomainId.trim().isNotEmpty) {
      final active = _resolveDomain(catalog, activeDomainId);
      if (active != null) return active;
    }
    if (catalog.domains.length == 1) {
      return catalog.domains.first;
    }
    return null;
  }

  static FunctionalDomain? _resolveDomain(DomainCatalog catalog, String ref) {
    final clean = ref.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    return catalog.domains
        .where(
          (d) =>
              d.id == clean ||
              d.domainCode.toLowerCase() == lower ||
              d.name.trim().toLowerCase() == lower,
        )
        .firstOrNull;
  }

  static JsonNode? _findContractEntry(
    DomainContracts contracts,
    String nameOrId,
  ) {
    final needle = nameOrId.trim().toLowerCase();
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        if (entry.id.toLowerCase() == needle ||
            entry.name.toLowerCase() == needle ||
            DomainContracts.technicalNameOf(entry).toLowerCase() == needle) {
          return entry;
        }
      }
    }
    return null;
  }

  static Set<String> _collectExternalTypes(
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final out = <String>{
      for (final vo in catalog.sharedValueObjects) vo.technicalName,
      for (final vo in domain.valueObjects) vo.technicalName,
    };
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          out.add(DomainContracts.technicalNameOf(entry));
        }
      }
    }
    return out;
  }

  static List<BusinessRuleSpec> _mergeDesignBusinessRules({
    required List<BusinessRuleSpec> existing,
    required String targetObjectName,
    required Object? rawUpserts,
    required Object? rawRemovals,
  }) {
    final removeKeys = <String>{
      if (rawRemovals is List)
        for (final r in rawRemovals)
          if (r != null && '$r'.trim().isNotEmpty) '$r'.trim().toLowerCase(),
    };
    final merged = <BusinessRuleSpec>[
      for (final r in existing)
        if (!removeKeys.contains(r.id.toLowerCase()) &&
            !removeKeys.contains(r.code.toLowerCase()))
          r,
    ];
    if (rawUpserts is List) {
      for (final item in rawUpserts) {
        if (item is! Map) continue;
        final map = Map<String, Object?>.from(
          item.map((k, v) => MapEntry(k.toString(), v)),
        );
        final parsed = BusinessRuleSpec.fromJson(<String, Object?>{
          ...map,
          if (_str(map['id']).isEmpty) 'id': 'rg_${shortid.generate()}',
          if (map['targetObjectIds'] == null)
            'targetObjectIds': <String>[targetObjectName],
        });
        parsed.validate();
        final idx = merged.indexWhere(
          (r) =>
              (_str(map['id']).isNotEmpty && r.id == _str(map['id'])) ||
              (parsed.code.trim().isNotEmpty &&
                  r.code.toLowerCase() == parsed.code.trim().toLowerCase()),
        );
        if (idx >= 0) {
          merged[idx] = parsed.copyWith(id: merged[idx].id);
        } else {
          merged.add(parsed);
        }
      }
    }
    return merged;
  }

  static SpecFeatureSpec? _resolveFeature(
    SpecForgeProject project,
    String ref,
  ) {
    final clean = ref.trim().toLowerCase();
    for (final feat in project.allFeatures) {
      if (feat.id.toLowerCase() == clean ||
          feat.code.toLowerCase() == clean ||
          feat.name.trim().toLowerCase() == clean) {
        return feat;
      }
    }
    return null;
  }

  static String _str(Object? v) => v is String ? v.trim() : '';
}
