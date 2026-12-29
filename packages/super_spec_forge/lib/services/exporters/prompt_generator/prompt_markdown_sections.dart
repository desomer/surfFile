/// Sections Markdown partagées entre les différents générateurs de prompts IA
/// (contexte du domaine et couche Domain).
library;

import '../../../models/architecture_decision_record.dart';
import '../../../models/build_tech_stack_profile.dart';
import '../../../models/business_object_model_preferences.dart';
import '../../../models/business_object_spec.dart';
import '../../../models/company_glossary.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/domain_layer_spec.dart';
import '../../../models/value_object_spec.dart';
import '../../linked_tests_resolver.dart';
import 'prompt_generator_models.dart';
import '../../../models/qa/tdd_suite_spec.dart';

/// Écrit les blocs Markdown réutilisés par plusieurs types de prompts.
abstract final class PromptMarkdownSections {
  /// Nombre maximal de scénarios et de cas détaillés dans un prompt.
  static const int _maxLinkedScenarios = 20;
  static const int _maxLinkedCases = 40;

  /// Écrit les scénarios BDD et cas TDD de la spécification liés à l'élément.
  /// Le prompt de tests les détaille ; celui d'implémentation les résume.
  static void writeLinkedTestsSection(
    StringBuffer buf,
    LinkedTests tests, {
    required BuildHexaPromptRole role,
  }) {
    if (tests.isEmpty) return;
    final writesTests = role == BuildHexaPromptRole.unitTest;
    buf
      ..writeln()
      ..writeln('## Tests de la Spécification (BDD & TDD)')
      ..writeln(
        writesTests
            ? 'Écris les cas « à écrire » dans l’ordre indiqué, un seul test en échec à la fois. Ne réécris pas les tests déjà présents. Cite le code du cas dans le nom du test.'
            : 'Le code doit satisfaire ces cas et scénarios. Garde verts les tests déjà présents.',
      );

    var remaining = _maxLinkedCases;
    var hidden = 0;
    if (tests.suites.isNotEmpty) buf.writeln('\n### Cas unitaires (TDD)');
    for (final (:feature, :suite, :cases) in tests.suites) {
      final shown = cases.take(remaining).toList();
      remaining -= shown.length;
      hidden += cases.length - shown.length;
      if (shown.isEmpty) continue;
      buf.writeln(
        '- **${feature.code} · `${suite.code}` — ${suite.name}** (${suite.layer.label})',
      );
      for (final c in shown) {
        final state = switch (c.presence) {
          TddTestPresence.existing =>
            ' — déjà présent${c.testRef.isEmpty ? '' : ' : `${c.testRef}`'}',
          TddTestPresence.missing => ' — à écrire',
          null => '',
        };
        buf.writeln('  - `${c.code}` ${c.title}$state');
        final expected = [
          c.assertExpected.trim(),
          if (c.expectedErrorMessage.trim().isNotEmpty)
            'erreur « ${c.expectedErrorMessage.trim()} »',
        ].where((t) => t.isNotEmpty).join(' ; ');
        if (writesTests && c.presence != TddTestPresence.existing) {
          if (c.arrange.trim().isNotEmpty) {
            buf.writeln('    - Préparer : ${c.arrange.trim()}');
          }
          if (c.act.trim().isNotEmpty) {
            buf.writeln('    - Agir : ${c.act.trim()}');
          }
        }
        if (expected.isNotEmpty) buf.writeln('    - Vérifier : $expected');
      }
    }
    if (hidden > 0) {
      buf.writeln('- _$hidden autre(s) cas lié(s) non détaillé(s) ici._');
    }

    if (tests.scenarios.isNotEmpty) {
      buf.writeln('\n### Scénarios d’acceptation (BDD)');
      for (final (:feature, :scenario) in tests.scenarios.take(
        _maxLinkedScenarios,
      )) {
        buf.writeln(
          '- **${feature.code} · `${scenario.code}` — ${scenario.title}**',
        );
        for (final step in scenario.steps) {
          buf.writeln('  - ${step.keyword.label} ${step.text}');
        }
      }
      final others = tests.scenarios.length - _maxLinkedScenarios;
      if (others > 0) {
        buf.writeln('- _$others autre(s) scénario(s) lié(s) non détaillé(s) ici._');
      }
    }
    buf.writeln();
  }

  /// Rédige la section « Contexte du Domaine Fonctionnel ».
  static void writeDomainContextSection(
    StringBuffer buf,
    FunctionalDomain domain,
    CompanyGlossary? glossary,
    BusinessObjectModelPreferences? modelPreferences,
  ) {
    buf
      ..writeln('## 2. Contexte du Domaine Fonctionnel')
      ..writeln('- **Domaine** : ${domain.name} (`${domain.domainCode}`)');
    if (domain.description.trim().isNotEmpty) {
      buf.writeln(
        '- **Responsabilité du domaine** : ${domain.description.trim()}',
      );
    }
    if (glossary != null && glossary.terms.isNotEmpty) {
      final sample = glossary.terms.take(15).toList(growable: false);
      buf.writeln('- **Glossaire d’entreprise (extrait pertinent)** :');
      for (final t in sample) {
        buf.writeln(
          '  - **${t.term}**${t.definition.trim().isEmpty ? '' : ' : ${t.definition.trim()}'}',
        );
      }
    }
    if (modelPreferences != null) {
      buf.writeln('- **Conventions de modélisation** :');
      for (final line in modelPreferences.toPromptDirective().split('\n')) {
        if (line.trim().isNotEmpty) {
          buf.writeln('  ${line.trim()}');
        }
      }
    }
    buf.writeln();
  }

  /// Rédige les comportements hexagonaux détaillés d'un objet métier.
  static void writeDomainLayerBehaviorsSection(
    StringBuffer buf,
    BusinessObjectSpec objectSpec,
    HexagonalDomainLayerSpec layerSpec,
  ) {
    buf.writeln(
      '## 4. Comportements de la Couche Domain (Architecture Hexagonale)',
    );
    if (layerSpec.isEmpty) {
      buf
        ..writeln(
          '_Aucun comportement détaillé additionnel dans la fiche Couche Domain : implémente l’encapsulation métier, la validation des attributs/états et l’égalité structurelle adaptées à `${objectSpec.technicalName}`._',
        )
        ..writeln();
      return;
    }

    if (layerSpec.invariants.isNotEmpty) {
      buf.writeln('### 4.1 Invariants (`Invariants`)');
      for (final inv in layerSpec.invariants) {
        buf.writeln(
          '- **${inv.code.isEmpty ? inv.title : '${inv.code} · ${inv.title}'}**'
          '${inv.expression.isEmpty ? '' : ' — `${inv.expression}`'}'
          '${inv.violationError.isEmpty ? '' : ' (erreur : `${inv.violationError}`)'}',
        );
        for (final r in inv.rules) {
          buf.writeln('  - $r');
        }
      }
      buf.writeln();
    }

    if (layerSpec.factories.isNotEmpty) {
      buf.writeln('### 4.2 Fabriques Métier (`Factory`)');
      for (final f in layerSpec.factories) {
        buf.writeln(
          '- `${f.effectiveMethodSignature}` — ${f.effectiveTitle}'
          '${f.initialState.isEmpty ? '' : ' (état initial : `${f.initialState}`)'}'
          '${f.emittedEvents.isEmpty ? '' : ' → émet ${f.emittedEvents.map((e) => '`$e`').join(', ')}'}',
        );
        for (final r in f.effectiveRules) {
          buf.writeln('  - $r');
        }
      }
      buf.writeln();
    }

    if (layerSpec.stateChanges.isNotEmpty) {
      buf.writeln('### 4.3 Mutations d’État (`State changing`)');
      for (final sc in layerSpec.stateChanges) {
        buf.writeln(
          '- `${sc.effectiveMethodSignature}` — ${sc.effectiveTitle}'
          '${sc.emittedEvents.isEmpty ? '' : ' → émet ${sc.emittedEvents.map((e) => '`$e`').join(', ')}'}'
          '${sc.domainErrors.isEmpty ? '' : ' (erreurs : ${sc.domainErrors.join(', ')})'}',
        );
        for (final r in sc.effectiveRules) {
          buf.writeln('  - $r');
        }
      }
      buf.writeln();
    }

    if (layerSpec.queries.isNotEmpty) {
      buf.writeln('### 4.4 Calculs & Prédicats Purs (`Query`)');
      for (final q in layerSpec.queries) {
        buf.writeln(
          '- `${q.name}(${q.parameters.join(', ')}) -> ${q.returnType}` — ${q.title.isEmpty ? q.name : q.title}'
          '${q.formula.isEmpty ? '' : ' (`${q.formula}`)'}',
        );
        for (final r in q.rules) {
          buf.writeln('  - $r');
        }
      }
      buf.writeln();
    }

    if (layerSpec.policyServices.isNotEmpty) {
      buf.writeln('### 4.5 Politiques & Services Métier (`Policy Services`)');
      for (final p in layerSpec.policyServices) {
        buf.writeln('- `${p.effectiveMethodSignature}` — ${p.effectiveTitle}');
        for (final r in p.effectiveRules) {
          buf.writeln('  - $r');
        }
      }
      buf.writeln();
    }

    if (layerSpec.domainEvents.isNotEmpty) {
      buf.writeln('### 4.6 Événements du Domaine (`Domain events`)');
      for (final evt in layerSpec.domainEvents) {
        buf.writeln(
          '- **${evt.name}** (${evt.effectiveTitle})'
          '${evt.trigger.isEmpty ? '' : ' — déclenché par `${evt.trigger}`'}'
          '${evt.payloadFields.isEmpty ? '' : ' · payload : `${evt.payloadFields.join(', ')}`'}',
        );
      }
      buf.writeln();
    }
  }

  /// Rédige la spécification des Value Objects (Architecture Hexagonale)
  /// référencés par un modèle pour le prompt d'implémentation Domain.
  static void writeReferencedValueObjectsSection(
    StringBuffer buf,
    List<ResolvedValueObject> valueObjects, {
    String heading = '### 3.3 Value Objects Référencés (Architecture Hexagonale)',
  }) {
    if (valueObjects.isEmpty) return;
    buf
      ..writeln(heading)
      ..writeln(
        'Chaque Value Object ci-dessous DOIT être implémenté en objet immuable auto-validé (factory `create()`, égalité structurelle `equals()`) dans le dossier `value-objects/` (ou importé du Shared Kernel si portée `Shared Kernel`) :',
      )
      ..writeln();

    for (final item in valueObjects) {
      final vo = item.spec;
      buf.writeln(
        '- **`${vo.technicalName}`** (${vo.name} · ${vo.kind.label} · portée : `${item.scope.label}` · v${vo.version})',
      );
      if (vo.description.isNotEmpty) {
        buf.writeln('  - Rôle : ${vo.description}');
      }
      if (vo.isScalar) {
        final summary = vo.schemaConstraints.formatSummary();
        buf.writeln(
          '  - Primitif encapsulé : `${vo.primitiveType.dslKeyword}`'
          '${summary.isEmpty ? '' : ' · contraintes JSON Schema : $summary'}',
        );
        if (vo.enumValues.isNotEmpty) {
          buf.writeln('  - Valeurs autorisées : `${vo.enumValues.join('`, `')}`');
        }
        if (vo.normalizationRules.isNotEmpty) {
          buf.writeln(
            '  - Normalisation avant validation : `${vo.normalizationRules.join('`, `')}`',
          );
        }
      } else {
        buf.writeln('  - Champs immuables :');
        for (final f in vo.fields) {
          final typeStr = f.type == BusinessAttributeType.valueObject
              ? 'VO:${f.valueObjectId}'
              : f.type.dslKeyword;
          buf.writeln(
            '    - `${f.name}` (`$typeStr`${f.required ? ', requis' : ''})'
            '${f.description.isEmpty ? '' : ' — ${f.description}'}',
          );
        }
        if (vo.crossFieldRules.isNotEmpty) {
          buf.writeln(
            '  - Règles inter-champs : ${vo.crossFieldRules.join(' ; ')}',
          );
        }
      }
      if (vo.constraints.isNotEmpty) {
        buf.writeln('  - Invariants : ${vo.constraints}');
      }
      if (vo.validExamples.isNotEmpty) {
        buf.writeln(
          '  - Exemples valides : ${vo.validExamples.map((e) => '`${e.value}`').join(', ')}',
        );
      }
      if (vo.invalidExamples.isNotEmpty) {
        buf.writeln(
          '  - Contre-exemples à rejeter : ${vo.invalidExamples.map((e) => '`${e.value}`${e.reason.isEmpty ? '' : ' (${e.reason})'}').join(' ; ')}',
        );
      }
    }
    buf.writeln();
  }

  /// Rédige la matrice de tests unitaires TDD pour les Value Objects référencés.
  static void writeReferencedValueObjectsTddSection(
    StringBuffer buf,
    List<ResolvedValueObject> valueObjects,
  ) {
    if (valueObjects.isEmpty) return;
    buf
      ..writeln('\n### 2.5 Tests Unitaires des Value Objects Référencés')
      ..writeln(
        'Vérifie pour chaque Value Object l’immuabilité, l’égalité structurelle (`equals()`), la normalisation et le rejet métier via `create()` :',
      );
    for (final item in valueObjects) {
      final vo = item.spec;
      buf.writeln(
        '- **`${vo.technicalName}`** (${vo.kind.label} · ${item.scope.label}) :',
      );
      if (vo.validExamples.isNotEmpty) {
        for (final ex in vo.validExamples) {
          buf.writeln(
            '  - ✅ Valide : `${ex.value}`'
            '${ex.reason.isEmpty ? '' : ' — ${ex.reason}'}',
          );
        }
      } else {
        buf.writeln('  - ✅ Cas nominal valide + égalité entre deux instances identiques.');
      }
      if (vo.invalidExamples.isNotEmpty) {
        for (final ex in vo.invalidExamples) {
          buf.writeln(
            '  - ❌ Invalide : `${ex.value}` → rejet attendu'
            '${ex.reason.isEmpty ? '' : ' (${ex.reason})'}',
          );
        }
      }
      if (vo.normalizationRules.isNotEmpty) {
        buf.writeln(
          '  - 🧹 Normalisation vérifiée : ${vo.normalizationRules.join(', ')}.',
        );
      }
      if (vo.crossFieldRules.isNotEmpty) {
        buf.writeln(
          '  - ⚖️ Règles inter-champs vérifiées : ${vo.crossFieldRules.join(' ; ')}.',
        );
      }
    }
    buf.writeln();
  }

  /// Rédige les consignes de mapping Persistance ↔ Value Objects (déballage / reconstitution).
  static void writePersistenceValueObjectsMappingSection(
    StringBuffer buf,
    List<ResolvedValueObject> valueObjects, {
    String heading = '### 3.3 Mapping Persistance ↔ Value Objects',
  }) {
    if (valueObjects.isEmpty) return;
    buf
      ..writeln(heading)
      ..writeln(
        'Le mapper Domain ↔ Infrastructure DOIT sérialiser/désérialiser explicitement les Value Objects référencés (déballage primitif pour les scalaires, sous-document/colonnes dédiées pour les composites, et reconstitution via factory/reconstitute) :',
      );
    for (final item in valueObjects) {
      final vo = item.spec;
      if (vo.isScalar) {
        buf.writeln(
          '- **`${vo.technicalName}`** (Scalaire `${vo.primitiveType.dslKeyword}` · ${item.scope.label}) : déballage en primitif `${vo.primitiveType.dslKeyword}` côté persistance, reconstitution via `${vo.technicalName}.create(...)` / `reconstitute(...)`.',
        );
      } else {
        final fieldNames = vo.fields.map((f) => '`${f.name}`').join(', ');
        buf.writeln(
          '- **`${vo.technicalName}`** (Composite · ${item.scope.label}) : mapping bidirectionnel des champs $fieldNames en sous-document ou colonnes dédiées, reconstitution immuable via `${vo.technicalName}.create(...)` / `reconstitute(...)`.',
        );
      }
    }
    buf.writeln();
  }

  /// Ajoute en fin de prompt la section d'extension de la stack technique,
  /// de la structure des dossiers cible, des consignes spécifiques à la partie
  /// et au sous-rôle, puis la section globale **Documentation IA** tout à la fin.
  static void writeTechStackExtensionSection(
    StringBuffer buf, {
    required FunctionalDomain domain,
    required BuildTechStackSection section,
    required BuildHexaPromptRole role,
    required BuildTechStackProfile? techStack,
  }) {
    if (techStack == null) return;
    final subRole = role.toStackSubRole;
    if (!techStack.hasExtensionContentFor(section, subRole)) {
      return;
    }

    final stackText = BuildTechStackProfile.resolvePlaceholders(
      techStack.technicalStack.trim(),
      domain.domainCode,
    );
    final foldersText = techStack.resolveFolderStructureFor(
      domain.domainCode,
      section: section,
      subRole: subRole,
    );
    final roleExt = BuildTechStackProfile.resolvePlaceholders(
      techStack.extensionFor(section, subRole),
      domain.domainCode,
    );
    final aiDocText = techStack.resolveAiDocumentation(domain.domainCode);

    if (stackText.isNotEmpty || foldersText.isNotEmpty || roleExt.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          '## Extension Stack Technique & Structure des Dossiers (${techStack.name})',
        );

      if (stackText.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Stack technique')
          ..writeln(stackText);
      }

      if (foldersText.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Structure des dossiers cible')
          ..writeln('```text')
          ..writeln(foldersText)
          ..writeln('```');
      }

      if (roleExt.isNotEmpty) {
        buf
          ..writeln()
          ..writeln(
            '### Consignes spécifiques — ${section.labelFor(techStack.stackType)} (${subRole.label})',
          )
          ..writeln(roleExt);
      }
    }

    if (aiDocText.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Documentation IA')
        ..writeln(aiDocText);
    }
  }

  /// Formate la section Markdown des ADR [AdrStatus.accepted] applicables
  /// à un prompt Build pour [domain], la couche hexagonale [section] et la
  /// stack [techStackId], ou `''` si aucun.
  static String formatAcceptedAdrsMarkdown({
    required FunctionalDomain domain,
    required BuildTechStackSection section,
    String? techStackId,
    AdrCatalog? adrCatalog,
    DomainCatalog? catalog,
  }) {
    if (adrCatalog == null) return '';
    final content = adrCatalog.formatPromptConstraintsSection(
      domainId: domain.id,
      catalog: catalog,
      buildSection: section,
      techStackId: techStackId,
      heading: '## Décisions d’Architecture Applicables (ADR Acceptés)',
    );
    if (content.isEmpty) return '';
    return content.replaceFirst(
      '## Décisions d’Architecture Applicables (ADR Acceptés) :',
      '## Décisions d’Architecture Applicables (ADR Acceptés)',
    );
  }

  /// Injecte la section des ADR acceptés applicables à [section] et
  /// [techStackId] avant l'extension stack / documentation IA d'un prompt
  /// généré, sans modifier l'en-tête YAML ni la fin `## Documentation IA`.
  static String injectAcceptedAdrsIntoPrompt(
    String promptMarkdown, {
    required FunctionalDomain domain,
    required BuildTechStackSection section,
    String? techStackId,
    AdrCatalog? adrCatalog,
    DomainCatalog? catalog,
  }) {
    final adrSection = formatAcceptedAdrsMarkdown(
      domain: domain,
      section: section,
      techStackId: techStackId,
      adrCatalog: adrCatalog,
      catalog: catalog,
    );
    if (adrSection.isEmpty) return promptMarkdown;

    const extMarker = '\n## Extension Stack Technique & Structure des Dossiers (';
    const docMarker = '\n## Documentation IA\n';
    final extIdx = promptMarkdown.indexOf(extMarker);
    final docIdx = promptMarkdown.indexOf(docMarker);
    final insertAt = extIdx >= 0 ? extIdx : docIdx;

    if (insertAt < 0) {
      final trimmed = promptMarkdown.trimRight();
      return '$trimmed\n\n$adrSection\n';
    }
    final before = promptMarkdown.substring(0, insertAt).trimRight();
    final after = promptMarkdown.substring(insertAt);
    return '$before\n\n$adrSection\n$after';
  }

  /// Injecte le contexte de l'applicatif cible [targetService] dans l'en-tête
  /// YAML (`tags`, `generation.application`, `generation.applicationKind`) et
  /// dans un bloc Markdown `## Applicatif Cible` du prompt [promptMarkdown].
  static String injectTargetApplicationIntoPrompt(
    String promptMarkdown, {
    required Microservice targetService,
  }) {
    final normalized = promptMarkdown.replaceAll('\r\n', '\n');
    final enrichedHeader = _injectTargetApplicationIntoYamlHeader(
      normalized,
      targetService,
    );

    final buf = StringBuffer()
      ..writeln('## Applicatif Cible')
      ..writeln(
        '- **Applicatif** : ${targetService.name} (`${targetService.serviceCode}`)',
      )
      ..writeln(
        '- **Catégorie** : ${targetService.kind.label} (`${targetService.kind.name}`)',
      );
    if (targetService.description.trim().isNotEmpty) {
      buf.writeln(
        '- **Responsabilité** : ${targetService.description.trim()}',
      );
    }
    final appSection = buf.toString().trimRight();

    const adrMarker = '\n## Décisions d’Architecture Applicables (ADR Acceptés)';
    const extMarker = '\n## Extension Stack Technique & Structure des Dossiers (';
    const docMarker = '\n## Documentation IA\n';
    final candidates = <int>[
      enrichedHeader.indexOf(adrMarker),
      enrichedHeader.indexOf(extMarker),
      enrichedHeader.indexOf(docMarker),
    ].where((idx) => idx >= 0).toList()..sort();

    if (candidates.isEmpty) {
      return '${enrichedHeader.trimRight()}\n\n$appSection\n';
    }
    final insertAt = candidates.first;
    final before = enrichedHeader.substring(0, insertAt).trimRight();
    final after = enrichedHeader.substring(insertAt);
    return '$before\n\n$appSection\n$after';
  }

  static String _injectTargetApplicationIntoYamlHeader(
    String markdown,
    Microservice targetService,
  ) {
    if (!markdown.startsWith('```yaml\n')) return markdown;
    final endIdx = markdown.indexOf('\n```', 8);
    if (endIdx < 0) return markdown;

    final yamlBlock = markdown.substring(8, endIdx);
    final lines = yamlBlock.split('\n');
    final serviceTag = '    - ${targetService.serviceCode}';
    final hasTag = lines.any((line) => line.trimRight() == serviceTag);
    final hasAppKey = lines.any((line) => line.startsWith('    application:'));

    final out = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      out.add(line);
      if (!hasTag && line.trimRight() == 'tags:') {
        out.add(serviceTag);
      } else if (!hasAppKey && line.trimRight() == 'generation:') {
        out.add('    application: ${targetService.serviceCode}');
        out.add('    applicationKind: ${targetService.kind.name}');
      }
    }

    return '```yaml\n${out.join('\n')}${markdown.substring(endIdx)}';
  }
}
