/// Contrôle de cohérence d'un [ReverseSpecBundle] avant import : fichiers
/// manquants ou illisibles et références croisées non résolues
/// ([ReverseSpecBundleValidator]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/reverse_spec_bundle.dart';
import 'reverse_spec_object_folding.dart';

/// Anomalie localisée relevée dans un bundle Reverse Spec.
@immutable
class ReverseSpecValidationIssue {
  /// Construit une anomalie de validation.
  const ReverseSpecValidationIssue({required this.path, required this.message});

  /// Fichier et élément concernés (ex. `bounded-contexts/orders.json#rg-1`).
  final String path;

  /// Explication exploitable pour corriger le fichier.
  final String message;

  /// Sérialise l'anomalie en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'message': message,
  };
}

/// Rapport de validation d'un bundle Reverse Spec.
@immutable
class ReverseSpecValidationReport {
  /// Construit un rapport immuable.
  ReverseSpecValidationReport({
    required List<ReverseSpecValidationIssue> errors,
    required List<ReverseSpecValidationIssue> warnings,
  }) : errors = List<ReverseSpecValidationIssue>.unmodifiable(errors),
       warnings = List<ReverseSpecValidationIssue>.unmodifiable(warnings);

  /// Anomalies bloquantes (perte ou mauvais rattachement de données).
  final List<ReverseSpecValidationIssue> errors;

  /// Anomalies non bloquantes.
  final List<ReverseSpecValidationIssue> warnings;

  /// Vrai si au moins une anomalie est bloquante.
  bool get hasErrors => errors.isNotEmpty;
}

/// Vérifie qu'un [ReverseSpecBundle] peut être importé sans perte silencieuse.
abstract final class ReverseSpecBundleValidator {
  /// Valide [bundle] sur le périmètre [selectedBoundedContextIds].
  static ReverseSpecValidationReport validate(
    ReverseSpecBundle bundle, {
    required Set<String> selectedBoundedContextIds,
  }) {
    final errors = <ReverseSpecValidationIssue>[];
    final warnings = <ReverseSpecValidationIssue>[];
    void error(String path, String message) => errors.add(
      ReverseSpecValidationIssue(path: path, message: message),
    );
    void warn(String path, String message) => warnings.add(
      ReverseSpecValidationIssue(path: path, message: message),
    );

    // Le chargeur ne signale que des fichiers absents ou illisibles : leur
    // contenu serait perdu à l'import.
    for (final message in bundle.warnings.toSet()) {
      error('bundle', message);
    }

    final contexts = bundle.contextFilesByBcId.values;
    final domainIds = {
      for (final d in bundle.domains) d.id,
      for (final c in contexts)
        for (final d in c.domains) d.id,
    };
    final initiativeIds = {
      for (final i in bundle.initiatives) i.id,
      for (final c in contexts)
        for (final i in c.initiatives) i.id,
    };
    final systemIds = {
      for (final s in bundle.systems) s.id,
      for (final c in contexts)
        for (final s in c.systems) s.id,
    };
    final featureIds = {
      for (final c in contexts)
        for (final f in c.features) f.id,
    };
    final objectIds = {
      for (final c in contexts)
        for (final o in c.businessObjects) o.id,
    };
    final eventIds = {
      for (final c in contexts)
        for (final e in c.domainEvents) e.id,
    };
    final ruleIds = {
      for (final r in bundle.macroBusinessRules) r.id,
      for (final c in contexts)
        for (final r in c.businessRules) r.id,
    };
    final questionIds = {
      for (final q in bundle.openQuestions) q.id,
      for (final c in contexts)
        for (final q in c.openQuestions) q.id,
      for (final b in bundle.bddFilesByBcId.values)
        for (final q in b.openQuestions) q.id,
    };
    final stepIds = {for (final s in bundle.stepCatalogEntries) s.id};

    /// Contrôle que chaque identifiant de [ids] figure dans [known].
    void requireRefs(
      String path,
      String field,
      Iterable<String> ids,
      Set<String> known, {
      bool blocking = true,
    }) {
      final missing = {
        for (final id in ids)
          if (id.trim().isNotEmpty && !known.contains(id)) id,
      };
      if (missing.isEmpty) return;
      final message =
          '`$field` référence ${missing.map((m) => '« $m »').join(', ')}, introuvable dans le bundle.';
      blocking ? error(path, message) : warn(path, message);
    }

    final questionTargets = {
      for (final q in [
        ...bundle.openQuestions,
        for (final c in contexts) ...c.openQuestions,
      ])
        ...q.relatedIds,
    };
    final folded = ReverseSpecObjectFolding.analyze(
      bundle,
      contextIds: selectedBoundedContextIds,
    );
    final ruleOwnerByCode = <String, String>{};
    void checkRule(ReverseSpecBusinessRule rule, String file) {
      final path = '$file#${rule.id}';
      requireRefs(path, 'featureIds', rule.featureIds, featureIds);
      requireRefs(path, 'targetObjectIds', rule.targetObjectIds, objectIds);
      requireRefs(path, 'parentRuleId', [rule.parentRuleId], ruleIds);
      _checkEvidence(bundle, path, rule.evidenceIds, warn);
      final code = rule.code.trim().toLowerCase();
      if (code.isEmpty || code == 'rg') {
        warn(path, 'Règle sans `code` : un code RG sera attribué à l’import.');
        return;
      }
      final owner = ruleOwnerByCode.putIfAbsent(code, () => rule.id);
      if (owner != rule.id) {
        warn(
          path,
          'Le code ${rule.code} est déjà porté par « $owner » : la règle sera renumérotée à l’import.',
        );
      }
    }

    for (final rule in bundle.macroBusinessRules) {
      checkRule(rule, 'index.json');
    }

    for (final bc in bundle.boundedContexts) {
      if (!selectedBoundedContextIds.contains(bc.id)) continue;
      final bcPath = 'index.json#${bc.id}';
      if (bc.domainIds.where(domainIds.contains).isEmpty) {
        error(
          bcPath,
          '`domainIds` ne désigne aucun domaine déclaré : le contexte serait rattaché à un domaine arbitraire.',
        );
      } else {
        requireRefs(
          bcPath,
          'domainIds',
          bc.domainIds,
          domainIds,
          blocking: false,
        );
      }
      requireRefs(bcPath, 'systemIds', bc.systemIds, systemIds, blocking: false);

      final ctx = bundle.contextFilesByBcId[bc.id];
      if (ctx == null) {
        const message =
            'Aucun fichier détaillé `bounded-contexts/<slug>.json` chargé pour ce contexte.';
        bc.status == 'complete'
            ? error(bcPath, message)
            : warn(bcPath, message);
      } else {
        final file = ctx.sourcePath;
        if (ctx.features.isEmpty) {
          warn(file, 'Aucune feature : une feature générique sera créée.');
        }
        for (final feature in ctx.features) {
          final path = '$file#${feature.id}';
          requireRefs(path, 'initiativeId', [
            feature.initiativeId,
          ], initiativeIds);
          if (feature.initiativeId.isEmpty) {
            warn(path, 'Feature sans `initiativeId`.');
          }
          _checkEvidence(bundle, path, feature.evidenceIds, warn);
        }
        for (final rule in ctx.businessRules) {
          checkRule(rule, file);
        }
        for (final object in ctx.businessObjects) {
          if (folded[object.id] case final fold?) {
            warn(
              '$file#${object.id}',
              'Objet valeur sans identité, règle ni autre utilisateur : il sera intégré à « ${fold.parent.name} » comme sous-objet `${fold.attributePath}`. Pour le garder nommé, renseigne `standaloneReason`.',
            );
          }
          _checkLifecycle(
            '$file#${object.id}',
            object,
            questionTargets,
            warn,
          );
          for (final attribute in object.attributeDetails.values) {
            _checkArraySize('$file#${object.id}', attribute, '', warn);
          }
          final dotted = object.attributes.where((a) => a.contains('.'));
          if (dotted.isNotEmpty) {
            warn(
              '$file#${object.id}',
              'Chemin(s) pointé(s) dans `attributes` : ${dotted.join(', ')}. Déclare plutôt le champ sur le sous-objet ; il y sera rattaché à l’import.',
            );
          }
          requireRefs(
            '$file#${object.id}',
            'relations[].targetObjectId',
            object.relations.map((r) => r.targetObjectId),
            objectIds,
            blocking: false,
          );
        }
        for (final event in ctx.domainEvents) {
          final path = '$file#${event.id}';
          requireRefs(path, 'featureIds', event.featureIds, featureIds);
          requireRefs(
            path,
            'businessObjectIds',
            event.businessObjectIds,
            objectIds,
          );
        }
        for (final flow in ctx.eventStormFlows) {
          final flowPath = '$file#${flow.id}';
          requireRefs(flowPath, 'featureIds', flow.featureIds, featureIds);
          for (final step in flow.steps) {
            final path = '$flowPath/step-${step.step}';
            requireRefs(path, 'aggregateObjectId', [
              step.aggregateObjectId,
            ], objectIds);
            requireRefs(
              path,
              'emittedEventIds',
              step.emittedEventIds,
              eventIds,
            );
            requireRefs(
              path,
              'triggeredByEventIds',
              step.triggeredByEventIds,
              eventIds,
            );
            requireRefs(path, 'businessRuleIds', step.businessRuleIds, ruleIds);
            requireRefs(
              path,
              'openQuestionIds',
              step.openQuestionIds,
              questionIds,
            );
            requireRefs(
              path,
              'externalSystemId',
              [step.externalSystemId],
              systemIds,
              blocking: false,
            );
          }
        }
      }

      final bdd = bundle.bddFilesByBcId[bc.id];
      if (bdd == null) continue;
      final fixtureIds = {for (final fixture in bdd.fixtures) fixture.id};
      for (final capability in bdd.capabilities) {
        for (final requirement in capability.requirements) {
          final path = '${bdd.sourcePath}#${requirement.id}';
          requireRefs(path, 'featureIds', requirement.featureIds, featureIds);
          requireRefs(
            path,
            'businessRuleIds',
            requirement.businessRuleIds,
            ruleIds,
          );
          requireRefs(
            path,
            'businessObjectIds',
            requirement.businessObjectIds,
            objectIds,
          );
          for (final scenario in requirement.scenarios) {
            final scenarioPath = '$path/${scenario.id}';
            requireRefs(
              scenarioPath,
              'businessRuleIds',
              scenario.businessRuleIds,
              ruleIds,
            );
            requireRefs(
              scenarioPath,
              'fixtureIds',
              scenario.fixtureIds,
              fixtureIds,
            );
            requireRefs(
              scenarioPath,
              'stepCatalogId',
              scenario.steps.map((s) => s.stepCatalogId),
              stepIds,
              blocking: false,
            );
          }
        }
      }
      _checkFixtures(
        bundle,
        bdd,
        featureIds: featureIds,
        ruleIds: ruleIds,
        objectIds: objectIds,
        requireRefs: requireRefs,
        error: error,
        warn: warn,
      );
      _checkTddSuites(
        bundle,
        bdd,
        featureIds: featureIds,
        ruleIds: ruleIds,
        objectIds: objectIds,
        requireRefs: requireRefs,
        error: error,
        warn: warn,
      );
    }

    return ReverseSpecValidationReport(errors: errors, warnings: warnings);
  }

  /// Vérifie les jeux de données relevés dans le dépôt.
  static void _checkFixtures(
    ReverseSpecBundle bundle,
    ReverseSpecBddFile bdd, {
    required Set<String> featureIds,
    required Set<String> ruleIds,
    required Set<String> objectIds,
    required void Function(
      String path,
      String field,
      Iterable<String> ids,
      Set<String> known, {
      bool blocking,
    })
    requireRefs,
    required void Function(String path, String message) error,
    required void Function(String path, String message) warn,
  }) {
    final objectsById = {
      for (final context in bundle.contextFilesByBcId.values)
        for (final object in context.businessObjects) object.id: object,
    };
    final usedIds = <String>{
      for (final capability in bdd.capabilities)
        for (final requirement in capability.requirements)
          for (final scenario in requirement.scenarios) ...scenario.fixtureIds,
      for (final suite in bdd.tddSuites)
        for (final testCase in suite.cases) testCase.fixtureId,
    };
    final unused = [
      for (final fixture in bdd.fixtures)
        if (!usedIds.contains(fixture.id)) fixture.id,
    ];
    if (unused.isNotEmpty) {
      warn(
        '${bdd.sourcePath}#fixtures',
        '${unused.length} jeu(x) d’essai qu’aucun scénario ni cas TDD n’utilise : ${unused.take(20).join(', ')}${unused.length > 20 ? ', …' : ''}. Renseigne `fixtureIds` / `fixtureId` des tests concernés.',
      );
    }
    final ids = <String>{};
    for (final fixture in bdd.fixtures) {
      final path = '${bdd.sourcePath}#${fixture.id}';
      if (!ids.add(fixture.id)) {
        error(path, 'Identifiant de jeu d’essai en double.');
      }
      requireRefs(path, 'featureIds', fixture.featureIds, featureIds);
      requireRefs(path, 'businessObjectId', [
        fixture.businessObjectId,
      ], objectIds);
      requireRefs(path, 'businessRuleIds', fixture.businessRuleIds, ruleIds);
      if (featureIds.isNotEmpty &&
          !usedIds.contains(fixture.id) &&
          bundle.featureIdsOfFixture(fixture).isEmpty) {
        error(
          path,
          'Jeu sans `featureIds`, ni règle rattachée à une feature, ni test qui l’utilise : il ne serait pas importé.',
        );
      }
      _checkEvidence(bundle, path, fixture.evidenceIds, warn);
      if (fixture.payload.isEmpty) {
        warn(path, 'Jeu d’essai sans données (`payload`).');
        continue;
      }
      final secrets = _secretFields(fixture.payload);
      if (secrets.isNotEmpty) {
        warn(
          path,
          'Valeur peut-être secrète dans ${secrets.join(', ')} : remplace-la par une valeur fictive.',
        );
      }
      if (!const {'complete', 'partial'}.contains(fixture.completeness)) {
        warn(path, '`completeness` doit valoir "complete" ou "partial".');
      } else if (fixture.completeness == 'complete' && fixture.expectedValid) {
        final given = {
          for (final key in fixture.payload.keys) key.trim().toLowerCase(),
        };
        final missing = [
          for (final MapEntry(key: name, value: attribute)
              in objectsById[fixture.businessObjectId]
                      ?.attributeDetails
                      .entries ??
                  const <MapEntry<String, BusinessAttribute>>[])
            if (attribute.required && !given.contains(name.toLowerCase())) name,
        ];
        if (missing.isNotEmpty) {
          warn(
            path,
            'Jeu dit complet sans ${missing.map((n) => '`$n`').join(', ')}, obligatoire(s) : complète-le depuis le code, ou passe `completeness` à "partial".',
          );
        }
      }
    }
  }

  static final RegExp _secretKeyRegex = RegExp(
    r'(password|passwd|secret|api_?key|private_?key|access_?token|auth_?token)$',
    caseSensitive: false,
  );

  /// Champs de [payload] dont le nom annonce un secret et qui portent une valeur.
  static List<String> _secretFields(Object? value, [String path = '']) =>
      switch (value) {
        final Map<Object?, Object?> map => [
          for (final MapEntry(:key, value: child) in map.entries)
            if (child is String &&
                child.trim().isNotEmpty &&
                _secretKeyRegex.hasMatch('$key'))
              '$path$key'
            else
              ..._secretFields(child, '$path$key.'),
        ],
        final List<Object?> list => [
          for (final child in list) ..._secretFields(child, path),
        ],
        _ => const [],
      };

  /// Contrôle les suites TDD : liens, preuve des tests dits existants et règles
  /// micro sans aucun cas. Un audit antérieur, sans suites, n'est pas signalé.
  static void _checkTddSuites(
    ReverseSpecBundle bundle,
    ReverseSpecBddFile bdd, {
    required Set<String> featureIds,
    required Set<String> ruleIds,
    required Set<String> objectIds,
    required void Function(
      String path,
      String field,
      Iterable<String> ids,
      Set<String> known, {
      bool blocking,
    })
    requireRefs,
    required void Function(String path, String message) error,
    required void Function(String path, String message) warn,
  }) {
    if (bdd.tddSuites.isEmpty) return;
    final requirementIds = <String>{
      for (final capability in bdd.capabilities)
        for (final requirement in capability.requirements) requirement.id,
    };
    final suiteIds = <String>{};
    for (final suite in bdd.tddSuites) {
      final path = '${bdd.sourcePath}#${suite.id}';
      if (!suiteIds.add(suite.id)) {
        error(path, 'Identifiant de suite TDD en double.');
      }
      requireRefs(path, 'featureIds', suite.featureIds, featureIds);
      requireRefs(path, 'targetObjectId', [suite.targetObjectId], objectIds);
      if (featureIds.isNotEmpty &&
          bundle.featureIdsOfTddSuite(suite).isEmpty) {
        error(
          path,
          'Suite sans `featureIds` ni règle rattachée à une feature : elle ne serait pas importée.',
        );
      }
      if (suite.cases.isEmpty) warn(path, 'Suite TDD sans aucun cas.');
      final caseIds = <String>{};
      for (final testCase in suite.cases) {
        final casePath = '$path/${testCase.id}';
        if (!caseIds.add(testCase.id)) {
          error(casePath, 'Identifiant de cas en double dans la suite.');
        }
        requireRefs(
          casePath,
          'businessRuleIds',
          testCase.businessRuleIds,
          ruleIds,
        );
        requireRefs(
          casePath,
          'requirementIds',
          testCase.requirementIds,
          requirementIds,
        );
        requireRefs(casePath, 'fixtureId', [testCase.fixtureId], {
          for (final fixture in bdd.fixtures) fixture.id,
        });
        _checkEvidence(bundle, casePath, testCase.evidenceIds, warn);
        if (!const {'existing', 'missing'}.contains(testCase.status)) {
          warn(casePath, '`status` doit valoir "existing" ou "missing".');
        } else if (testCase.status == 'existing' &&
            bundle.testEvidenceOf(testCase) == null) {
          warn(
            casePath,
            'Test dit existant sans preuve `kind: "test"` : cite le fichier de test, ou passe `status` à "missing".',
          );
        }
        if (testCase.act.isEmpty ||
            (testCase.assertExpected.isEmpty &&
                testCase.expectedErrorMessage.isEmpty)) {
          warn(casePath, 'Cas sans `act` ou sans résultat attendu.');
        }
      }
    }
    final covered = <String>{
      for (final suite in bdd.tddSuites)
        for (final testCase in suite.cases) ...testCase.businessRuleIds,
    };
    final rules =
        bundle.contextFilesByBcId[bdd.boundedContextId]?.businessRules ??
        const <ReverseSpecBusinessRule>[];
    final uncovered = <String>[
      for (final rule in rules)
        if (rule.level == 'micro' && !covered.contains(rule.id))
          rule.code.trim().isEmpty ? rule.id : rule.code,
    ];
    if (uncovered.isNotEmpty) {
      warn(
        '${bdd.sourcePath}#tddSuites',
        '${uncovered.length} règle(s) micro sans cas TDD, existant ou à écrire : ${uncovered.take(20).join(', ')}${uncovered.length > 20 ? ', …' : ''}.',
      );
    }
  }

  /// Signale les transitions perdues à l'import et les incohérences d'états.
  static void _checkLifecycle(
    String path,
    ReverseSpecBusinessObject object,
    Set<String> questionTargets,
    void Function(String path, String message) warn,
  ) {
    final nameByRef = <String, String>{};
    for (final name in object.lifecycleStates) {
      final label = object.stateDetails[name]?.label ?? '';
      nameByRef.putIfAbsent(name.toLowerCase(), () => name);
      if (label.isNotEmpty) {
        nameByRef.putIfAbsent(label.toLowerCase(), () => name);
      }
    }
    final transitions = object.lifecycleTransitions;
    if (object.lifecycleStates.length > 1 && transitions.isEmpty) {
      warn(
        path,
        '`lifecycleStates` sans `lifecycleTransitions` : décris les changements d’état prouvés par le code, ou ouvre une `openQuestion` si aucun n’y figure.',
      );
      return;
    }
    if (transitions.isEmpty) return;
    final unknown = {
      for (final t in transitions)
        for (final state in [t.fromState, t.toState])
          if (!nameByRef.containsKey(state.toLowerCase())) state,
    };
    if (unknown.isNotEmpty) {
      warn(
        path,
        '`lifecycleTransitions` cite ${unknown.map((s) => '« $s »').join(', ')}, absent de `lifecycleStates` : la transition ne sera pas importée.',
      );
    }
    final reached = {
      for (final t in transitions) nameByRef[t.toState.toLowerCase()],
    };
    final left = {
      for (final t in transitions)
        if (t.fromState.toLowerCase() != t.toState.toLowerCase())
          nameByRef[t.fromState.toLowerCase()],
    };
    // Sans détail, l'import présume que le premier état est initial.
    bool initial(String name) => object.stateDetails.isEmpty
        ? name == object.lifecycleStates.first
        : object.stateDetails[name]?.isInitial ?? false;
    if (!object.lifecycleStates.any(initial)) {
      warn(path, 'Aucun état marqué `isInitial: true`.');
    }
    final unreachable = object.lifecycleStates.where(
      (name) => !initial(name) && !reached.contains(name),
    );
    if (unreachable.isNotEmpty) {
      warn(
        path,
        'État(s) qu’aucune transition n’atteint : ${unreachable.join(', ')}.',
      );
    }
    final leaving = object.lifecycleStates.where(
      (name) =>
          (object.stateDetails[name]?.isTerminal ?? false) &&
          left.contains(name),
    );
    // Un puits non marqué final : soit la preuve manque, soit la transition.
    final asked = questionTargets.contains(object.id);
    final sinks = object.lifecycleStates.where(
      (name) =>
          !(object.stateDetails[name]?.isTerminal ?? false) &&
          !left.contains(name),
    );
    if (sinks.isNotEmpty && !asked) {
      warn(
        path,
        'État(s) sans sortie ni `isTerminal: true` : ${sinks.join(', ')}. Cherche une garde qui interdit toute modification, sinon ouvre une `openQuestion` sur cet objet.',
      );
    }
    if (leaving.isNotEmpty) {
      warn(
        path,
        'État(s) `isTerminal` quittés par une transition : ${leaving.join(', ')}.',
      );
    }
  }

  static void _checkArraySize(
    String path,
    BusinessAttribute attribute,
    String prefix,
    void Function(String path, String message) warn,
  ) {
    const limit = BusinessObjectSpec.maxEmbeddedArrayRows;
    final rows =
        attribute.estimatedMaxRows ?? attribute.schemaConstraints.maxItems;
    if (attribute.isArray && rows != null && rows > limit) {
      warn(
        path,
        '`$prefix${attribute.name}` peut contenir $rows éléments, plus que les $limit admis dans un tableau imbriqué : la taille sera notée dans `constraints`. Relie plutôt un objet dédié par `relations`.',
      );
    }
    for (final child in attribute.children) {
      _checkArraySize(path, child, '$prefix${attribute.name}.', warn);
    }
  }

  static void _checkEvidence(
    ReverseSpecBundle bundle,
    String path,
    List<String> evidenceIds,
    void Function(String path, String message) warn,
  ) {
    final missing = [
      for (final id in evidenceIds)
        if (!bundle.evidenceById.containsKey(id)) id,
    ];
    if (missing.isNotEmpty) {
      warn(path, 'Preuve(s) introuvable(s) : ${missing.join(', ')}.');
    }
  }
}
