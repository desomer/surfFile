/// Outils MCP / IA du **Reverse Design Front** : préparation de l'audit,
/// validation et import ([ReverseDesignFrontTools]).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart'
    show VibeToolCall, VibeToolDeclaration, VibeToolHandler, VibeToolResult;

import '../models/domain_catalog.dart';
import '../models/reverse_design_front_bundle.dart';
import '../services/reverse_design_front_bundle_loader.dart';
import '../services/reverse_design_front_importer.dart';
import '../services/reverse_evidence_verifier.dart';
import '../services/reverse_import_history_store.dart';
import 'reverse_design_front_prompt.dart';
import 'reverse_prompt_parts.dart';

/// Déclare et exécute les outils Reverse Design Front.
abstract final class ReverseDesignFrontTools {
  /// Préparation des consignes d'audit.
  static const String prepareToolName = 'prepare_reverse_design_front_audit';

  /// Contrôle et aperçu, sans écriture.
  static const String validateToolName =
      'validate_and_preview_reverse_design_front_bundle';

  /// Import dans un domaine.
  static const String importToolName = 'import_reverse_design_front_bundle';

  static const int _maxIssues = 100;

  static const Map<String, Object?> _bundleProperties = <String, Object?>{
    'directoryOrIndexPath': <String, Object?>{
      'type': 'string',
      'description':
          'Chemin absolu vers reverse-design-front/ ou son index.json.',
    },
    'files': <String, Object?>{
      'type': 'object',
      'description':
          'Map {nomDeFichier: contenuJson} si l’audit est fourni en mémoire.',
    },
    'targetDomainIdOrCode': <String, Object?>{
      'type': 'string',
      'description': 'Identifiant, code ou nom du domaine Design existant.',
    },
    'targetApplicationIdOrCode': <String, Object?>{
      'type': 'string',
      'description':
          'Applicatif Front Web ou App Mobile du domaine (par défaut : retrouvé par `application.serviceCode`, sinon créé).',
    },
    'sections': <String, Object?>{
      'type': 'array',
      'items': <String, Object?>{
        'type': 'string',
        'enum': <String>['screens', 'forms', 'apiCalls', 'navigation'],
      },
      'description':
          'Volets à importer (tous par défaut). Sans "screens", les formulaires et appels API complètent seulement les écrans existants.',
    },
  };

  /// Déclarations des outils.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: prepareToolName,
      description:
          'Prépare un audit Reverse Design Front (Nuxt, Vue, Next.js, React, Angular, SvelteKit, Flutter, React Native ou autre) en lecture seule : retourne les consignes et les 3 contrats JSON attendus (écrans, appels API, routes, guards) avec les noms déjà connus du Design. Les consignes peuvent être renvoyées en plusieurs parties : lis-les toutes (`promptId` + `part`) avant de commencer.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'framework': <String, Object?>{
            'type': 'string',
            'enum': <String>[
              'nuxt',
              'vue',
              'next',
              'react',
              'angular',
              'svelteKit',
              'flutter',
              'reactNative',
              'other',
            ],
            'description':
                'Technologie du front, à lire dans package.json ou pubspec.yaml. Obligatoire, sauf avec `promptId`.',
          },
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Domaine Design cible (optionnel).',
          },
          'applicationIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Applicatif Front cible du domaine (optionnel).',
          },
          'repository': <String, Object?>{'type': 'string'},
          'revision': <String, Object?>{'type': 'string'},
          'outputDirectory': <String, Object?>{
            'type': 'string',
            'description':
                'Dossier relatif de sortie (défaut "reverse-design-front").',
          },
          'includedPaths': <String, Object?>{'type': 'string'},
          'excludedPaths': <String, Object?>{'type': 'string'},
          'instructions': <String, Object?>{'type': 'string'},
          'promptId': <String, Object?>{
            'type': 'string',
            'description':
                'Consignes déjà préparées, pour lire une partie suivante.',
          },
          'part': <String, Object?>{
            'type': 'integer',
            'description': 'Partie à lire avec `promptId` (à partir de 2).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: validateToolName,
      description:
          'Contrôle un audit Reverse Design Front sans rien écrire : erreurs localisées, avertissements, preuves vérifiées dans le code et, si un domaine est donné, aperçu de l’import (ajouts, écarts conservés, appels API reliés ou en attente).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          ..._bundleProperties,
          'repositoryDirectory': <String, Object?>{
            'type': 'string',
            'description':
                'Chemin absolu du code source audité, pour vérifier les preuves (par défaut : cherché dans les dossiers parents de l’audit).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: importToolName,
      description:
          'Importe un audit Reverse Design Front valide dans la conception Frontend d’un domaine existant et mémorise le dossier pour `replay_reverse_import`. Ajoute ce qui manque et complète les champs vides ; ne remplace jamais une valeur existante et liste les écarts dans `keptDifferences`.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': _bundleProperties,
        'required': <String>['targetDomainIdOrCode'],
      },
    ),
  ];

  /// Enregistre les exécuteurs dans [handlers].
  static void register(
    Map<String, VibeToolHandler> handlers, {
    required DomainCatalog Function() readDomainCatalog,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    String? Function()? readActiveDesignDomainId,
    void Function(String domainId)? onSelectActiveDesignDomain,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
  }) {
    handlers[prepareToolName] = (call) => _guard(call, () async {
      final args = call.arguments;
      final promptId = _text(args['promptId']);
      if (promptId.isNotEmpty) {
        final part = args['part'];
        return ReversePromptPartStore.read(
          toolName: call.name,
          promptId: promptId,
          part: part is num ? part.toInt() : 1,
        );
      }
      final framework = ReverseFrontFramework.fromJson(args['framework']);
      final catalog = readDomainCatalog();
      final domainRef = _text(args['domainIdOrCode']);
      final domain = domainRef.isEmpty
          ? catalog.domains
                .where((d) => d.id == readActiveDesignDomainId?.call())
                .firstOrNull
          : _domain(catalog, domainRef);
      final appRef = _text(args['applicationIdOrCode']);
      if (appRef.isNotEmpty && domain == null) {
        throw const FormatException(
          'Indique le domaine (`domainIdOrCode`) de l’applicatif.',
        );
      }
      final application = appRef.isEmpty
          ? null
          : _application(catalog, domain!.id, appRef);
      final out = normalizeReverseDesignFrontOutputDirectory(
        _text(args['outputDirectory']),
      );
      return ReversePromptPartStore.open(
        toolName: call.name,
        prompt: buildReverseDesignFrontPrompt(
          framework: framework,
          repository: _text(args['repository']),
          revision: _text(args['revision']),
          outputDirectory: out,
          includedPaths: _text(args['includedPaths']),
          excludedPaths: _text(args['excludedPaths']),
          instructions: _text(args['instructions']),
          domain: domain,
          application: application,
        ),
        metadata: <String, Object?>{
          'framework': framework.name,
          'outputDirectory': out,
          if (domain != null) 'targetDomainId': domain.id,
          if (application != null) 'targetApplicationId': application.id,
          'expectedFiles': [
            for (final name in ReverseDesignFrontBundleLoader.fileNames)
              '$out/$name',
          ],
        },
      );
    });

    handlers[validateToolName] = (call) => _guard(call, () async {
      final args = call.arguments;
      final bundle = await _load(args);
      final evidence = await ReverseEvidenceVerifier.verifyFront(
        bundle,
        repositoryDirectory: _text(args['repositoryDirectory']),
      );
      final domainRef = _text(args['targetDomainIdOrCode']);
      ReverseDesignFrontImportResult? preview;
      if (domainRef.isNotEmpty) {
        final catalog = readDomainCatalog();
        final domain = _domain(catalog, domainRef);
        final appRef = _text(args['targetApplicationIdOrCode']);
        final applicationId = appRef.isEmpty
            ? null
            : _application(catalog, domain.id, appRef).id;
        if (bundle.errors.isEmpty) {
          preview = ReverseDesignFrontImporter.merge(
            catalog: catalog,
            bundle: bundle,
            domainId: domain.id,
            applicationId: applicationId,
            sections: ReverseFrontSection.parse(args['sections']),
          );
        }
      }
      return <String, Object?>{
        'valid': bundle.errors.isEmpty,
        'sourceLocation': bundle.sourceLocation,
        'errorsCount': bundle.errors.length,
        'errors': [for (final e in bundle.errors.take(_maxIssues)) e.toJson()],
        'warningsCount': bundle.warnings.length,
        'warnings': [
          for (final w in bundle.warnings.take(_maxIssues)) w.toJson(),
        ],
        'evidenceCheck': evidence.toJson(maxIssues: _maxIssues),
        'counts': <String, int>{
          'screens': bundle.screens.length,
          'apiCalls': bundle.apiCallsCount,
          'routes': bundle.routes.length,
          'shells': bundle.shells.length,
          'guards': bundle.guards.length,
        },
        ..._followUp(bundle),
        'importPreview': ?preview?.toJson(maxItems: _maxIssues),
      };
    });

    handlers[importToolName] = (call) => _guard(call, () async {
      if (onUpdateDomainCatalog == null) {
        throw const FormatException(
          'Import bloqué : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }
      final args = call.arguments;
      return _import(
        await _load(args),
        args,
        readDomainCatalog: readDomainCatalog,
        onUpdateDomainCatalog: onUpdateDomainCatalog,
        onSelectActiveDesignDomain: onSelectActiveDesignDomain,
        onRecordReverseImport: onRecordReverseImport,
      );
    });
  }

  /// Rejoue l'import du dossier [path] avec [args] (options mémorisées et
  /// surcharges). Avec `dryRun`, retourne seulement l'aperçu.
  static Future<VibeToolResult> replay(
    VibeToolCall call, {
    required String path,
    required Map<String, Object?> args,
    required DomainCatalog Function() readDomainCatalog,
    required Future<void> Function(DomainCatalog updated)?
    onUpdateDomainCatalog,
    void Function(String domainId)? onSelectActiveDesignDomain,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
  }) => _guard(call, () async {
    final bundle = await ReverseDesignFrontBundleLoader.loadFromPath(path);
    final merged = <String, Object?>{
      ...args,
      'targetDomainIdOrCode':
          args['targetDomainIdOrCode'] ?? args['targetDomainId'],
      // L'applicatif mémorisé n'existe que dans le domaine mémorisé.
      'targetApplicationIdOrCode':
          args['targetApplicationIdOrCode'] ??
          (args['targetDomainIdOrCode'] == null
              ? args['targetApplicationId']
              : null),
    };
    final kind = <String, Object?>{
      'kind': ReverseImportKind.reverseDesignFront.name,
      'sourceLocation': bundle.sourceLocation,
    };
    if (args['dryRun'] != true) {
      return <String, Object?>{
        ...kind,
        ...await _import(
          bundle,
          merged,
          readDomainCatalog: readDomainCatalog,
          onUpdateDomainCatalog: onUpdateDomainCatalog!,
          onSelectActiveDesignDomain: onSelectActiveDesignDomain,
          onRecordReverseImport: onRecordReverseImport,
        ),
      };
    }
    return <String, Object?>{
      'dryRun': true,
      ...kind,
      'valid': bundle.errors.isEmpty,
      'errors': [for (final e in bundle.errors.take(_maxIssues)) e.toJson()],
      if (bundle.errors.isEmpty)
        'importPreview': _merge(
          readDomainCatalog(),
          bundle,
          merged,
        ).toJson(maxItems: _maxIssues),
    };
  });

  static ReverseDesignFrontImportResult _merge(
    DomainCatalog catalog,
    ReverseDesignFrontBundle bundle,
    Map<String, Object?> args,
  ) {
    final domainRef = _text(args['targetDomainIdOrCode']);
    if (domainRef.isEmpty) {
      throw const FormatException('`targetDomainIdOrCode` est obligatoire.');
    }
    final domain = _domain(catalog, domainRef);
    final appRef = _text(args['targetApplicationIdOrCode']);
    return ReverseDesignFrontImporter.merge(
      catalog: catalog,
      bundle: bundle,
      domainId: domain.id,
      applicationId: appRef.isEmpty
          ? null
          : _application(catalog, domain.id, appRef).id,
      sections: ReverseFrontSection.parse(args['sections']),
    );
  }

  static Future<Map<String, Object?>> _import(
    ReverseDesignFrontBundle bundle,
    Map<String, Object?> args, {
    required DomainCatalog Function() readDomainCatalog,
    required Future<void> Function(DomainCatalog updated) onUpdateDomainCatalog,
    void Function(String domainId)? onSelectActiveDesignDomain,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
  }) async {
    final result = _merge(readDomainCatalog(), bundle, args);
    await onUpdateDomainCatalog(result.catalog);
    onSelectActiveDesignDomain?.call(result.domainId);
    final saved = ReverseDesignFrontImporter.historyEntry(
      bundle,
      result,
      sections: ReverseFrontSection.parse(args['sections']),
    );
    if (saved != null) await onRecordReverseImport?.call(saved);
    return <String, Object?>{
      'domainName': result.catalog.domains
          .firstWhere((d) => d.id == result.domainId)
          .name,
      ...result.toJson(maxItems: _maxIssues),
      'savedDiskPath': ?saved?.directoryPath,
      ..._followUp(bundle),
    };
  }

  static Map<String, Object?> _followUp(ReverseDesignFrontBundle bundle) =>
      <String, Object?>{
        if (bundle.serverRoutes.isNotEmpty) ...<String, Object?>{
          'serverRoutes': bundle.serverRoutes,
          'serverRoutesHint':
              'Ces routes serveur forment probablement un BFF : propose de les auditer avec prepare_reverse_design_backend_audit.',
        },
        if (bundle.uncoveredAreas.isNotEmpty)
          'uncoveredAreas': bundle.uncoveredAreas,
        if (bundle.openQuestions.isNotEmpty)
          'openQuestions': bundle.openQuestions,
      };

  static Future<VibeToolResult> _guard(
    VibeToolCall call,
    Future<Map<String, Object?>> Function() action,
  ) async {
    try {
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: await action(),
      );
    } on Object catch (error) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: error is FormatException ? error.message : '$error',
      );
    }
  }

  static Future<ReverseDesignFrontBundle> _load(Map<String, Object?> args) {
    if (args['files'] case final Map<Object?, Object?> files
        when files.isNotEmpty) {
      return Future<ReverseDesignFrontBundle>.value(
        ReverseDesignFrontBundleLoader.loadFromInMemoryFiles(<String, String>{
          for (final entry in files.entries)
            '${entry.key}': entry.value is String
                ? entry.value! as String
                : jsonEncode(entry.value),
        }),
      );
    }
    final path = _text(args['directoryOrIndexPath']);
    if (path.isEmpty) {
      throw const FormatException(
        'Fournissez "directoryOrIndexPath" ou "files".',
      );
    }
    return ReverseDesignFrontBundleLoader.loadFromPath(path);
  }

  static FunctionalDomain _domain(DomainCatalog catalog, String ref) {
    final lower = ref.toLowerCase();
    return catalog.domains
            .where(
              (d) =>
                  d.id == ref ||
                  d.domainCode.toLowerCase() == lower ||
                  d.name.trim().toLowerCase() == lower,
            )
            .firstOrNull ??
        (throw FormatException(
          'Domaine introuvable : "$ref". Disponibles : '
          '${catalog.domains.map((d) => d.domainCode).join(', ')}.',
        ));
  }

  static Microservice _application(
    DomainCatalog catalog,
    String domainId,
    String ref,
  ) {
    final lower = ref.toLowerCase();
    return catalog
            .frontendServicesForDomain(domainId)
            .where(
              (s) =>
                  s.id == ref ||
                  s.serviceCode.toLowerCase() == lower ||
                  s.name.trim().toLowerCase() == lower,
            )
            .firstOrNull ??
        (throw FormatException(
          'Applicatif Front introuvable dans ce domaine : "$ref".',
        ));
  }

  static String _text(Object? raw) => raw is String ? raw.trim() : '';
}
