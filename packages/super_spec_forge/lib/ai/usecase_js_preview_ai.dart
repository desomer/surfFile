/// Constructeur de prompts IA dédié à la génération d'un aperçu de code
/// **JavaScript pur (ES2022)** autonome pour un Use Case CQRS
/// ([ApplicationUseCaseSpec]) ou une Saga ([OrchestrationSagaSpec]),
/// appliquant les Design Patterns Refactoring Guru sélectionnés
/// ([UseCaseJsPreviewAi]).
library;

import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/usecase_orchestration_spec.dart';

/// Assemble l'instruction système, les prompts contextuels Use Case / Saga et
/// le nettoyage de la réponse JavaScript pur générée à la demande par l'IA.
abstract final class UseCaseJsPreviewAi {
  /// Instruction système guidant l'IA pour produire un script JavaScript pur
  /// ES2022 directement exécutable dans la sandbox QuickJS.
  static const String systemInstruction = '''
Tu es un architecte logiciel senior spécialisé en Architecture Hexagonale, DDD, CQRS, Saga et Design Patterns (catalogue Refactoring Guru).
Ta mission est de générer un aperçu complet et pédagogique en **JavaScript pur (ES2022)** autonome, directement exécutable dans une sandbox QuickJS locale.

RÈGLES STRICTES :
1. **JavaScript pur uniquement** : zéro TypeScript (aucune annotation de type TS, aucun `interface`, aucun `implements`, aucun `enum`), zéro dépendance externe, zéro `import`/`require`, zéro `export` au niveau racine (car le script est exécuté directement en mode script dans QuickJS). Tu peux documenter les types via JSDoc (`@param`, `@returns`).
2. **Architecture Hexagonale propre** :
   - Définis les classes d'erreurs métier dédiées (`class ...Error extends Error`).
   - Définis le cas d'usage (`Handler` / `UseCase`) ou le coordinateur de Saga avec injection de ses ports sortants par constructeur (repositories, services, bus d'événements).
   - Respecte strictement les règles métier, étapes détaillées, compensations et événements spécifiés.
3. **Design Patterns Refactoring Guru** :
   - Si des Design Patterns sont sélectionnés sur l'artefact, implémente-les **explicitement et de façon idiomatique** en JavaScript pur (classes/fonctions claires), avec un commentaire court indiquant le rôle exact de chaque pattern (ex. `// Pattern Strategy : ...`).
4. **Exécution immédiate en sandbox QuickJS** :
   - Termine le fichier par une section `// === Démonstration exécutable (Sandbox QuickJS) ===` créant des doublures en mémoire (`InMemory...`) pour chaque port sortant, exécutant au moins le scénario nominal (et un cas d'erreur ou de rollback/compensation si applicable), et affichant des traces lisibles via `console.log(...)`.
   - N'utilise pas d'API Node/Browser indisponibles dans QuickJS (`fetch`, `setTimeout`, `fs`, `process`, `window`, `document`). Privilégie un code synchrone (sans `async`/`await` top-level non supporté en mode script) afin que l'exécution QuickJS soit immédiate et déterministe.
5. **Format de sortie** :
   - Réponds UNIQUEMENT avec le code JavaScript pur (pas de prose avant ni après, pas de balises Markdown ```).
''';

  /// Construit le prompt contextuel pour générer l'aperçu JavaScript pur d'un
  /// [ApplicationUseCaseSpec].
  static String buildUseCasePrompt({
    required FunctionalDomain domain,
    required ApplicationUseCaseSpec useCase,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Génère l’implémentation en JavaScript pur (ES2022, exécutable dans QuickJS) du Use Case applicatif suivant :',
      )
      ..writeln()
      ..writeln('DOMAINE : ${domain.name} (${domain.domainCode})');
    if (domain.description.trim().isNotEmpty) {
      buf.writeln('Description du domaine : ${domain.description.trim()}');
    }

    _writeRelevantDomainContracts(
      buf,
      domain: domain,
      targetAggregate: useCase.targetAggregate,
      ports: useCase.outboundPorts,
    );

    buf
      ..writeln()
      ..writeln('USE CASE :')
      ..writeln('- Code : ${useCase.code}')
      ..writeln('- Nom technique : ${useCase.name}');
    if (useCase.title.trim().isNotEmpty) {
      buf.writeln('- Titre : ${useCase.title.trim()}');
    }
    buf
      ..writeln('- Type CQRS : ${useCase.cqrsType.label}')
      ..writeln('- Version : ${useCase.version}');
    if (useCase.boundedContext.trim().isNotEmpty) {
      buf.writeln('- Bounded Context : ${useCase.boundedContext.trim()}');
    }
    if (useCase.targetAggregate.trim().isNotEmpty) {
      buf.writeln('- Agrégat / Read Model cible : ${useCase.targetAggregate.trim()}');
    }
    if (useCase.businessGoal.trim().isNotEmpty) {
      buf.writeln('- 1. Objectif métier : ${useCase.businessGoal.trim()}');
    }
    if (useCase.triggerInputs.isNotEmpty) {
      buf.writeln('- 2. Entrées (Input) :');
      for (final f in useCase.triggerInputs) {
        buf.writeln('  * ${f.formatLine()}');
      }
    }
    if (useCase.businessRules.isNotEmpty) {
      buf.writeln('- 3. Règles métier :');
      for (final r in useCase.businessRules) {
        buf.writeln('  * $r');
      }
    }
    if (useCase.inboundPort.trim().isNotEmpty) {
      buf.writeln('- Port entrant : ${useCase.inboundPort.trim()}');
    }
    if (useCase.outboundPorts.isNotEmpty) {
      buf.writeln(
        '- 4. Ports sortants : ${useCase.outboundPorts.join(', ')}',
      );
    }
    if (useCase.emittedEvents.isNotEmpty) {
      buf.writeln(
        '- Événements publiés : ${useCase.emittedEvents.join(', ')}',
      );
    }
    if (useCase.concurrencyAndIdempotency.trim().isNotEmpty) {
      buf.writeln(
        '- Concurrence / Idempotence : ${useCase.concurrencyAndIdempotency.trim()}',
      );
    }
    if (useCase.detailedProcess.isNotEmpty) {
      buf.writeln('- 5. Processus détaillé :');
      for (var i = 0; i < useCase.detailedProcess.length; i++) {
        buf.writeln('  ${i + 1}. ${useCase.detailedProcess[i]}');
      }
    }
    if (useCase.outputs.isNotEmpty) {
      buf.writeln('- 6. Sorties (Output) :');
      for (final f in useCase.outputs) {
        buf.writeln('  * ${f.formatLine()}');
      }
    }
    if (useCase.possibleErrors.isNotEmpty) {
      buf.writeln(
        '- 7. Erreurs possibles : ${useCase.possibleErrors.join(', ')}',
      );
    }
    if (useCase.scenarios.isNotEmpty) {
      buf.writeln('- 8. Scénarios (Given / When / Then) :');
      for (final scn in useCase.scenarios) {
        buf.writeln(
          '  * [${scn.isNominal ? 'Nominal' : 'Erreur'}] ${scn.name}',
        );
        if (scn.given.isNotEmpty) {
          buf.writeln('    Given : ${scn.given.join(' ; ')}');
        }
        if (scn.when.isNotEmpty) {
          buf.writeln('    When : ${scn.when.join(' ; ')}');
        }
        if (scn.then.isNotEmpty) {
          buf.writeln('    Then : ${scn.then.join(' ; ')}');
        }
      }
    }
    if (useCase.acceptanceCriteria.isNotEmpty) {
      buf.writeln('- 9. Critères d’acceptation :');
      for (final ac in useCase.acceptanceCriteria) {
        buf.writeln('  * $ac');
      }
    }
    if (useCase.nonGoals.isNotEmpty) {
      buf.writeln('- 10. Non-objectifs : ${useCase.nonGoals.join(' ; ')}');
    }

    _writeDesignPatternsSection(buf, useCase.designPatterns);

    return buf.toString().trimRight();
  }

  /// Construit le prompt contextuel pour générer l'aperçu JavaScript pur d'une
  /// [OrchestrationSagaSpec].
  static String buildSagaPrompt({
    required FunctionalDomain domain,
    required OrchestrationSagaSpec saga,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Génère l’implémentation en JavaScript pur (ES2022, exécutable dans QuickJS) de la Saga suivante :',
      )
      ..writeln()
      ..writeln('DOMAINE : ${domain.name} (${domain.domainCode})');
    if (domain.description.trim().isNotEmpty) {
      buf.writeln('Description du domaine : ${domain.description.trim()}');
    }

    _writeRelevantDomainContracts(buf, domain: domain);

    buf
      ..writeln()
      ..writeln('SAGA :')
      ..writeln('- Code : ${saga.code}')
      ..writeln('- Nom technique : ${saga.name}');
    if (saga.title.trim().isNotEmpty) {
      buf.writeln('- Titre : ${saga.title.trim()}');
    }
    buf
      ..writeln('- Mode de coordination : ${saga.coordinationMode.label}')
      ..writeln('- Version : ${saga.version}');
    if (saga.boundedContexts.isNotEmpty) {
      buf.writeln(
        '- Bounded Contexts impliqués : ${saga.boundedContexts.join(', ')}',
      );
    }
    if (saga.triggerEventOrCommand.trim().isNotEmpty) {
      buf.writeln('- Déclencheur : ${saga.triggerEventOrCommand.trim()}');
    }
    if (saga.correlationKey.trim().isNotEmpty) {
      buf.writeln('- Clé de corrélation / idempotence : ${saga.correlationKey.trim()}');
    }
    if (saga.failureRecoveryStrategy.trim().isNotEmpty) {
      buf.writeln(
        '- Stratégie de reprise / DLQ : ${saga.failureRecoveryStrategy.trim()}',
      );
    }
    if (saga.mermaidDiagram.trim().isNotEmpty) {
      buf
        ..writeln('- Diagramme Mermaid :')
        ..writeln(saga.mermaidDiagram.trim());
    }
    if (saga.compensationMatrix.isNotEmpty) {
      buf.writeln('- Matrice des étapes & compensations (Rollback) :');
      for (final row in saga.compensationMatrix) {
        buf.writeln(
          '  * ${row.step} | Nominal: ${row.nominalAction} | '
          'Compensation: ${row.compensationAction} | '
          'Déclencheur rollback: ${row.rollbackTrigger} | '
          'Criticité: ${row.criticality.label} | '
          'Idempotent: ${row.idempotent} | Retryable: ${row.retryable} | '
          'Timeout: ${row.timeout}',
        );
      }
    }

    _writeDesignPatternsSection(buf, saga.designPatterns);

    return buf.toString().trimRight();
  }

  /// Extrait proprement le code JavaScript pur depuis une réponse IA brute
  /// (retire les balises Markdown ```` ```js ... ``` ```` si présentes).
  static String extractJavaScriptCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    final fencedMatch = RegExp(
      r'```(?:javascript|js|mjs|cjs|ecmascript)?\s*\r?\n([\s\S]*?)```',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (fencedMatch != null) {
      return fencedMatch.group(1)!.trim();
    }

    if (trimmed.startsWith('```')) {
      return trimmed
          .replaceFirst(RegExp(r'^```[a-zA-Z0-9_-]*\r?\n?'), '')
          .replaceFirst(RegExp(r'\r?\n?```$'), '')
          .trim();
    }

    return trimmed;
  }

  static void _writeDesignPatternsSection(
    StringBuffer buf,
    List<AppliedDesignPattern> patterns,
  ) {
    buf.writeln();
    if (patterns.isEmpty) {
      buf.writeln(
        'DESIGN PATTERNS : aucun pattern imposé ; applique les bonnes pratiques SOLID / Hexagonal adaptées.',
      );
      return;
    }
    buf.writeln('DESIGN PATTERNS REFACTORING GURU À APPLIQUER OBLIGATOIREMENT :');
    for (final item in patterns) {
      final p = item.pattern;
      buf.writeln(
        '- ${p.label} (${p.category.label} · ${p.refactoringGuruUrl}) : ${p.summary}'
        '${item.rationale.trim().isEmpty ? '' : '\n  Usage demandé : ${item.rationale.trim()}'}',
      );
    }
  }

  static void _writeRelevantDomainContracts(
    StringBuffer buf, {
    required FunctionalDomain domain,
    String targetAggregate = '',
    List<String> ports = const <String>[],
  }) {
    final contracts = domain.contracts ?? DomainContracts.empty;
    final entries = contracts.groups.expand((g) => g.children).toList();
    if (entries.isEmpty) return;

    final targetLower = targetAggregate.trim().toLowerCase();
    final portTokens = {for (final p in ports) p.trim().toLowerCase()};
    final prioritized = entries.where((entry) {
      final obj = contracts.objectFor(entry);
      final nameLower = obj.technicalName.toLowerCase();
      if (targetLower.isNotEmpty && nameLower == targetLower) return true;
      final repoName = contracts
          .domainLayerFor(entry)
          .persistencePolicy
          .repositoryPortName
          .toLowerCase();
      if (repoName.isNotEmpty && portTokens.contains(repoName)) return true;
      return false;
    }).toList();

    final selected = prioritized.isNotEmpty
        ? prioritized
        : entries.take(5).toList();
    buf
      ..writeln()
      ..writeln('MODÈLES & PORTS DU DOMAINE :');
    for (final entry in selected) {
      final obj = contracts.objectFor(entry);
      final layer = contracts.domainLayerFor(entry);
      final attrs = obj.attributes
          .map((a) => '${a.name}:${a.type.name}')
          .join(', ');
      buf.writeln(
        '- [${entry.type}] ${obj.technicalName}${attrs.isEmpty ? '' : ' ($attrs)'}',
      );
      if (layer.isNotEmpty) {
        final methods = <String>[
          for (final c in layer.stateChanges) ...c.associatedMethods,
          for (final q in layer.queries) ...q.associatedMethods,
        ];
        if (methods.isNotEmpty) {
          buf.writeln('  Méthodes Domain : ${methods.join(', ')}');
        }
        final repoName = layer.persistencePolicy.repositoryPortName.trim();
        if (repoName.isNotEmpty) {
          buf.writeln('  Port Repository : $repoName');
        }
      }
    }
  }
}
